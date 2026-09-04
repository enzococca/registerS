package com.enzo.registers.recording

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioPlaybackCaptureConfiguration
import android.media.AudioRecord
import android.media.MediaRecorder
import android.media.projection.MediaProjection
import android.util.Log
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Captures internal (playback) audio through the MediaProjection and, when [micEnabled],
 * the microphone; the two are summed with [AudioMixer] and delivered as 16-bit stereo PCM
 * chunks of [FRAMES_PER_CHUNK] frames to [onPcm] on a dedicated thread.
 *
 * Any source that fails to initialise is simply treated as silence, so the recording always
 * proceeds (some devices/emulators do not support playback capture, and the permission may
 * be missing).
 */
class AudioCapture(
    private val projection: MediaProjection,
    private val micEnabled: Boolean,
    private val onPcm: (ShortArray, Int) -> Unit,
) {
    private var playback: AudioRecord? = null
    private var mic: AudioRecord? = null
    private var thread: Thread? = null
    private val running = AtomicBoolean(false)

    /** True after [start] when at least one source is delivering samples. */
    val isActive: Boolean get() = playback != null || mic != null

    fun start() {
        playback = createPlaybackCapture()
        mic = if (micEnabled) createMic() else null
        if (!isActive) {
            Log.w(TAG, "No audio source available; recording without audio")
            return
        }
        playback?.startRecording()
        mic?.startRecording()
        running.set(true)
        thread = Thread(::loop, "RegisterS-audio").apply { start() }
    }

    fun stop() {
        running.set(false)
        thread?.join(2_000)
        thread = null
        listOf(playback, mic).forEach { r ->
            runCatching { if (r?.recordingState == AudioRecord.RECORDSTATE_RECORDING) r.stop() }
            runCatching { r?.release() }
        }
        playback = null
        mic = null
    }

    private fun loop() {
        val n = FRAMES_PER_CHUNK * CHANNELS
        val playBuf = ShortArray(n)
        val micBuf = ShortArray(n)
        val out = ShortArray(n)
        var playbackDead = playback == null
        var micDead = mic == null
        while (running.get()) {
            var paced = false
            if (!playbackDead) {
                val read = playback!!.read(playBuf, 0, n, AudioRecord.READ_BLOCKING)
                if (read < 0) {
                    Log.w(TAG, "Playback capture read failed ($read); continuing without it")
                    playbackDead = true
                    playBuf.fill(0)
                } else {
                    if (read < n) playBuf.fill(0, read, n)
                    paced = true
                }
            } else {
                playBuf.fill(0)
            }
            if (!micDead) {
                val mode = if (paced) AudioRecord.READ_NON_BLOCKING else AudioRecord.READ_BLOCKING
                val read = mic!!.read(micBuf, 0, n, mode)
                if (read < 0) {
                    Log.w(TAG, "Mic read failed ($read); continuing without it")
                    micDead = true
                    micBuf.fill(0)
                } else {
                    if (read < n) micBuf.fill(0, read, n)
                    if (!paced) paced = true
                }
            } else {
                micBuf.fill(0)
            }
            if (playbackDead && micDead) return
            if (!paced) {
                // Neither source blocked: pace on the wall clock so PTS keep advancing.
                try { Thread.sleep(CHUNK_MS) } catch (_: InterruptedException) { return }
            }
            AudioMixer.mix(playBuf, micBuf, out, n)
            onPcm(out, n)
        }
    }

    private fun createPlaybackCapture(): AudioRecord? = try {
        val config = AudioPlaybackCaptureConfiguration.Builder(projection)
            .addMatchingUsage(AudioAttributes.USAGE_MEDIA)
            .addMatchingUsage(AudioAttributes.USAGE_GAME)
            .addMatchingUsage(AudioAttributes.USAGE_UNKNOWN)
            .build()
        val r = AudioRecord.Builder()
            .setAudioFormat(format())
            .setAudioPlaybackCaptureConfig(config)
            .setBufferSizeInBytes(bufferBytes())
            .build()
        if (r.state == AudioRecord.STATE_INITIALIZED) r else { r.release(); null }
    } catch (e: Exception) {
        Log.w(TAG, "Playback capture unavailable: $e")
        null
    }

    private fun createMic(): AudioRecord? = try {
        val r = AudioRecord.Builder()
            .setAudioSource(MediaRecorder.AudioSource.MIC)
            .setAudioFormat(format())
            .setBufferSizeInBytes(bufferBytes())
            .build()
        if (r.state == AudioRecord.STATE_INITIALIZED) r else { r.release(); null }
    } catch (e: Exception) {
        Log.w(TAG, "Microphone unavailable: $e")
        null
    }

    private fun format() = AudioFormat.Builder()
        .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
        .setSampleRate(SAMPLE_RATE)
        .setChannelMask(AudioFormat.CHANNEL_IN_STEREO)
        .build()

    private fun bufferBytes(): Int {
        val min = AudioRecord.getMinBufferSize(SAMPLE_RATE, AudioFormat.CHANNEL_IN_STEREO, AudioFormat.ENCODING_PCM_16BIT)
        return maxOf(min, FRAMES_PER_CHUNK * CHANNELS * 2 * 8)
    }

    companion object {
        private const val TAG = "AudioCapture"
        const val SAMPLE_RATE = 44_100
        const val CHANNELS = 2
        const val FRAMES_PER_CHUNK = 1024
        private const val CHUNK_MS = FRAMES_PER_CHUNK * 1000L / SAMPLE_RATE
    }
}
