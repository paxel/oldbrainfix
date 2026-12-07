package io.github.paxel.oldbrainfix

import android.content.Context
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import androidx.core.content.FileProvider
import java.io.File
import java.nio.ByteOrder

/**
 * A Routine's sound of one's own (obf-1258, ADR 0086): a file picked or a
 * recording made in the Routine editor, under 30 seconds, made what every
 * Device keeps: mono at 44.1 kHz, AAC-LC in `.m4a`. Anything the phone's
 * decoders read converts; what lasts 30 seconds or more, by the file's
 * own length before converting and by what came out after, or holds no
 * sound, is refused with the reason. Nothing of the file but its sound
 * goes along: no tags, no location.
 *
 * The sounds the alarm plan rings lie in [DIR] under the app's files,
 * each as `<hash>.m4a`, handed over by the app and let go once no longer
 * planned. Auto Backup takes none of them ([AutoBackup.files]); the
 * system UI reads one through the app's FileProvider to ring it.
 */
object RingSounds {
    /** The directory under the app's files the planned sounds lie in. */
    const val DIR = "ring_sounds"

    /** What a planned sound starts with when it names a sound of one's own. */
    const val OWN = "own:"

    /** How long a sound of one's own lasts at most: it must be under it. */
    const val MAX_MS = 30_000L

    /** A recording stops by itself here, and is cut there. */
    const val RECORD_MS = 29_500L

    /** The most bytes a sound of one's own may weigh, as the core takes. */
    const val MAX_BYTES = 4 shl 20

    /** What a sound of one's own is made at. */
    const val RATE = 44_100
    const val BIT_RATE = 64_000
    private const val AAC = MediaFormat.MIMETYPE_AUDIO_AAC

    /** Whether [hash] is a SHA-256 as the core names a sound: 64 lowercase hex digits. */
    /** The SHA-256 of [bytes] in lower-case hex, as the cores name a blob. */
    fun sha256(bytes: ByteArray): String =
        java.security.MessageDigest.getInstance("SHA-256").digest(bytes).joinToString("") { "%02x".format(it) }

    fun isHash(hash: String): Boolean =
        hash.length == 64 && hash.all { it in '0'..'9' || it in 'a'..'f' }

    /** The hash a planned sound [named] names; null for anything else. */
    fun hashOf(named: String?): String? =
        named?.takeIf { it.startsWith(OWN) }?.removePrefix(OWN)?.takeIf(::isHash)

    /** The file name of the sound [hash]. */
    fun fileName(hash: String): String = "$hash.m4a"

    /** The hash the file [name] holds the sound of; null for any other file. */
    fun hashOfFile(name: String): String? =
        name.takeIf { it.endsWith(".m4a") }?.removeSuffix(".m4a")?.takeIf(::isHash)

    /** The files among [names] no longer planned by [planned], to delete; anything not a sound too. */
    fun stale(names: List<String>, planned: Set<String>): List<String> =
        names.filter { hashOfFile(it)?.let { hash -> hash !in planned } ?: true }.sorted()

    /** The hashes of [planned] no file among [names] holds, to be handed over. */
    fun lacking(names: List<String>, planned: List<String>): List<String> {
        val held = names.mapNotNull(::hashOfFile).toSet()
        return planned.filter { isHash(it) && it !in held }.distinct()
    }

    /** Whether [ms] is too long for a sound of one's own. */
    fun tooLong(ms: Long): Boolean = ms >= MAX_MS

    /** How long [frames] at [rate] last, in whole milliseconds. */
    fun lengthMs(frames: Long, rate: Int): Long = if (rate <= 0) 0 else frames * 1000 / rate

    /**
     * Why a file of [durationUs] microseconds, as its container says, is
     * refused before converting: its length in milliseconds when it is too
     * long; null when it is not, or does not say.
     */
    fun refusedBefore(durationUs: Long?): Long? =
        durationUs?.takeIf { it > 0 }?.let { it / 1000 }?.takeIf(::tooLong)

    /** The [interleaved] frames of [channels] each, mixed to one. */
    fun mono(interleaved: FloatArray, channels: Int): FloatArray {
        if (channels <= 1) return interleaved
        val frames = interleaved.size / channels
        return FloatArray(frames) { f ->
            var sum = 0f
            for (c in 0 until channels) sum += interleaved[f * channels + c]
            sum / channels
        }
    }

    /** How many samples at [RATE] [frames] at [rate] become. */
    fun resampledLength(frames: Int, rate: Int): Int =
        if (rate <= 0) 0 else ((frames.toLong() * RATE + rate - 1) / rate).toInt()

    /** [samples] at [rate], linearly resampled to [RATE]. */
    fun resample(samples: FloatArray, rate: Int): FloatArray {
        if (rate == RATE || samples.isEmpty()) return samples
        val step = rate.toDouble() / RATE
        val last = samples.size - 1
        return FloatArray(resampledLength(samples.size, rate)) { i ->
            val at = i * step
            val low = at.toInt().coerceAtMost(last)
            val high = (low + 1).coerceAtMost(last)
            val part = (at - low).toFloat()
            samples[low] + (samples[high] - samples[low]) * part
        }
    }

    /** [samples] as 16-bit little-endian PCM, as the encoder takes them. */
    fun pcm16(samples: FloatArray): ByteArray {
        val out = ByteArray(samples.size * 2)
        samples.forEachIndexed { i, sample ->
            val value = (sample.coerceIn(-1f, 1f) * Short.MAX_VALUE).toInt()
            out[i * 2] = value.toByte()
            out[i * 2 + 1] = (value shr 8).toByte()
        }
        return out
    }

    /** Whether [samples] hold nothing but silence. */
    fun silent(samples: FloatArray): Boolean = samples.all { it == 0f }

    /** What converting came to. */
    sealed class Converted {
        /** The `.m4a` [bytes], [ms] long. */
        class Made(val bytes: ByteArray, val ms: Long) : Converted()

        /** Refused: it lasts [ms], 30 seconds or more. */
        data class TooLong(val ms: Long) : Converted()

        /** Refused: nothing the phone decodes, or nothing but silence. */
        object NoSound : Converted()
    }

    /** [converted] as the app reads it, with the file's [name] for one picked. */
    fun answer(converted: Converted, name: String?): Map<String, Any?> = when (converted) {
        is Converted.Made -> buildMap {
            put("bytes", converted.bytes)
            put("ms", converted.ms)
            if (!name.isNullOrEmpty()) put("name", name)
        }
        is Converted.TooLong -> mapOf("refused" to "long", "ms" to converted.ms)
        Converted.NoSound -> mapOf("refused" to "sound")
    }

    /**
     * The sound [source] sets on an extractor, made a sound of one's own
     * in [work] (a directory of its own, emptied after), or why not; cut
     * at [cutMs] when given, as a recording is, else refused at 30
     * seconds. Slow: never on the main thread.
     */
    fun convert(work: File, cutMs: Long?, source: (MediaExtractor) -> Unit): Converted {
        work.mkdirs()
        val out = File(work, "converted.m4a").apply { delete() }
        val extractor = MediaExtractor()
        try {
            try {
                source(extractor)
            } catch (_: Exception) {
                return Converted.NoSound
            }
            val track = (0 until extractor.trackCount).firstOrNull {
                extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true
            } ?: return Converted.NoSound
            val format = extractor.getTrackFormat(track)
            if (cutMs == null) {
                val duration = if (format.containsKey(MediaFormat.KEY_DURATION)) {
                    format.getLong(MediaFormat.KEY_DURATION)
                } else {
                    null
                }
                refusedBefore(duration)?.let { return Converted.TooLong(it) }
            }
            extractor.selectTrack(track)
            val decoded = decode(extractor, format, cutMs ?: (MAX_MS + 1000)) ?: return Converted.NoSound
            val frames = if (cutMs != null) minOf(decoded.frames, decoded.kept.size.toLong()) else decoded.frames
            val ms = lengthMs(resampledLength(frames.toInt().coerceAtLeast(0), decoded.rate).toLong(), RATE)
            if (tooLong(ms)) return Converted.TooLong(ms)
            if (decoded.kept.isEmpty() || silent(decoded.kept)) return Converted.NoSound
            val samples = resample(decoded.kept, decoded.rate)
            if (!encode(samples, out)) return Converted.NoSound
            // Once more by what came out (obf-1258): never 30 seconds.
            val made = lengthMs(samples.size.toLong(), RATE)
            val written = durationMs(out) ?: made
            if (tooLong(made) || tooLong(written)) return Converted.TooLong(maxOf(made, written))
            val bytes = out.readBytes()
            if (bytes.size > MAX_BYTES || !Voice.complete(bytes)) return Converted.NoSound
            return Converted.Made(bytes, made)
        } catch (_: Exception) {
            return Converted.NoSound
        } finally {
            extractor.release()
            out.delete()
        }
    }

    /** What decoding came to: the mono samples kept, at [rate], of [frames] in all. */
    private class Decoded(val kept: FloatArray, val rate: Int, val frames: Long)

    /**
     * The track [format] selected on [extractor] decoded to mono, keeping
     * up to [keepMs]; the frames past it are counted, never kept, so a
     * long file tells its length without filling memory. Null where no
     * decoder reads it.
     */
    private fun decode(extractor: MediaExtractor, format: MediaFormat, keepMs: Long): Decoded? {
        val mime = format.getString(MediaFormat.KEY_MIME) ?: return null
        val codec = try {
            MediaCodec.createDecoderByType(mime)
        } catch (_: Exception) {
            return null
        }
        try {
            codec.configure(format, null, null, 0)
            codec.start()
            var rate = if (format.containsKey(MediaFormat.KEY_SAMPLE_RATE)) format.getInteger(MediaFormat.KEY_SAMPLE_RATE) else 0
            var channels = if (format.containsKey(MediaFormat.KEY_CHANNEL_COUNT)) format.getInteger(MediaFormat.KEY_CHANNEL_COUNT) else 1
            var float = false
            var kept = FloatArray(0)
            var keptSize = 0
            var frames = 0L
            var inputDone = false
            var idle = 0
            val info = MediaCodec.BufferInfo()
            fun outputFormat(out: MediaFormat) {
                if (out.containsKey(MediaFormat.KEY_SAMPLE_RATE)) rate = out.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                if (out.containsKey(MediaFormat.KEY_CHANNEL_COUNT)) channels = out.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                float = out.containsKey(MediaFormat.KEY_PCM_ENCODING) &&
                    out.getInteger(MediaFormat.KEY_PCM_ENCODING) == AudioFormat.ENCODING_PCM_FLOAT
            }
            while (true) {
                if (!inputDone) {
                    val index = codec.dequeueInputBuffer(TIMEOUT_US)
                    if (index >= 0) {
                        val buffer = codec.getInputBuffer(index) ?: return null
                        val size = extractor.readSampleData(buffer, 0)
                        if (size < 0) {
                            codec.queueInputBuffer(index, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            inputDone = true
                        } else {
                            codec.queueInputBuffer(index, 0, size, extractor.sampleTime, 0)
                            extractor.advance()
                        }
                    }
                }
                val index = codec.dequeueOutputBuffer(info, TIMEOUT_US)
                if (index == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    outputFormat(codec.outputFormat)
                    continue
                }
                if (index < 0) {
                    // A decoder that gives nothing for long is given up.
                    if (++idle > IDLE_TRIES) return null
                    continue
                }
                idle = 0
                val buffer = codec.getOutputBuffer(index)
                if (buffer != null && info.size > 0) {
                    if (rate <= 0) outputFormat(codec.getOutputFormat(index))
                    buffer.position(info.offset)
                    buffer.limit(info.offset + info.size)
                    val ordered = buffer.order(ByteOrder.nativeOrder())
                    val samples = if (float) {
                        val view = ordered.asFloatBuffer()
                        FloatArray(view.remaining()).also { view.get(it) }
                    } else {
                        val view = ordered.asShortBuffer()
                        FloatArray(view.remaining()) { view.get().toFloat() / Short.MAX_VALUE }
                    }
                    val mixed = mono(samples, channels.coerceAtLeast(1))
                    val keep = (keepMs * rate.coerceAtLeast(1) / 1000).toInt()
                    val room = (keep - keptSize).coerceIn(0, mixed.size)
                    if (room > 0) {
                        if (keptSize + room > kept.size) {
                            kept = kept.copyOf(maxOf(keptSize + room, kept.size * 2, rate.coerceAtLeast(1)))
                        }
                        System.arraycopy(mixed, 0, kept, keptSize, room)
                        keptSize += room
                    }
                    frames += mixed.size
                }
                codec.releaseOutputBuffer(index, false)
                if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
            }
            if (rate <= 0) return null
            return Decoded(kept.copyOf(keptSize), rate, frames)
        } finally {
            runCatching { codec.stop() }
            codec.release()
        }
    }

    /** [samples], mono at [RATE], encoded as AAC-LC into [out]; whether it was. */
    private fun encode(samples: FloatArray, out: File): Boolean {
        val format = MediaFormat.createAudioFormat(AAC, RATE, 1).apply {
            setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC)
            setInteger(MediaFormat.KEY_BIT_RATE, BIT_RATE)
            setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, INPUT_BYTES)
        }
        val codec = MediaCodec.createEncoderByType(AAC)
        // No location and no tags: the muxer writes only the track.
        val muxer = MediaMuxer(out.path, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        var track = -1
        var started = false
        try {
            codec.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            codec.start()
            val pcm = pcm16(samples)
            var offset = 0
            var inputDone = false
            var idle = 0
            val info = MediaCodec.BufferInfo()
            while (true) {
                if (!inputDone) {
                    val index = codec.dequeueInputBuffer(TIMEOUT_US)
                    if (index >= 0) {
                        val buffer = codec.getInputBuffer(index) ?: return false
                        buffer.clear()
                        val size = minOf(pcm.size - offset, buffer.capacity() and 1.inv())
                        buffer.put(pcm, offset, size)
                        val at = (offset / 2).toLong() * 1_000_000 / RATE
                        offset += size
                        val last = offset >= pcm.size
                        codec.queueInputBuffer(index, 0, size, at, if (last) MediaCodec.BUFFER_FLAG_END_OF_STREAM else 0)
                        inputDone = last
                    }
                }
                val index = codec.dequeueOutputBuffer(info, TIMEOUT_US)
                if (index == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    track = muxer.addTrack(codec.outputFormat)
                    muxer.start()
                    started = true
                    continue
                }
                if (index < 0) {
                    if (++idle > IDLE_TRIES) return false
                    continue
                }
                idle = 0
                val buffer = codec.getOutputBuffer(index)
                val config = info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG != 0
                if (buffer != null && info.size > 0 && !config && started) {
                    buffer.position(info.offset)
                    buffer.limit(info.offset + info.size)
                    muxer.writeSampleData(track, buffer, info)
                }
                codec.releaseOutputBuffer(index, false)
                if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
            }
            return started
        } finally {
            runCatching { codec.stop() }
            codec.release()
            if (started) runCatching { muxer.stop() }
            muxer.release()
        }
    }

    /** How long the sound in [file] lasts as its container says; null where it does not. */
    private fun durationMs(file: File): Long? {
        val extractor = MediaExtractor()
        return try {
            extractor.setDataSource(file.path)
            (0 until extractor.trackCount).firstNotNullOfOrNull {
                val format = extractor.getTrackFormat(it)
                if (format.containsKey(MediaFormat.KEY_DURATION)) format.getLong(MediaFormat.KEY_DURATION) / 1000 else null
            }
        } catch (_: Exception) {
            null
        } finally {
            extractor.release()
        }
    }

    /** Whether [file] holds a sound the phone reads: an audio track. */
    fun playable(file: File): Boolean {
        val extractor = MediaExtractor()
        return try {
            extractor.setDataSource(file.path)
            (0 until extractor.trackCount).any {
                extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true
            }
        } catch (_: Exception) {
            false
        } finally {
            extractor.release()
        }
    }

    fun dir(context: Context): File = File(context.filesDir, DIR)

    /** The file of the sound [hash], whether it is there or not. */
    fun file(context: Context, hash: String): File = File(dir(context), fileName(hash))

    /**
     * Keeps the planned sounds [planned], deleting every other file in
     * [dir]; the hashes of those not there, for the app to hand over.
     */
    @Synchronized
    fun keep(context: Context, planned: List<String>): List<String> {
        val dir = dir(context)
        val names = dir.list()?.toList() ?: emptyList()
        for (name in stale(names, planned.toSet())) File(dir, name).delete()
        return lacking(dir.list()?.toList() ?: emptyList(), planned)
    }

    /**
     * Keeps [bytes] as the sound [hash] when they are a sound the phone
     * reads; whether it did. Written beside and moved, so an alarm never
     * finds half a file.
     */
    @Synchronized
    fun put(context: Context, hash: String, bytes: ByteArray): Boolean {
        if (!isHash(hash) || bytes.size > MAX_BYTES || sha256(bytes) != hash) return false
        val dir = dir(context).apply { mkdirs() }
        val part = File(dir, "${fileName(hash)}.part")
        part.writeBytes(bytes)
        if (!playable(part)) {
            part.delete()
            return false
        }
        return part.renameTo(File(dir, fileName(hash))).also { if (!it) part.delete() }
    }

    /**
     * The `content://` URI the system UI rings the sound [hash] from,
     * through the app's FileProvider; null while its file is not here.
     */
    fun uri(context: Context, hash: String): String? {
        val file = file(context, hash)
        if (!file.isFile) return null
        return try {
            FileProvider.getUriForFile(context, "${context.packageName}.photos", file).toString()
        } catch (_: IllegalArgumentException) {
            null
        }
    }

    private const val TIMEOUT_US = 10_000L

    /** Tries of [TIMEOUT_US] without output before a codec is given up: 10 seconds. */
    private const val IDLE_TRIES = 1000
    private const val INPUT_BYTES = 16 * 1024
}
