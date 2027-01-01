import AudioToolbox
import CoreFoundation
import AVFoundation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var feedback: GameFeedback?
  private var judgeSpeech: JudgeSpeech?
  private var saveChannel: FlutterMethodChannel?
  private var screenChannel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    feedback = GameFeedback(messenger: engineBridge.applicationRegistrar.messenger())
    judgeSpeech = JudgeSpeech(messenger: engineBridge.applicationRegistrar.messenger())
    let channel = FlutterMethodChannel(
      name: "party_battle/save", binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { call, reply in
      guard call.method == "directory" else {
        reply(FlutterMethodNotImplemented)
        return
      }
      do {
        let files = FileManager.default
        let support = try files.url(
          for: .applicationSupportDirectory, in: .userDomainMask,
          appropriateFor: nil, create: true
        )
        var directory = support.appendingPathComponent("TournamentResume", isDirectory: true)
        try files.createDirectory(at: directory, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
        reply(directory.path)
      } catch {
        reply(FlutterError(code: "save_directory", message: nil, details: nil))
      }
    }
    saveChannel = channel
    let screen = FlutterMethodChannel(
      name: "party_battle/screen", binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    screen.setMethodCallHandler { call, reply in
      guard call.method == "keepOn", let on = call.arguments as? Bool else {
        reply(FlutterMethodNotImplemented)
        return
      }
      UIApplication.shared.isIdleTimerDisabled = on
      reply(nil)
    }
    screenChannel = screen
  }
}

private final class JudgeSpeech {
  private final class CaptureLease {
    private let lock = NSLock()
    private var deadline: DispatchTime

    init(deadline: DispatchTime) {
      self.deadline = deadline
    }

    func renew(_ deadline: DispatchTime) {
      lock.lock()
      self.deadline = deadline
      lock.unlock()
    }

    func close() {
      renew(DispatchTime(uptimeNanoseconds: 0))
    }

    func feed(generation: Int64, samples: UnsafePointer<Float>, count: Int32) {
      lock.lock()
      defer { lock.unlock() }
      if DispatchTime.now() < deadline {
        pb_feed(generation, samples, count)
      }
    }
  }

  private final class Session {
    let id: String
    let generation: Int64
    let lease: CaptureLease
    var deadline: DispatchTime
    var reply: FlutterResult?
    var timeout: DispatchWorkItem?
    var engine: AVAudioEngine?
    var signal: Int32 = 0
    var pollTimer: DispatchSourceTimer?
    var previousAudioSettings: (AVAudioSession.Category, AVAudioSession.Mode, AVAudioSession.CategoryOptions)?

    init(id: String, generation: Int64, deadline: DispatchTime, reply: @escaping FlutterResult) {
      self.id = id
      self.generation = generation
      self.lease = CaptureLease(deadline: deadline)
      self.deadline = deadline
      self.reply = reply
    }
  }

  private let channel: FlutterMethodChannel
  private let modelQueue = DispatchQueue(label: "party_battle.whisper.model", qos: .userInitiated)
  private static var nextGeneration: Int64 = 0
  private var session: Session?
  private var observers: [NSObjectProtocol] = []

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "party_battle/judge", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, reply in
      guard let self = self else {
        reply(false)
        return
      }
      self.handle(call, reply: reply)
    }
    let notifications = NotificationCenter.default
    observers.append(notifications.addObserver(
      forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main
    ) { [weak self] _ in
      self?.stopCurrentSession()
    })
    if #available(iOS 13.0, *) {
      observers.append(notifications.addObserver(
        forName: UIScene.didEnterBackgroundNotification, object: nil, queue: .main
      ) { [weak self] _ in
        self?.stopCurrentSession()
      })
    }
    observers.append(notifications.addObserver(
      forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main
    ) { [weak self] notification in
      guard let engine = notification.object as? AVAudioEngine,
            self?.session?.engine === engine else { return }
      self?.stopCurrentSession()
    })
    observers.append(notifications.addObserver(
      forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
    ) { [weak self] notification in
      guard
        let type = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
        type == AVAudioSession.InterruptionType.began.rawValue
      else { return }
      self?.stopCurrentSession()
    })
  }

  deinit {
    for observer in observers {
      NotificationCenter.default.removeObserver(observer)
    }
    stopCurrentSession()
  }

  private func handle(_ call: FlutterMethodCall, reply: @escaping FlutterResult) {
    if call.method == "permission" {
      guard session == nil, UIApplication.shared.applicationState == .active else {
        reply(false)
        return
      }
      AVAudioSession.sharedInstance().requestRecordPermission { granted in
        DispatchQueue.main.async { reply(granted) }
      }
      return
    }
    if call.method == "prepare" {
      guard let url = Bundle.main.url(forResource: "ggml-small-q5_1", withExtension: "bin")
      else { reply(false); return }
      modelQueue.async {
        let ready = url.path.withCString { pb_prepare($0) }
        DispatchQueue.main.async { reply(ready) }
      }
      return
    }
    if call.method == "uptime" {
      reply(Int64(DispatchTime.now().uptimeNanoseconds / 1_000_000))
      return
    }
    guard ["start", "stop", "renew"].contains(call.method) else {
      reply(FlutterMethodNotImplemented)
      return
    }
    guard let arguments = call.arguments as? [String: Any],
          let id = arguments["id"] as? String, !id.isEmpty else {
      reply(false)
      return
    }
    if call.method == "stop" {
      if let current = session, current.id == id { finish(current) }
      reply(true)
      return
    }
    guard let milliseconds = arguments["ms"] as? Int, milliseconds > 0 else {
      reply(false)
      return
    }
    var deadline = DispatchTime.now() + .milliseconds(min(milliseconds, 60_000))
    if let limit = arguments["deadline"] as? Int {
      guard limit > 0, limit < Int.max / 1_000_000 else { reply(false); return }
      deadline = min(deadline, DispatchTime(uptimeNanoseconds: UInt64(limit) * 1_000_000))
      guard deadline > DispatchTime.now() else { reply(false); return }
    }
    if call.method == "renew" {
      guard let current = session, current.id == id, canContinue(current) else {
        reply(false)
        return
      }
      scheduleTimeout(current, deadline: deadline)
      reply(true)
      return
    }
    guard session == nil,
          UIApplication.shared.applicationState == .active,
          let url = Bundle.main.url(forResource: "ggml-small-q5_1", withExtension: "bin")
    else {
      reply(false)
      return
    }

    Self.nextGeneration += 1
    let current = Session(id: id, generation: Self.nextGeneration, deadline: deadline, reply: reply)
    session = current
    scheduleTimeout(current, deadline: deadline)

    AVAudioSession.sharedInstance().requestRecordPermission { [weak self, weak current] granted in
      DispatchQueue.main.async {
        guard let self = self, let current = current, self.canContinue(current) else { return }
        guard granted else {
          self.finish(current)
          return
        }
        self.modelQueue.async { [weak self, weak current] in
          let ready = url.path.withCString { pb_prepare($0) }
          DispatchQueue.main.async {
            guard let self = self, let current = current, self.canContinue(current) else { return }
            if ready && UIApplication.shared.applicationState == .active {
              self.beginListening(current)
            } else {
              self.finish(current)
            }
          }
        }
      }
    }
  }

  private func scheduleTimeout(_ current: Session, deadline: DispatchTime) {
    current.timeout?.cancel()
    current.deadline = deadline
    current.lease.renew(deadline)
    let timeout = DispatchWorkItem { [weak self, weak current] in
      guard let current = current, current.deadline == deadline else { return }
      self?.finish(current)
    }
    current.timeout = timeout
    DispatchQueue.main.asyncAfter(deadline: deadline, execute: timeout)
  }

  private func canContinue(_ current: Session) -> Bool {
    guard session === current else { return false }
    guard DispatchTime.now() < current.deadline else {
      finish(current)
      return false
    }
    return true
  }

  private func beginListening(_ current: Session) {
    let audio = AVAudioSession.sharedInstance()
    do {
      current.previousAudioSettings = (audio.category, audio.mode, audio.categoryOptions)
      try audio.setCategory(.record, mode: .measurement)
      try audio.setActive(true)

      let engine = AVAudioEngine()
      let input = engine.inputNode
      guard audio.isInputAvailable, input.numberOfOutputs > 0 else {
        finish(current)
        return
      }
      let format = input.outputFormat(forBus: 0)
      guard format.sampleRate > 0, format.channelCount > 0 else {
        finish(current)
        return
      }

      guard let targetFormat = AVAudioFormat(
        commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false
      ), let converter = AVAudioConverter(from: format, to: targetFormat) else {
        finish(current)
        return
      }

      let generation = current.generation
      let lease = current.lease
      let ratio = targetFormat.sampleRate / format.sampleRate
      pb_begin(generation)
      input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 32
        guard let converted = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: capacity) else {
          return
        }
        var supplied = false
        let status = converter.convert(to: converted, error: nil) { _, inputStatus in
          if supplied {
            inputStatus.pointee = .noDataNow
            return nil
          }
          supplied = true
          inputStatus.pointee = .haveData
          return buffer
        }
        guard status != .error, converted.frameLength > 0,
              let samples = converted.floatChannelData?[0] else { return }
        lease.feed(generation: generation, samples: samples, count: Int32(converted.frameLength))
      }
      current.engine = engine
      try engine.start()
      guard canContinue(current) else { return }
      let pollTimer = DispatchSource.makeTimerSource(queue: .main)
      pollTimer.schedule(deadline: .now() + .milliseconds(100), repeating: .milliseconds(100))
      pollTimer.setEventHandler { [weak self, weak current] in
        guard let self = self, let current = current, self.canContinue(current) else { return }
        if current.id.hasPrefix("voice-check-") {
          let level = pb_signal(current.generation)
          if level > current.signal {
            current.signal = level
            self.channel.invokeMethod("signal", arguments: ["id": current.id, "level": level])
          }
        }
        guard let result = pb_poll(current.generation) else { return }
        let transcript = String(cString: result)
        guard !transcript.isEmpty, self.canContinue(current) else { return }
        let payload: [String: Any] = ["id": current.id, "text": transcript, "segment": true]
        self.channel.invokeMethod("text", arguments: payload)
      }
      current.pollTimer = pollTimer
      pollTimer.resume()
      let reply = current.reply
      current.reply = nil
      reply?(true)
    } catch {
      finish(current)
    }
  }

  private func stopCurrentSession() {
    if let current = session { finish(current) }
  }

  private func finish(_ current: Session) {
    guard session === current else { return }
    session = nil
    current.timeout?.cancel()
    current.pollTimer?.cancel()
    current.lease.close()
    pb_stop(current.generation)
    if let engine = current.engine {
      engine.stop()
      engine.inputNode.removeTap(onBus: 0)
    }
    if let (category, mode, options) = current.previousAudioSettings {
      let audio = AVAudioSession.sharedInstance()
      try? audio.setActive(false, options: .notifyOthersOnDeactivation)
      try? audio.setCategory(category, mode: mode, options: options)
    }
    if let reply = current.reply {
      current.reply = nil
      reply(false)
    }
    channel.invokeMethod("ended", arguments: ["id": current.id])
  }
}

private final class GameFeedback {
  private enum Cue: String {
    case correct = "correct"
    case wrong = "wrong"
    case timeout = "timeout"
    case power = "power"
    case reward = "reward"
    case warning = "warning"
  }

  private let channel: FlutterMethodChannel
  private let notificationFeedback = UINotificationFeedbackGenerator()
  private let warningFeedback = UIImpactFeedbackGenerator(style: .soft)
  private let powerFeedback = UIImpactFeedbackGenerator(style: .medium)
  private var soundIDs: [Cue: SystemSoundID] = [:]
  private var observers: [NSObjectProtocol] = []

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "party_battle/feedback", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, reply in
      guard call.method == "play" else {
        reply(FlutterMethodNotImplemented)
        return
      }
      guard let self = self,
            let arguments = call.arguments as? [String: Any],
            let name = arguments["cue"] as? String,
            let cue = Cue(rawValue: name),
            let sound = arguments["sound"] as? NSNumber,
            let haptic = arguments["haptic"] as? NSNumber,
            CFGetTypeID(sound) == CFBooleanGetTypeID(),
            CFGetTypeID(haptic) == CFBooleanGetTypeID(),
            UIApplication.shared.applicationState == .active else {
        reply(false)
        return
      }
      self.play(cue, sound: sound.boolValue, haptic: haptic.boolValue)
      reply(!sound.boolValue || cue == .warning || self.soundIDs[cue] != nil)
    }

    for name in [UIApplication.willResignActiveNotification, UIScene.willDeactivateNotification] {
      observers.append(NotificationCenter.default.addObserver(
        forName: name, object: nil, queue: .main
      ) { [weak self] _ in
        self?.disposeSounds()
      })
    }
  }

  deinit {
    for observer in observers {
      NotificationCenter.default.removeObserver(observer)
    }
    disposeSounds()
  }

  private func play(_ cue: Cue, sound: Bool, haptic: Bool) {
    if sound && cue != .warning, let id = soundID(for: cue) {
      // UI sound effects use the system sound service independently of speech.
      AudioServicesPlaySystemSound(id)
    }
    guard haptic else { return }
    switch cue {
    case .correct, .reward:
      notificationFeedback.notificationOccurred(.success)
    case .wrong:
      notificationFeedback.notificationOccurred(.error)
    case .timeout:
      notificationFeedback.notificationOccurred(.warning)
    case .power:
      powerFeedback.impactOccurred()
    case .warning:
      warningFeedback.impactOccurred()
    }
  }

  private func soundID(for cue: Cue) -> SystemSoundID? {
    if let id = soundIDs[cue] { return id }
    let key = FlutterDartProject.lookupKey(forAsset: "assets/sfx/\(cue.rawValue).wav")
    guard let path = Bundle.main.path(forResource: key, ofType: nil) else { return nil }
    var id: SystemSoundID = 0
    guard AudioServicesCreateSystemSoundID(URL(fileURLWithPath: path) as CFURL, &id) == 0 else {
      return nil
    }
    soundIDs[cue] = id
    return id
  }

  private func disposeSounds() {
    for id in soundIDs.values {
      AudioServicesDisposeSystemSoundID(id)
    }
    soundIDs.removeAll()
  }
}
