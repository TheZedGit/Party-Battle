package gr.partybattle.party_battle

import android.app.NotificationManager
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.SoundPool
import android.os.Build
import android.view.HapticFeedbackConstants
import io.flutter.FlutterInjector
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.IOException

internal class GameFeedback(
    private val activity: MainActivity,
    messenger: BinaryMessenger,
) {
    private val audibleCues = setOf("correct", "wrong", "timeout", "power", "reward")
    private val channel = MethodChannel(messenger, "party_battle/feedback")
    private val pool = SoundPool.Builder()
        .setMaxStreams(1)
        .setAudioAttributes(
            AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build(),
        )
        .build()
    private val soundIds = mutableMapOf<String, Int>()
    private val readyIds = mutableSetOf<Int>()
    private var streamId = 0
    private var resumed = false

    init {
        // Constructed on the UI looper. Load completion only marks readiness.
        pool.setOnLoadCompleteListener { _, id, status ->
            if (status == 0) readyIds.add(id)
        }
        val loader = FlutterInjector.instance().flutterLoader()
        for (cue in audibleCues) {
            val key = loader.getLookupKeyForAsset("assets/sfx/$cue.wav")
            try {
                activity.assets.openFd(key).use { descriptor ->
                    val id = pool.load(descriptor, 1)
                    if (id != 0) soundIds[cue] = id
                }
            } catch (_: IOException) {
                // A missing/unreadable sample must not prevent haptic feedback.
            }
        }
        channel.setMethodCallHandler { call, result ->
            if (call.method != "play") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val arguments = call.arguments as? Map<*, *>
            val cue = arguments?.let { it["cue"] as? String }
            val sound = arguments?.let { it["sound"] as? Boolean }
            val haptic = arguments?.let { it["haptic"] as? Boolean }
            if (cue == null || (cue !in audibleCues && cue != "warning") ||
                sound == null || haptic == null
            ) {
                result.success(false)
                return@setMethodCallHandler
            }
            result.success(play(cue, sound, haptic))
        }
    }

    fun resume() {
        resumed = true
    }

    fun pause() {
        resumed = false
        if (streamId != 0) pool.stop(streamId)
        streamId = 0
    }

    fun close() {
        channel.setMethodCallHandler(null)
        pause()
        pool.setOnLoadCompleteListener(null)
        pool.release()
    }

    private fun play(cue: String, sound: Boolean, haptic: Boolean): Boolean {
        if (!resumed) return false
        val id = soundIds[cue]
        if (sound && id != null && id in readyIds && systemAllowsSound()) {
            if (streamId != 0) pool.stop(streamId)
            streamId = pool.play(id, 1f, 1f, 1, 0, 1f)
        }
        if (haptic) activity.window.decorView.performHapticFeedback(hapticEffect(cue))
        return !sound || cue == "warning" || id != null
    }

    private fun systemAllowsSound(): Boolean {
        val audio = activity.getSystemService(AudioManager::class.java)
        val notifications = activity.getSystemService(NotificationManager::class.java)
        return audio?.ringerMode == AudioManager.RINGER_MODE_NORMAL &&
            notifications?.currentInterruptionFilter == NotificationManager.INTERRUPTION_FILTER_ALL
    }

    private fun hapticEffect(cue: String): Int {
        return when {
            cue == "warning" -> HapticFeedbackConstants.CLOCK_TICK
            Build.VERSION.SDK_INT < Build.VERSION_CODES.R -> HapticFeedbackConstants.VIRTUAL_KEY
            cue == "wrong" || cue == "timeout" -> HapticFeedbackConstants.REJECT
            cue == "correct" || cue == "reward" -> HapticFeedbackConstants.CONFIRM
            else -> HapticFeedbackConstants.CONTEXT_CLICK
        }
    }
}
