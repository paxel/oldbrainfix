package io.github.paxel.oldbrainfix

import android.content.Context
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Process
import java.io.File
import java.io.InputStream
import java.io.OutputStream
import java.net.URL
import java.nio.ByteOrder
import java.security.MessageDigest
import java.util.concurrent.Executors
import javax.net.ssl.HttpsURLConnection

/**
 * whisper.cpp through the app's JNI bridge (cpp/whisper_jni.cpp). Null
 * handles mean "no model loaded". [loaded] is false where the library is
 * not built for the Device's ABI: then there is no transcription, and
 * nothing crashes.
 */
object WhisperNative {
    val loaded: Boolean = runCatching { System.loadLibrary("oldbrainfix_whisper") }.isSuccess

    external fun open(model: String): Long

    /**
     * [english] and [german] are the UTF-8 prompts Whisper is led in
     * with, whichever language it hears; empty for none.
     */
    external fun transcribe(
        context: Long,
        samples: FloatArray,
        threads: Int,
        english: ByteArray,
        german: ByteArray,
    ): String?

    external fun close(context: Long)
}

/**
 * Transcripts for voice Notes (ADR 0007): Whisper on the phone, with a
 * model the user fetched on request, from Old Brain Fix's own GitHub
 * release or from a file of their own. The app's Dart side checks every
 * model against the checksum it pins before it is kept or used; this
 * only moves the bytes and says what their SHA-256 is.
 *
 * The model lives in the no-backup files: 142 MB has no place in a
 * backup, and it can always be fetched again. Its SHA-256 is recorded
 * with its size and modification time when it is kept, so a start reads
 * the whole file again only when it changed.
 */
class Speech(private val context: Context) {
    /** The one thread transcribing: recordings go one at a time, each [atBackgroundPriority]. */
    private val worker = Executors.newSingleThreadExecutor()

    /** The model loaded on [worker], until [idle]; 0 while none is. */
    private var loadedModel = 0L

    @Volatile
    private var cancelled = false

    /** Whether Pause on the page Running holds the download or copy (obf-1325). */
    @Volatile
    private var paused = false

    /** How often Pause held it, so a connection a pause outlasted is told apart. */
    @Volatile
    private var pauses = 0

    /** The SHA-256 of the model on the side, until it is kept or dropped. */
    @Volatile
    private var incomingHash: String? = null

    private val dir: File
        get() = File(context.noBackupFilesDir, "whisper").apply { mkdirs() }

    /**
     * The model in use, once it was checked and kept: base or small,
     * whichever was chosen last. A new one replaces it in one rename, so
     * only the chosen one is kept.
     */
    private val modelFile: File
        get() = File(dir, MODEL_NAME)

    /** A model on its way in: downloaded or picked, not yet checked. */
    private val incomingFile: File
        get() = File(dir, "$MODEL_NAME.part")

    /** The [modelFile]'s SHA-256 with its size and modification time then. */
    private val recordFile: File
        get() = File(dir, "$MODEL_NAME.checked")

    /** Whether the phone is online through mobile data now. */
    fun onMobileData(): Boolean = try {
        val connectivity = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        connectivity.getNetworkCapabilities(connectivity.activeNetwork)
            ?.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) == true
    } catch (e: SecurityException) {
        false
    }

    /**
     * The SHA-256 of the model in use, or null when there is none: as
     * recorded, unless the file changed since.
     */
    fun modelHash(): String? = checkedHash(modelFile, recordFile) { it.inputStream() }

    /**
     * Downloads [url] to the side and answers its SHA-256, or null when
     * it failed or was [cancel]led. Only HTTPS. [progress] hears the
     * bytes so far and the whole size, -1 while unknown.
     */
    fun download(url: String, progress: (Long, Long) -> Unit): String? {
        cancelled = false
        paused = false
        val file = incomingFile.apply { delete() }
        return try {
            file.outputStream().use { fetch(url, it, progress) }
        } catch (e: Exception) {
            null
        }.also {
            incomingHash = it
            if (it == null) file.delete()
        }
    }

    /**
     * Fetches [url] into [output]; its SHA-256, or null. A connection that
     * broke while Pause held it is taken up again with a range request
     * from the bytes in (obf-1325), at most [MAX_RESUMES] times.
     */
    private fun fetch(url: String, output: OutputStream, progress: (Long, Long) -> Unit): String? {
        val digest = MessageDigest.getInstance("SHA-256")
        var received = 0L
        var total = -1L
        var resumes = 0
        while (true) {
            val connection = URL(url).openConnection() as? HttpsURLConnection ?: return null
            try {
                connection.instanceFollowRedirects = true
                connection.connectTimeout = TIMEOUT_MS
                connection.readTimeout = TIMEOUT_MS
                if (received > 0) connection.setRequestProperty("Range", "bytes=$received-")
                val expected = if (received > 0) HttpsURLConnection.HTTP_PARTIAL else HttpsURLConnection.HTTP_OK
                if (connection.responseCode != expected) return null
                if (received == 0L) total = connection.contentLengthLong
                val held = pauses
                try {
                    connection.inputStream.use { input ->
                        received = copyOn(input, output, digest, received, { holdWhilePaused() }) {
                            progress(it, total)
                        } ?: return null
                    }
                } catch (e: java.io.IOException) {
                    if (pauses == held || cancelled || resumes >= MAX_RESUMES) return null
                    resumes++
                    continue
                }
                return hex(digest.digest())
            } finally {
                connection.disconnect()
            }
        }
    }

    /** Waits while Pause holds the copy; whether it was cancelled. */
    private fun holdWhilePaused(): Boolean {
        while (paused && !cancelled) Thread.sleep(HOLD_MS)
        return cancelled
    }

    /** Copies a model the user picked to the side; its SHA-256, or null. */
    fun takeIn(input: () -> InputStream?): String? {
        cancelled = false
        val file = incomingFile.apply { delete() }
        return try {
            input()?.use { stream -> file.outputStream().use { copyHashing(stream, it, { holdWhilePaused() }) } }
        } catch (e: Exception) {
            null
        }.also {
            incomingHash = it
            if (it == null) file.delete()
        }
    }

    /** Stops a download or copy running. */
    fun cancel() {
        cancelled = true
        paused = false
    }

    /** Holds the download or copy running where it is, until [resume] (obf-1325). */
    fun pause() {
        pauses++
        paused = true
    }

    /** Goes on with the download or copy [pause] held. */
    fun resume() {
        paused = false
    }

    /**
     * Keeps the model waiting on the side as the one in use, and records
     * the SHA-256 it was fetched with.
     */
    fun install(): Boolean {
        val incoming = incomingFile
        if (!incoming.isFile) return false
        worker.submit { closeModel() }.get()
        val hash = incomingHash
        incomingHash = null
        return keep(incoming, modelFile, recordFile, hash)
    }

    /** Drops the model waiting on the side. */
    fun discard() {
        incomingHash = null
        incomingFile.delete()
    }

    /** Drops the model in use. */
    fun remove() {
        worker.submit { closeModel() }.get()
        recordFile.delete()
        modelFile.delete()
    }

    /**
     * The Transcript of the voice recording [bytes], on the transcribing
     * thread, Whisper led in with [prompts]: [done] hears its text, or
     * null when it could not be read or there is no model.
     */
    fun transcribe(bytes: ByteArray, prompts: Prompts, done: (String?) -> Unit) {
        worker.execute(
            atBackgroundPriority {
                done(runCatching { transcribeNow(bytes, prompts) }.getOrNull())
            },
        )
    }

    /** Nothing more to transcribe for now: the model's memory goes. */
    fun idle() {
        worker.execute { closeModel() }
    }

    /** Lets go of everything; the app is gone. */
    fun release() {
        cancel()
        idle()
        worker.shutdown()
    }

    private fun transcribeNow(bytes: ByteArray, prompts: Prompts): String? {
        if (!WhisperNative.loaded || !modelFile.isFile) return null
        val file = File(context.cacheDir, "transcribing.${Voice.extension(bytes)}").apply { writeBytes(bytes) }
        val samples = try {
            decode(file) ?: return null
        } finally {
            file.delete()
        }
        if (loadedModel == 0L) loadedModel = WhisperNative.open(modelFile.path)
        if (loadedModel == 0L) return null
        val threads = whisperThreadsFor(Runtime.getRuntime().availableProcessors())
        return WhisperNative.transcribe(
            loadedModel,
            samples,
            threads,
            prompts.english.toByteArray(Charsets.UTF_8),
            prompts.german.toByteArray(Charsets.UTF_8),
        )?.trim()
    }

    private fun closeModel() {
        if (loadedModel != 0L) WhisperNative.close(loadedModel)
        loadedModel = 0L
    }

    /** What Whisper is led in with, by the language it hears (lib/…/speech_platform.dart). */
    data class Prompts(val english: String = "", val german: String = "")

    /**
     * Why a sound file cannot be transcribed: its [kind], one of the
     * constants below, and the [format] (MIME type) it is in, when known.
     */
    data class Problem(val kind: String, val format: String?) {
        companion object {
            /** No sound found: not a sound file, or a damaged one. */
            const val UNREADABLE = "unreadable"

            /** A format this phone has no decoder for. */
            const val UNSUPPORTED = "unsupported"
        }
    }

    /** A recording to transcribe and its [Prompts], as the channel hands them over. */
    class Request(val bytes: ByteArray, val prompts: Prompts)

    /** A model's SHA-256 as recorded, with its size in bytes and modification time in milliseconds then. */
    data class ModelRecord(val sha256: String, val size: Long, val modified: Long)

    companion object {
        /** The model in use, named after the first one there was, whichever it is now. */
        const val MODEL_NAME = "ggml-base.bin"
        private const val TIMEOUT_MS = 30_000

        /** How often a held copy looks whether it may go on. */
        private const val HOLD_MS = 200L

        /** How often a download takes up a connection a pause outlasted. */
        private const val MAX_RESUMES = 3
        private const val TIMEOUT_US = 10_000L

        /**
         * Why the sound file [file] cannot be decoded here as [decode]
         * would, or null when it can: [Problem.UNREADABLE] when no sound
         * is found in it, [Problem.UNSUPPORTED] when this phone has no
         * decoder for its format. Only opens the decoder, decodes nothing.
         */
        fun problem(file: File): Problem? {
            val extractor = MediaExtractor()
            try {
                try {
                    extractor.setDataSource(file.path)
                } catch (e: Exception) {
                    return Problem(Problem.UNREADABLE, null)
                }
                val format = (0 until extractor.trackCount).map(extractor::getTrackFormat).firstOrNull {
                    it.getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true
                } ?: return Problem(Problem.UNREADABLE, null)
                val mime = format.getString(MediaFormat.KEY_MIME)
                var codec: MediaCodec? = null
                return try {
                    codec = MediaCodec.createDecoderByType(mime ?: return Problem(Problem.UNREADABLE, null))
                    codec.configure(format, null, null, 0)
                    null
                } catch (e: Exception) {
                    Problem(Problem.UNSUPPORTED, mime)
                } finally {
                    codec?.release()
                }
            } finally {
                extractor.release()
            }
        }

        /**
         * The recording in [file] as Whisper hears it: 16 kHz mono
         * samples from -1 to 1, decoded by the Device's own MediaCodec;
         * null when it cannot be read.
         */
        fun decode(file: File): FloatArray? {
            val extractor = MediaExtractor()
            var codec: MediaCodec? = null
            try {
                extractor.setDataSource(file.path)
                val track = (0 until extractor.trackCount).firstOrNull {
                    extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true
                } ?: return null
                extractor.selectTrack(track)
                val format = extractor.getTrackFormat(track)
                val decoder = MediaCodec.createDecoderByType(format.getString(MediaFormat.KEY_MIME) ?: return null)
                codec = decoder
                decoder.configure(format, null, null, 0)
                decoder.start()
                // What comes out may differ from what went in: read it
                // from the decoder's output format.
                var rate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                var channels = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                var floats = false
                val pcm = FloatCollector()
                val info = MediaCodec.BufferInfo()
                var inputDone = false
                while (true) {
                    if (!inputDone) {
                        val index = decoder.dequeueInputBuffer(TIMEOUT_US)
                        if (index >= 0) {
                            val buffer = decoder.getInputBuffer(index) ?: return null
                            val size = extractor.readSampleData(buffer, 0)
                            if (size < 0) {
                                decoder.queueInputBuffer(index, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                                inputDone = true
                            } else {
                                decoder.queueInputBuffer(index, 0, size, extractor.sampleTime, 0)
                                extractor.advance()
                            }
                        }
                    }
                    val index = decoder.dequeueOutputBuffer(info, TIMEOUT_US)
                    if (index == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        val out = decoder.outputFormat
                        rate = out.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                        channels = out.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                        floats = out.containsKey(MediaFormat.KEY_PCM_ENCODING) &&
                            out.getInteger(MediaFormat.KEY_PCM_ENCODING) == AudioFormat.ENCODING_PCM_FLOAT
                    } else if (index >= 0) {
                        val buffer = decoder.getOutputBuffer(index) ?: return null
                        buffer.position(info.offset)
                        buffer.limit(info.offset + info.size)
                        buffer.order(ByteOrder.nativeOrder())
                        if (floats) {
                            val chunk = FloatArray(info.size / 4)
                            buffer.asFloatBuffer().get(chunk)
                            pcm.add(chunk)
                        } else {
                            val chunk = ShortArray(info.size / 2)
                            buffer.asShortBuffer().get(chunk)
                            pcm.add(pcm16ToFloat(chunk))
                        }
                        decoder.releaseOutputBuffer(index, false)
                        if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
                    }
                }
                return toWhisper(pcm.toArray(), channels, rate)
            } catch (e: Exception) {
                return null
            } finally {
                codec?.runCatching { stop() }
                codec?.release()
                extractor.release()
            }
        }

        /**
         * The channel's "transcribe" arguments as a [Request]: a map with
         * the recording's `bytes` and the `english` and `german` prompts;
         * null without bytes. A missing prompt is none.
         */
        fun request(arguments: Any?): Request? {
            val map = arguments as? Map<*, *> ?: return null
            val bytes = map["bytes"] as? ByteArray ?: return null
            return Request(
                bytes,
                Prompts(
                    english = map["english"] as? String ?: "",
                    german = map["german"] as? String ?: "",
                ),
            )
        }

        /** Whisper's own rate. */
        const val WHISPER_RATE = 16_000

        /** 16-bit PCM samples as floats from -1 to 1. */
        fun pcm16ToFloat(samples: ShortArray): FloatArray =
            FloatArray(samples.size) { samples[it] / 32768f }

        /**
         * [interleaved] samples of [channels] channels at [rate] as
         * Whisper wants them: mono, the channels averaged, at 16 kHz.
         * A recording made by [Voice] already is, and comes back as it is.
         */
        fun toWhisper(interleaved: FloatArray, channels: Int, rate: Int): FloatArray =
            resample(downmix(interleaved, channels), rate, WHISPER_RATE)

        /** The average of the [channels] channels of [interleaved]; a cut-off last frame is dropped. */
        fun downmix(interleaved: FloatArray, channels: Int): FloatArray {
            if (channels <= 1) return interleaved
            return FloatArray(interleaved.size / channels) { frame ->
                var sum = 0f
                for (c in 0 until channels) sum += interleaved[frame * channels + c]
                sum / channels
            }
        }

        /** [samples] at [from] Hz linearly interpolated to [to] Hz. */
        fun resample(samples: FloatArray, from: Int, to: Int): FloatArray {
            if (from == to || samples.isEmpty() || from <= 0) return samples
            val count = (samples.size.toLong() * to / from).toInt()
            val step = from.toDouble() / to
            return FloatArray(count) { i ->
                val at = i * step
                val left = at.toInt().coerceAtMost(samples.size - 1)
                val right = (left + 1).coerceAtMost(samples.size - 1)
                val part = (at - left).toFloat()
                samples[left] + (samples[right] - samples[left]) * part
            }
        }

        /** How many threads RustO gets on [cores] cores: one is left for the app, at most four. */
        fun threadsFor(cores: Int): Int = (cores - 1).coerceIn(1, 4)

        /**
         * How many threads Whisper gets on [cores] cores: at most two, so
         * the app stays quick while it transcribes (obf-1030).
         */
        fun whisperThreadsFor(cores: Int): Int = cores.coerceIn(1, 2)

        /**
         * [task] at Android's background priority, set first on the thread
         * that runs it: the threads whisper.cpp starts from there keep
         * that priority (obf-1030). Set anew for each task, since the
         * runtime may on occasion reset it.
         */
        fun atBackgroundPriority(
            setPriority: (Int) -> Unit = Process::setThreadPriority,
            task: () -> Unit,
        ): Runnable = Runnable {
            setPriority(Process.THREAD_PRIORITY_BACKGROUND)
            task()
        }

        /**
         * Copies [input] to [output] and answers the SHA-256 of what was
         * copied, as lowercase hex; null when [stop] said so on the way.
         * [copied] hears the bytes so far, about every megabyte and at
         * the end.
         */
        /**
         * Copies [input] on to [output], [digest] hearing every byte, from
         * [from] bytes in; the bytes in at the end, or null once [stop]
         * says so. [copied] hears the bytes so far about every megabyte.
         */
        fun copyOn(
            input: InputStream,
            output: OutputStream,
            digest: MessageDigest,
            from: Long,
            stop: () -> Boolean,
            copied: (Long) -> Unit = {},
        ): Long? {
            val buffer = ByteArray(64 * 1024)
            var total = from
            var told = from
            while (true) {
                if (stop()) return null
                val read = input.read(buffer)
                if (read < 0) break
                digest.update(buffer, 0, read)
                output.write(buffer, 0, read)
                total += read
                if (total - told >= 1 shl 20) {
                    told = total
                    copied(total)
                }
            }
            copied(total)
            return total
        }

        fun copyHashing(
            input: InputStream,
            output: OutputStream,
            stop: () -> Boolean = { false },
            copied: (Long) -> Unit = {},
        ): String? {
            val digest = MessageDigest.getInstance("SHA-256")
            val buffer = ByteArray(64 * 1024)
            var total = 0L
            var told = 0L
            while (true) {
                if (stop()) return null
                val read = input.read(buffer)
                if (read < 0) break
                digest.update(buffer, 0, read)
                output.write(buffer, 0, read)
                total += read
                if (total - told >= 1 shl 20) {
                    told = total
                    copied(total)
                }
            }
            copied(total)
            return hex(digest.digest())
        }

        /**
         * The SHA-256 of [model], or null when there is none. It is taken
         * from [record] while the file's size and modification time are
         * still the ones recorded; else the whole file is read through
         * [open] and hashed, and the record written anew.
         */
        fun checkedHash(model: File, record: File, open: (File) -> InputStream): String? {
            if (!model.isFile) return null
            val recorded = readRecord(record)
            if (recorded != null && recorded.size == model.length() && recorded.modified == model.lastModified()) {
                return recorded.sha256
            }
            val hash = try {
                open(model).use { copyHashing(it, Nowhere) }
            } catch (e: Exception) {
                null
            } ?: return null
            writeRecord(model, record, hash)
            return hash
        }

        /**
         * Moves [incoming] to [model] and records [hash] for it, if there
         * is one; whether it moved. The record of the model before goes
         * first, so it never stands for another file.
         */
        fun keep(incoming: File, model: File, record: File, hash: String?): Boolean {
            record.delete()
            if (!incoming.renameTo(model)) return false
            if (hash != null) writeRecord(model, record, hash)
            return true
        }

        /**
         * Records [sha256] for [model] with its size and modification time
         * now, in [record]: one line, `<sha256> <bytes> <milliseconds>`.
         * Written to the side and renamed, so it is whole or not there.
         */
        fun writeRecord(model: File, record: File, sha256: String) {
            val side = File(record.path + ".part")
            try {
                side.writeText("$sha256 ${model.length()} ${model.lastModified()}\n")
                if (!side.renameTo(record)) side.delete()
            } catch (e: Exception) {
                side.delete()
            }
        }

        /**
         * The record in [record], or null when there is none or it is not
         * one: anything but a lowercase hex SHA-256, a size and a time is
         * no record, so the model is hashed again rather than dropped.
         */
        fun readRecord(record: File): ModelRecord? {
            val parts = try {
                if (!record.isFile) return null
                record.readText().trim().split(' ')
            } catch (e: Exception) {
                return null
            }
            if (parts.size != 3 || !SHA256.matches(parts[0])) return null
            val size = parts[1].toLongOrNull() ?: return null
            val modified = parts[2].toLongOrNull() ?: return null
            return ModelRecord(parts[0], size, modified)
        }

        private val SHA256 = Regex("[0-9a-f]{64}")

        /** [bytes] as lowercase hex. */
        fun hex(bytes: ByteArray): String =
            bytes.joinToString("") { "%02x".format(it.toInt() and 0xFF) }
    }
}

/** Where bytes go that are only hashed. */
private object Nowhere : OutputStream() {
    override fun write(b: Int) {}

    override fun write(b: ByteArray, off: Int, len: Int) {}
}

/** Float chunks gathered while decoding, joined once at the end. */
private class FloatCollector {
    private val chunks = mutableListOf<FloatArray>()
    private var size = 0

    fun add(chunk: FloatArray) {
        chunks += chunk
        size += chunk.size
    }

    fun toArray(): FloatArray {
        val all = FloatArray(size)
        var at = 0
        for (chunk in chunks) {
            chunk.copyInto(all, at)
            at += chunk.size
        }
        return all
    }
}
