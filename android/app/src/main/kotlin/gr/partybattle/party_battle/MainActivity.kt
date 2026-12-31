package gr.partybattle.party_battle

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.speech.RecognitionListener
import android.speech.RecognitionSupport
import android.speech.RecognitionSupportCallback
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private companion object {
        const val CHANNEL = "party_battle/judge"
        const val LANGUAGE = "el-GR"
        const val MICROPHONE_REQUEST = 7291
    }

    private class Listening(
        val id: String,
        var deadline: Long,
        var startReply: MethodChannel.Result?,
        val wordplay: Boolean,
    ) {
        var recognizer: SpeechRecognizer? = null
        var waitingForResume = false
        lateinit var timeout: Runnable
    }

    private val handler = Handler(Looper.getMainLooper())
    private var feedback: GameFeedback? = null
    private var channel: MethodChannel? = null
    private var saveChannel: MethodChannel? = null
    private var listening: Listening? = null
    private var permissionSession: Listening? = null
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
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).apply {
            setMethodCallHandler { call, result ->
                if (call.method == "uptime") {
                    result.success(SystemClock.elapsedRealtime())
                    return@setMethodCallHandler
                }
                val id = call.argument<String>("id")
                val deadline = call.argument<Number>("deadline")?.toLong()
                val duration = call.argument<Int>("ms")?.let {
                    val remaining = deadline?.minus(SystemClock.elapsedRealtime()) ?: 60000L
                    minOf(it.toLong(), remaining.coerceIn(0L, 60000L)).toInt()
                }
                when (call.method) {
                    "start" -> start(id, duration, call.argument<Any>("wordplay") == true, result)
                    "renew" -> result.success(renew(id, duration))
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
        feedback?.close()
        feedback = null
        listening?.let(::finish)
        channel?.setMethodCallHandler(null)
        channel = null
        saveChannel?.setMethodCallHandler(null)
        saveChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun start(id: String?, ms: Int?, wordplay: Boolean, result: MethodChannel.Result) {
        if (id.isNullOrBlank() || ms == null || ms <= 0 || !resumed ||
            listening != null || permissionSession != null ||
            Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
            !SpeechRecognizer.isOnDeviceRecognitionAvailable(this)
        ) {
            result.success(false)
            return
        }

        val session = Listening(id, SystemClock.elapsedRealtime() + ms, result, wordplay)
        session.timeout = Runnable { finish(session) }
        listening = session
        handler.postDelayed(session.timeout, ms.toLong())

        if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            prepareRecognizer(session)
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

    private fun renew(id: String?, ms: Int?): Boolean {
        val session = listening ?: return false
        if (session.id != id || ms == null || ms <= 0 || !isCurrent(session)) return false
        session.deadline = SystemClock.elapsedRealtime() + ms
        handler.removeCallbacks(session.timeout)
        handler.postDelayed(session.timeout, ms.toLong())
        return true
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != MICROPHONE_REQUEST) return
        val session = permissionSession ?: return
        permissionSession = null
        if (!isCurrent(session)) return
        if (grantResults.firstOrNull() != PackageManager.PERMISSION_GRANTED) {
            finish(session)
        } else if (resumed) {
            prepareRecognizer(session)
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
            prepareRecognizer(it)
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

    private fun prepareRecognizer(session: Listening) {
        if (!isCurrent(session) || Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
        try {
            val recognizer = SpeechRecognizer.createOnDeviceSpeechRecognizer(this)
            session.recognizer = recognizer
            recognizer.setRecognitionListener(listener(session))
            val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                putExtra(RecognizerIntent.EXTRA_LANGUAGE, LANGUAGE)
                putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
                putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true)
                if (session.wordplay) {
                    putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 3)
                }
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                recognizer.checkRecognitionSupport(intent, mainExecutor, object : RecognitionSupportCallback {
                    override fun onSupportResult(support: RecognitionSupport) {
                        if (support.installedOnDeviceLanguages.any { it.equals(LANGUAGE, ignoreCase = true) }) {
                            beginListening(session, recognizer, intent)
                        } else {
                            finish(session)
                        }
                    }

                    override fun onError(error: Int) = finish(session)
                })
            } else {
                beginListening(session, recognizer, intent)
            }
        } catch (_: RuntimeException) {
            finish(session)
        }
    }

    private fun beginListening(session: Listening, recognizer: SpeechRecognizer, intent: Intent) {
        if (!isCurrent(session)) return
        try {
            recognizer.startListening(intent)
        } catch (_: RuntimeException) {
            finish(session)
        }
    }

    private fun listener(session: Listening) = object : RecognitionListener {
        override fun onReadyForSpeech(params: Bundle?) {
            if (!isCurrent(session)) return
            session.startReply?.success(true)
            session.startReply = null
        }

        override fun onPartialResults(partialResults: Bundle?) = sendText(session, partialResults)

        override fun onResults(results: Bundle?) {
            sendText(session, results, isFinal = true)
            finish(session)
        }

        override fun onError(error: Int) = finish(session)
        override fun onBeginningOfSpeech() = Unit
        override fun onRmsChanged(rmsdB: Float) = Unit
        override fun onBufferReceived(buffer: ByteArray?) = Unit
        override fun onEndOfSpeech() = Unit
        override fun onEvent(eventType: Int, params: Bundle?) = Unit
    }

    private fun sendText(session: Listening, results: Bundle?, isFinal: Boolean = false) {
        if (!isCurrent(session) || session.startReply != null) return
        val hypotheses = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION) ?: return
        val transcript = hypotheses.firstOrNull()?.takeUnless { it.isBlank() } ?: return
        val payload = mutableMapOf<String, Any>("id" to session.id, "text" to transcript)
        if (session.wordplay && isFinal) {
            payload["alternatives"] = hypotheses.take(3).drop(1)
                .map { it.trim() }
                .filter { it.isNotEmpty() && it != transcript.trim() }
                .distinct()
        }
        channel?.invokeMethod("text", payload)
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
        session.recognizer?.let { recognizer ->
            try {
                recognizer.cancel()
            } catch (_: RuntimeException) {
                // The recognizer service may already have disconnected.
            }
            try {
                recognizer.destroy()
            } catch (_: RuntimeException) {
                // This session has already been detached from all callbacks.
            }
        }
        session.recognizer = null
        session.startReply?.success(false)
        session.startReply = null
        channel?.invokeMethod("ended", mapOf("id" to session.id))
    }
}
