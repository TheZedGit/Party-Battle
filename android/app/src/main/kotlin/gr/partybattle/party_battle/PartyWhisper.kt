package gr.partybattle.party_battle

import android.content.Context
import android.system.ErrnoException
import android.system.Os
import androidx.annotation.Keep
import java.io.File
import java.io.IOException
import java.security.DigestInputStream
import java.security.MessageDigest
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicLong

@Keep
internal object PartyWhisper {
    private const val MODEL_NAME = "ggml-small-q5_1.bin"
    private const val MODEL_SHA256 = "ae85e4a935d7a567bd102fe55afc16bb595bdb618e11b2fc7591bc08120411bb"
    private val preparation = Executors.newSingleThreadExecutor()
    private val generation = AtomicLong()
    private val loaded by lazy {
        try {
            System.loadLibrary("party_whisper")
            true
        } catch (_: LinkageError) {
            false
        }
    }
    private var prepared = false

    fun nextGeneration(): Long = generation.incrementAndGet()

    fun prepareAsync(context: Context, complete: (Boolean) -> Unit) {
        preparation.execute {
            if (loaded && !prepared) {
                prepared = try {
                    prepare(verifiedModel(context).absolutePath)
                } catch (_: IOException) {
                    false
                } catch (_: ErrnoException) {
                    false
                } catch (_: RuntimeException) {
                    false
                } catch (_: LinkageError) {
                    false
                }
            }
            complete(prepared)
        }
    }

    private fun verifiedModel(context: Context): File {
        val directory = context.noBackupFilesDir
        val target = File(directory, MODEL_NAME)
        if (target.isFile && target.inputStream().use { source ->
                val digest = MessageDigest.getInstance("SHA-256")
                val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
                val stream = DigestInputStream(source, digest)
                while (stream.read(buffer) != -1) {
                    // The digest stream hashes each block as it is read.
                }
                matches(digest)
            }
        ) return target

        val staging = File(directory, "$MODEL_NAME.tmp")
        try {
            val digest = MessageDigest.getInstance("SHA-256")
            context.assets.open(MODEL_NAME).use { source ->
                staging.outputStream().use { destination ->
                    DigestInputStream(source, digest).copyTo(destination)
                    if (!matches(digest)) throw IOException("Whisper model checksum mismatch")
                    destination.fd.sync()
                }
            }
            Os.rename(staging.absolutePath, target.absolutePath)
            return target
        } finally {
            staging.delete()
        }
    }

    private fun matches(digest: MessageDigest): Boolean =
        digest.digest().joinToString("") { "%02x".format(it) } == MODEL_SHA256

    private external fun prepare(path: String): Boolean
    external fun begin(generation: Long)
    external fun feed(generation: Long, pcm: FloatArray, count: Int)
    external fun signal(generation: Long): Int
    external fun poll(generation: Long): ByteArray?
    external fun stop(generation: Long)
}
