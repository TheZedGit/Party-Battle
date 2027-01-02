package gr.partybattle.party_battle

import android.Manifest
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private companion object {
        const val CHANNEL = "party_battle/judge"
        const val POLL_INTERVAL_MS = 100L
        const val MICROPHONE_REQUEST = 7291
    }

    private class Listening(
        val id: String,
        var deadline: Long,
        var startReply: MethodChannel.Result?,
        val generation: Long,
    ) {
        var capture: JudgeCapture? = null
        var signal = 0
        var engineActive = false
        lateinit var poll: Runnable
        var waitingForResume = false
        lateinit var timeout: Runnable
    }

    private val handler = Handler(Looper.getMainLooper())
    private var feedback: GameFeedback? = null
    private var channel: MethodChannel? = null
    private var saveChannel: MethodChannel? = null
    private var screenChannel: MethodChannel? = null
    private var listening: Listening? = null
    private var permissionSession: Listening? = null
    private var permissionReply: MethodChannel.Result? = null
    private var resumed = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        feedback = GameFeedback(this, flutterEngine.dartExecutor.binaryMessenger)
        if (resumed) feedback?.resume()
        saveChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "party_battle/save").apply {
            setMethodCallHandler { call, result ->
                if (call.method == "directory") {
                    result.success(noBackupFilesDir.absolutePath)
                } else {
                    result.notImplemented()
                }
            }
        }
        screenChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "party_battle/screen").apply {
            setMethodCallHandler { call, result ->
                if (call.method == "keepOn") {
                    if (call.arguments == true) {
                        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    } else {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    }
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
        }
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).apply {
            setMethodCallHandler { call, result ->
                if (call.method == "permission") {
                    if (!resumed || permissionReply != null || permissionSession != null || listening != null) {
                        result.success(false)
                    } else if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) {
                        result.success(true)
                    } else {
                        permissionReply = result
                        try {
                            requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), MICROPHONE_REQUEST)
                        } catch (_: RuntimeException) {
                            permissionReply = null
                            result.success(false)
                        }
                    }
                    return@setMethodCallHandler
                }
                if (call.method == "prepare") {
                    PartyWhisper.prepareAsync(applicationContext) { ready ->
                        handler.post { result.success(ready) }
                    }
                    return@setMethodCallHandler
                }
                if (call.method == "uptime") {
                    result.success(SystemClock.elapsedRealtime())
                    return@setMethodCallHandler
                }
                val id = call.argument<String>("id")
                val now = SystemClock.elapsedRealtime()
                val deadline = call.argument<Int>("ms")?.let { requested ->
                    val limit = call.argument<Number>("deadline")?.toLong() ?: Long.MAX_VALUE
                    minOf(limit, now + requested.coerceIn(0, 90000))
                }
                when (call.method) {
                    "start" -> start(id, deadline, result)
                    "renew" -> result.success(renew(id, deadline))
                    "stop" -> {
                        listening?.takeIf { it.id == id }?.let(::finish)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        permissionReply?.success(false)
        permissionReply = null
        feedback?.close()
        feedback = null
        listening?.let(::finish)
        channel?.setMethodCallHandler(null)
        channel = null
        saveChannel?.setMethodCallHandler(null)
        saveChannel = null
        screenChannel?.setMethodCallHandler(null)
        screenChannel = null
        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun start(id: String?, deadline: Long?, result: MethodChannel.Result) {
        if (id.isNullOrBlank() || deadline == null || deadline <= SystemClock.elapsedRealtime() ||
            !resumed || permissionReply != null || listening != null || permissionSession != null
        ) {
            result.success(false)
            return
        }

        val session = Listening(id, deadline, result, PartyWhisper.nextGeneration())
        session.timeout = Runnable { finish(session) }
        session.poll = Runnable { poll(session) }
        listening = session
        armTimeout(session)

        if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            prepareCapture(session)
        } else {
            permissionSession = session
            try {
                requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), MICROPHONE_REQUEST)
            } catch (_: RuntimeException) {
                permissionSession = null
                finish(session)
            }
        }
    }

    private fun renew(id: String?, deadline: Long?): Boolean {
        val session = listening ?: return false
        if (session.id != id || deadline == null || deadline <= SystemClock.elapsedRealtime() ||
            !isCurrent(session)
        ) return false
        session.capture?.deadline = deadline
        session.deadline = deadline
        armTimeout(session)
        return true
    }

    private fun armTimeout(session: Listening) {
        handler.removeCallbacks(session.timeout)
        handler.postDelayed(session.timeout, (session.deadline - SystemClock.elapsedRealtime()).coerceAtLeast(0))
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != MICROPHONE_REQUEST) return
        permissionReply?.let {
            permissionReply = null
            it.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
            return
        }
        val session = permissionSession ?: return
        permissionSession = null
        if (!isCurrent(session)) return
        if (grantResults.firstOrNull() != PackageManager.PERMISSION_GRANTED) {
            finish(session)
        } else if (resumed) {
            prepareCapture(session)
        } else {
            session.waitingForResume = true
        }
    }

    override fun onResume() {
        super.onResume()
        resumed = true
        feedback?.resume()
        listening?.takeIf { it.waitingForResume }?.let {
            it.waitingForResume = false
            prepareCapture(it)
        }
    }

    override fun onPause() {
        resumed = false
        feedback?.pause()
        // The system permission prompt itself can pause a visible activity.
        listening?.takeUnless { it === permissionSession }?.let(::finish)
        super.onPause()
    }

    override fun onStop() {
        listening?.let(::finish)
        super.onStop()
    }

    private fun prepareCapture(session: Listening) {
        if (!isCurrent(session) || !resumed) return
        PartyWhisper.prepareAsync(applicationContext) { prepared ->
            handler.post {
                if (!isCurrent(session) || !resumed) return@post
                if (prepared) beginCapture(session) else finish(session)
            }
        }
    }

    private fun beginCapture(session: Listening) {
        if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            finish(session)
            return
        }
        PartyWhisper.begin(session.generation)
        session.engineActive = true
        val capture = JudgeCapture(session.generation, session.deadline, handler) { finish(session) }
        session.capture = capture
        if (!capture.start()) {
            finish(session)
            return
        }
        if (!isCurrent(session)) return
        session.startReply?.success(true)
        session.startReply = null
        handler.postDelayed(session.poll, POLL_INTERVAL_MS)
    }

    private fun poll(session: Listening) {
        if (!isCurrent(session)) return
        if (session.capture?.active != true) {
            finish(session)
            return
        }
        val level = PartyWhisper.signal(session.generation)
        if (level > session.signal && session.id.startsWith("voice-check-")) {
            session.signal = level
            channel?.invokeMethod("signal", mapOf("id" to session.id, "level" to level))
        }
        val text = PartyWhisper.poll(session.generation)?.toString(Charsets.UTF_8)
        if (!isCurrent(session)) return
        if (!text.isNullOrBlank()) {
            channel?.invokeMethod("text", mapOf("id" to session.id, "text" to text, "segment" to true))
        }
        handler.postDelayed(session.poll, POLL_INTERVAL_MS)
    }

    private fun isCurrent(session: Listening): Boolean {
        if (listening !== session) return false
        if (SystemClock.elapsedRealtime() < session.deadline) return true
        finish(session)
        return false
    }

    private fun finish(session: Listening) {
        if (listening !== session) return
        listening = null
        handler.removeCallbacks(session.timeout)
        handler.removeCallbacks(session.poll)
        session.capture?.close()
        session.capture = null
        if (session.engineActive) PartyWhisper.stop(session.generation)
        session.startReply?.success(false)
        session.startReply = null
        channel?.invokeMethod("ended", mapOf("id" to session.id))
    }
}
