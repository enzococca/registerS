package com.enzo.registers.recording

import android.content.Context
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaCodecList
import android.media.MediaFormat
import android.media.MediaMuxer
import android.media.projection.MediaProjection
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.DisplayMetrics
import android.util.Log
import android.view.Surface
import android.view.WindowManager
import java.io.File
import java.nio.ByteOrder
import java.util.concurrent.atomic.AtomicBoolean

class NoFramesRecordedException : IllegalStateException("Nessun frame registrato")

/**
 * Records the screen delivered by [projection] into [outFile] (a `.tmp` name) as
 * H.264 + AAC MP4. [stop] finalises the file, renames it to `.mp4` and returns it.
 *
 * Threads: a drain thread pulls encoded video from the surface encoder; the audio
 * capture thread feeds and drains the AAC encoder. Both write to the shared muxer
 * under [muxerLock].
 */
class ScreenRecorder(
    private val context: Context,
    private val projection: MediaProjection,
    private val outFile: File,
    private val micEnabled: Boolean,
    private val onProjectionStopped: () -> Unit = {},
) {
    private lateinit var videoEncoder: MediaCodec
    private var audioEncoder: MediaCodec? = null
    private lateinit var inputSurface: Surface
    private var virtualDisplay: VirtualDisplay? = null
    private lateinit var muxer: MediaMuxer
    private var audioCapture: AudioCapture? = null

    private val muxerLock = Any()
    @Volatile private var muxerStarted = false
    @Volatile private var videoTrack = -1
    @Volatile private var audioTrack = -1
    @Volatile private var hasAudio = false
    @Volatile private var audioAbandoned = false
    private var videoTrackAddedAt = 0L

    private var drainThread: Thread? = null
    private val stopRequested = AtomicBoolean(false)
    private val stopped = AtomicBoolean(false)
    private var lastAudioPtsUs = 0L

    var width = 0; private set
    var height = 0; private set

    private val projectionCallback = object : MediaProjection.Callback() {
        override fun onStop() {
            Log.i(TAG, "MediaProjection stopped by the system")
            onProjectionStopped()
        }
    }

    fun start() {
        val (dw, dh, dpi) = displaySize()
        val (encoderName, format) = pickVideoEncoder(dw, dh)
        width = format.getInteger(MediaFormat.KEY_WIDTH)
        height = format.getInteger(MediaFormat.KEY_HEIGHT)
        Log.i(TAG, "Recording ${width}x$height (display ${dw}x$dh) with $encoderName")

        muxer = MediaMuxer(outFile.path, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)

        videoEncoder = MediaCodec.createByCodecName(encoderName)
        videoEncoder.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
        inputSurface = videoEncoder.createInputSurface()
        videoEncoder.start()

        // Must be registered before createVirtualDisplay on API 34+.
        projection.registerCallback(projectionCallback, Handler(Looper.getMainLooper()))
        virtualDisplay = projection.createVirtualDisplay(
            "RegisterS", width, height, dpi,
            DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR,
            inputSurface, null, null,
        )

        startAudio()

        drainThread = Thread({
            try {
                while (!stopRequested.get()) drainVideo(false)
                drainVideo(true)
            } catch (e: Exception) {
                Log.e(TAG, "Video drain failed", e)
            }
        }, "RegisterS-video").apply { start() }
    }

    /** Stops everything and returns the finished `.mp4`. Safe to call more than once. */
    fun stop(): File {
        if (!stopped.compareAndSet(false, true)) return finalFile()
        runCatching { projection.unregisterCallback(projectionCallback) }

        // Audio first: stop capture, then flush the AAC encoder.
        runCatching { audioCapture?.stop() }
        audioCapture = null
        runCatching { audioEncoder?.let { finishAudio(it) } }

        stopRequested.set(true)
        drainThread?.join(5_000)
        drainThread = null

        runCatching { virtualDisplay?.release() }
        virtualDisplay = null
        runCatching { videoEncoder.stop() }
        runCatching { videoEncoder.release() }
        runCatching { inputSurface.release() }
        runCatching { audioEncoder?.stop() }
        runCatching { audioEncoder?.release() }
        audioEncoder = null
        val started = muxerStarted
        synchronized(muxerLock) {
            if (started) runCatching { muxer.stop() }.onFailure { Log.e(TAG, "Muxer stop failed", it) }
            runCatching { muxer.release() }
        }
        runCatching { projection.stop() }

        if (!started) {
            outFile.delete()
            throw NoFramesRecordedException()
        }
        val out = finalFile()
        if (!outFile.renameTo(out)) throw IllegalStateException("Impossibile rinominare ${outFile.name}")
        return out
    }

    private fun finalFile() = File(outFile.parentFile, outFile.name.removeSuffix(".tmp") + ".mp4")

    // ---- video ----

    private fun drainVideo(endOfStream: Boolean) {
        if (endOfStream) runCatching { videoEncoder.signalEndOfInputStream() }
        val info = MediaCodec.BufferInfo()
        val deadline = System.nanoTime() + EOS_DRAIN_TIMEOUT_NS
        while (true) {
            if (endOfStream && System.nanoTime() > deadline) {
                Log.w(TAG, "Video EOS drain timed out")
                return
            }
            val idx = videoEncoder.dequeueOutputBuffer(info, 10_000)
            when {
                idx == MediaCodec.INFO_TRY_AGAIN_LATER -> {
                    checkAudioTimeout()
                    if (!endOfStream) return
                }
                idx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> synchronized(muxerLock) {
                    if (videoTrack < 0) {
                        videoTrack = muxer.addTrack(videoEncoder.outputFormat)
                        videoTrackAddedAt = System.nanoTime()
                        maybeStartMuxer()
                    }
                }
                idx >= 0 -> {
                    val buf = videoEncoder.getOutputBuffer(idx)
                    if (buf != null) {
                        if (info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG != 0) info.size = 0
                        if (info.size > 0 && muxerStarted) {
                            buf.position(info.offset)
                            buf.limit(info.offset + info.size)
                            synchronized(muxerLock) { muxer.writeSampleData(videoTrack, buf, info) }
                        }
                    }
                    videoEncoder.releaseOutputBuffer(idx, false)
                    if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) return
                }
            }
        }
    }

    /** If audio never produces a format, start the muxer with video only (emulators, odd devices). */
    private fun checkAudioTimeout() {
        if (muxerStarted || !hasAudio || audioAbandoned || videoTrack < 0) return
        if (System.nanoTime() - videoTrackAddedAt > AUDIO_TRACK_TIMEOUT_NS) {
            synchronized(muxerLock) {
                if (!muxerStarted && audioTrack < 0) {
                    Log.w(TAG, "Audio track never appeared; recording video only")
                    audioAbandoned = true
                    maybeStartMuxer()
                }
            }
        }
    }

    /** Caller holds [muxerLock]. */
    private fun maybeStartMuxer() {
        if (muxerStarted) return
        if (videoTrack >= 0 && (!hasAudio || audioAbandoned || audioTrack >= 0)) {
            muxer.start()
            muxerStarted = true
            Log.i(TAG, "Muxer started (audio=${audioTrack >= 0})")
        }
    }

    // ---- audio ----

    private fun startAudio() {
        val encoder = try {
            val format = MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_AAC, AudioCapture.SAMPLE_RATE, AudioCapture.CHANNELS).apply {
                setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC)
                setInteger(MediaFormat.KEY_BIT_RATE, AUDIO_BITRATE)
                setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 64 * 1024)
            }
            MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC).apply {
                configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
                start()
            }
        } catch (e: Exception) {
            Log.w(TAG, "AAC encoder unavailable; recording without audio", e)
            null
        } ?: return

        val capture = AudioCapture(projection, micEnabled) { pcm, n -> onPcm(encoder, pcm, n) }
        capture.start()
        if (!capture.isActive) {
            runCatching { encoder.stop() }
            runCatching { encoder.release() }
            return
        }
        audioEncoder = encoder
        audioCapture = capture
        hasAudio = true
    }

    private fun onPcm(encoder: MediaCodec, pcm: ShortArray, n: Int) {
        if (stopRequested.get()) return
        try {
            val idx = encoder.dequeueInputBuffer(10_000)
            if (idx >= 0) {
                val inBuf = encoder.getInputBuffer(idx)!!
                inBuf.clear()
                inBuf.order(ByteOrder.nativeOrder())
                inBuf.asShortBuffer().put(pcm, 0, n)
                // Samples were captured over the last chunk; stamp them at capture start.
                var pts = System.nanoTime() / 1000 - n / AudioCapture.CHANNELS * 1_000_000L / AudioCapture.SAMPLE_RATE
                if (pts <= lastAudioPtsUs) pts = lastAudioPtsUs + 1
                lastAudioPtsUs = pts
                encoder.queueInputBuffer(idx, 0, n * 2, pts, 0)
            }
            drainAudio(encoder, false)
        } catch (e: Exception) {
            Log.e(TAG, "Audio encode failed", e)
        }
    }

    private fun finishAudio(encoder: MediaCodec) {
        val idx = encoder.dequeueInputBuffer(100_000)
        if (idx >= 0) {
            encoder.queueInputBuffer(idx, 0, 0, lastAudioPtsUs + 1, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
            drainAudio(encoder, true)
        }
    }

    private fun drainAudio(encoder: MediaCodec, endOfStream: Boolean) {
        val info = MediaCodec.BufferInfo()
        val deadline = System.nanoTime() + EOS_DRAIN_TIMEOUT_NS
        while (true) {
            if (endOfStream && System.nanoTime() > deadline) return
            val idx = encoder.dequeueOutputBuffer(info, if (endOfStream) 10_000 else 0)
            when {
                idx == MediaCodec.INFO_TRY_AGAIN_LATER -> if (!endOfStream) return
                idx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> synchronized(muxerLock) {
                    if (audioTrack < 0 && !muxerStarted && !audioAbandoned) {
                        audioTrack = muxer.addTrack(encoder.outputFormat)
                        maybeStartMuxer()
                    }
                }
                idx >= 0 -> {
                    val buf = encoder.getOutputBuffer(idx)
                    if (buf != null) {
                        if (info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG != 0) info.size = 0
                        if (info.size > 0 && muxerStarted && audioTrack >= 0) {
                            buf.position(info.offset)
                            buf.limit(info.offset + info.size)
                            synchronized(muxerLock) { muxer.writeSampleData(audioTrack, buf, info) }
                        }
                    }
                    encoder.releaseOutputBuffer(idx, false)
                    if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) return
                }
            }
        }
    }

    // ---- sizing ----

    private data class DisplaySize(val w: Int, val h: Int, val dpi: Int)

    private fun displaySize(): DisplaySize {
        val wm = context.getSystemService(Context.WINDOW_SERVICE) as WindowManager
        val dpi = context.resources.displayMetrics.densityDpi
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val b = wm.maximumWindowMetrics.bounds
            DisplaySize(b.width(), b.height(), dpi)
        } else {
            val dm = DisplayMetrics()
            @Suppress("DEPRECATION")
            wm.defaultDisplay.getRealMetrics(dm)
            DisplaySize(dm.widthPixels, dm.heightPixels, dm.densityDpi)
        }
    }

    /** Try 1920 long edge first, then smaller caps until an H.264 encoder accepts the size. */
    private fun pickVideoEncoder(dw: Int, dh: Int): Pair<String, MediaFormat> {
        val list = MediaCodecList(MediaCodecList.REGULAR_CODECS)
        for (cap in LONG_EDGE_CAPS) {
            val (w, h) = capSize(dw, dh, cap)
            val probe = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, w, h)
            val name = list.findEncoderForFormat(probe) ?: continue
            val format = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, w, h).apply {
                setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface)
                setInteger(MediaFormat.KEY_BIT_RATE, VIDEO_BITRATE)
                setInteger(MediaFormat.KEY_FRAME_RATE, FRAME_RATE)
                setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, IFRAME_INTERVAL_S)
                setLong(MediaFormat.KEY_REPEAT_PREVIOUS_FRAME_AFTER, REPEAT_FRAME_AFTER_US)
            }
            return name to format
        }
        throw IllegalStateException("Nessun encoder H.264 disponibile")
    }

    companion object {
        private const val TAG = "ScreenRecorder"
        private const val VIDEO_BITRATE = 8_000_000
        private const val AUDIO_BITRATE = 128_000
        private const val FRAME_RATE = 30
        private const val IFRAME_INTERVAL_S = 2
        private const val REPEAT_FRAME_AFTER_US = 250_000L
        private const val EOS_DRAIN_TIMEOUT_NS = 3_000_000_000L
        private const val AUDIO_TRACK_TIMEOUT_NS = 3_000_000_000L
        private val LONG_EDGE_CAPS = intArrayOf(1920, 1280, 854, 640)

        /** Scale so the long edge is at most [maxLongEdge], keep aspect, force even dimensions. */
        fun capSize(w: Int, h: Int, maxLongEdge: Int): Pair<Int, Int> {
            val long = maxOf(w, h).toDouble()
            val k = if (long > maxLongEdge) maxLongEdge / long else 1.0
            fun even(v: Double): Int { val i = Math.round(v).toInt(); return maxOf(2, i - (i % 2)) }
            return even(w * k) to even(h * k)
        }
    }
}
