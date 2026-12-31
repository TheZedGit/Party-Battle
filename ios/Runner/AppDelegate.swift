import AudioToolbox
import CoreFoundation
import AVFoundation
import Flutter
import Speech
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var feedback: GameFeedback?
  private var judgeSpeech: JudgeSpeech?
  private var saveChannel: FlutterMethodChannel?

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
  }
}

private final class JudgeSpeech {
  private final class Session {
    let id: String
    let recognizer: SFSpeechRecognizer
    let wordplay: Bool
    var deadline: DispatchTime
    var reply: FlutterResult?
    var timeout: DispatchWorkItem?
    var engine: AVAudioEngine?
    var request: SFSpeechAudioBufferRecognitionRequest?
    var task: SFSpeechRecognitionTask?
    var previousAudioSettings: (AVAudioSession.Category, AVAudioSession.Mode, AVAudioSession.CategoryOptions)?

    init(
      id: String, recognizer: SFSpeechRecognizer, deadline: DispatchTime,
      wordplay: Bool, reply: @escaping FlutterResult
    ) {
      self.id = id
      self.recognizer = recognizer
      self.wordplay = wordplay
      self.deadline = deadline
      self.reply = reply
    }
  }

  private let channel: FlutterMethodChannel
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
    guard
      #available(iOS 13.0, *),
      session == nil,
      UIApplication.shared.applicationState == .active,
      let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "el-GR")),
      recognizer.locale.identifier.replacingOccurrences(of: "_", with: "-") == "el-GR",
      recognizer.supportsOnDeviceRecognition,
      recognizer.isAvailable
    else {
      reply(false)
      return
    }

    let option = arguments["wordplay"] as? NSNumber
    let wordplay = option.map { option in
      CFGetTypeID(option) == CFBooleanGetTypeID() && option.boolValue
    } ?? false
    let current = Session(
      id: id, recognizer: recognizer, deadline: deadline, wordplay: wordplay, reply: reply
    )
    session = current
    scheduleTimeout(current, deadline: deadline)

    SFSpeechRecognizer.requestAuthorization { [weak self, weak current] status in
      DispatchQueue.main.async {
        guard let self = self, let current = current, self.canContinue(current) else { return }
        guard status == .authorized else {
          self.finish(current)
          return
        }
        AVAudioSession.sharedInstance().requestRecordPermission { [weak self, weak current] granted in
          DispatchQueue.main.async {
            guard let self = self, let current = current, self.canContinue(current) else { return }
            if granted {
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

  @available(iOS 13.0, *)
  private func beginListening(_ current: Session) {
    guard current.recognizer.supportsOnDeviceRecognition, current.recognizer.isAvailable else {
      finish(current)
      return
    }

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

      let request = SFSpeechAudioBufferRecognitionRequest()
      request.requiresOnDeviceRecognition = true
      request.shouldReportPartialResults = true
      current.request = request
      input.installTap(onBus: 0, bufferSize: 1024, format: nil) { buffer, _ in
        request.append(buffer)
      }
      current.engine = engine
      current.task = current.recognizer.recognitionTask(with: request) { [weak self, weak current] result, error in
        DispatchQueue.main.async {
          guard let self = self, let current = current, self.canContinue(current) else { return }
          if let result = result {
            let transcript = result.bestTranscription.formattedString
            var payload: [String: Any] = ["id": current.id, "text": transcript]
            if current.wordplay && result.isFinal {
              var seen: Set<String> = [transcript.trimmingCharacters(in: .whitespacesAndNewlines)]
              payload["alternatives"] = Array(result.transcriptions.prefix(3)
                .map { $0.formattedString.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty && seen.insert($0).inserted }
                .prefix(2))
            }
            self.channel.invokeMethod("text", arguments: payload)
          }
          if error != nil || result?.isFinal == true {
            self.finish(current)
          }
        }
      }
      try engine.start()
      guard canContinue(current) else { return }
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
    if let engine = current.engine {
      engine.stop()
      engine.inputNode.removeTap(onBus: 0)
    }
    current.request?.endAudio()
    current.task?.cancel()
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
