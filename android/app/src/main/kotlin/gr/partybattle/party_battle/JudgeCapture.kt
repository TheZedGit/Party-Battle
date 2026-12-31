package gr.partybattle.party_battle

import android.annotation.SuppressLint
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.AudioRecordingConfiguration
import android.media.MediaRecorder
import android.os.Handler
import android.os.SystemClock

internal class JudgeCapture(
    private val generation: Long,
    deadline: Long,
    private val handler: Handler,
    private val onEnd: () -> Unit,
) {
    private companion object {
        const val SAMPLE_RATE = 16000
        const val CHUNK_SAMPLES = 320
        const val CHANNEL = AudioFormat.CHANNEL_IN_MONO
        const val ENCODING = AudioFormat.ENCODING_PCM_16BIT
    }

    @Volatile var deadline = deadline
    @Volatile var active = false
        private set
    private var recorder: AudioRecord? = null
    private val callback = object : AudioManager.AudioRecordingCallback() {
        override fun onRecordingConfigChanged(configs: List<AudioRecordingConfiguration>) {
            if (configs.any { config -> config.isClientSilenced }) onEnd()
        }
    }

    @SuppressLint("MissingPermission")
    fun start(): Boolean {
        val minimum = AudioRecord.getMinBufferSize(SAMPLE_RATE, CHANNEL, ENCODING)
        if (minimum <= 0 || SystemClock.elapsedRealtime() >= deadline) return false
        return try {
            val audio = AudioRecord(
                MediaRecorder.AudioSource.VOICE_RECOGNITION,
                SAMPLE_RATE,
                CHANNEL,
                ENCODING,
                maxOf(minimum, CHUNK_SAMPLES * 2 * Short.SIZE_BYTES),
            )
            recorder = audio
            if (audio.state != AudioRecord.STATE_INITIALIZED) return false
            audio.registerAudioRecordingCallback({ command -> handler.post(command) }, callback)
            if (SystemClock.elapsedRealtime() >= deadline) return false
            audio.startRecording()
            if (audio.recordingState != AudioRecord.RECORDSTATE_RECORDING ||
                audio.activeRecordingConfiguration?.isClientSilenced == true ||
                SystemClock.elapsedRealtime() >= deadline
            ) return false
            active = true
            Thread(::read, "judge-capture").start()
            true
        } catch (_: RuntimeException) {
            false
        }
    }

    private fun read() {
        val samples = ShortArray(CHUNK_SAMPLES)
        val pcm = FloatArray(CHUNK_SAMPLES)
        try {
            while (true) {
                val count = transfer(samples, pcm)
                if (count < 0) break
                if (count == 0) Thread.sleep(10)
            }
        } catch (_: RuntimeException) {
            // End the session if the input device disappears or loses permission.
        } catch (_: InterruptedException) {
            Thread.currentThread().interrupt()
        } finally {
            close()
            samples.fill(0)
            pcm.fill(0f)
            handler.post { onEnd() }
        }
    }

    @Synchronized
    private fun transfer(samples: ShortArray, pcm: FloatArray): Int {
        val audio = recorder ?: return AudioRecord.ERROR_INVALID_OPERATION
        if (SystemClock.elapsedRealtime() >= deadline) return AudioRecord.ERROR_INVALID_OPERATION
        val count = audio.read(samples, 0, samples.size, AudioRecord.READ_NON_BLOCKING)
        if (count > 0 && SystemClock.elapsedRealtime() < deadline) {
            for (index in 0 until count) pcm[index] = samples[index] / 32768f
            PartyWhisper.feed(generation, pcm, count)
        }
        return count
    }

    @Synchronized
    fun close() {
        val recorder = recorder ?: return
        this.recorder = null
        active = false
        try {
            recorder.stop()
        } catch (_: RuntimeException) {
            // The input may already have stopped.
        }
        try {
            recorder.unregisterAudioRecordingCallback(callback)
        } catch (_: RuntimeException) {
            // The input may have failed before callback registration.
        }
        try {
            recorder.release()
        } catch (_: RuntimeException) {
            // The input may already have disconnected.
        }
    }
}
