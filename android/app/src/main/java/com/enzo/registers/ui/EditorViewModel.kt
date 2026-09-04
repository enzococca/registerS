package com.enzo.registers.ui

import android.app.Application
import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import androidx.core.net.toUri
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import com.enzo.registers.edit.EditModel
import com.enzo.registers.edit.TimeRange
import com.enzo.registers.library.RecordingFile
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class EditorViewModel(app: Application, val file: RecordingFile) : AndroidViewModel(app) {

    val player: ExoPlayer = ExoPlayer.Builder(app).build()

    private val _model = MutableStateFlow(EditModel(0.0))
    val model: StateFlow<EditModel> = _model.asStateFlow()

    private val _selection = MutableStateFlow(TimeRange(0.0, 0.0))
    val selection: StateFlow<TimeRange> = _selection.asStateFlow()

    private val _positionSec = MutableStateFlow(0.0)
    val positionSec: StateFlow<Double> = _positionSec.asStateFlow()

    private val _isPlaying = MutableStateFlow(false)
    val isPlaying: StateFlow<Boolean> = _isPlaying.asStateFlow()

    private val _thumbnails = MutableStateFlow<List<Bitmap>>(emptyList())
    val thumbnails: StateFlow<List<Bitmap>> = _thumbnails.asStateFlow()

    /** Source width/height (rotation applied) and bitrate, for export. */
    data class SourceInfo(val width: Int, val height: Int, val bitrate: Int?)
    private val _source = MutableStateFlow(SourceInfo(9, 16, null))
    val source: StateFlow<SourceInfo> = _source.asStateFlow()

    val canUndo: Boolean get() = _model.value.canUndo
    val duration: Double get() = _model.value.duration

    private var loaded = false

    fun load() {
        if (loaded) return
        loaded = true
        player.addListener(object : Player.Listener {
            override fun onIsPlayingChanged(isPlaying: Boolean) { _isPlaying.value = isPlaying }
        })
        player.setMediaItem(MediaItem.fromUri(file.file.toUri()))
        player.prepare()

        viewModelScope.launch {
            val meta = withContext(Dispatchers.IO) { readMetadata() }
            _source.value = SourceInfo(meta.width, meta.height, meta.bitrate)
            _model.value = EditModel(meta.durationSec)
            val d = meta.durationSec
            _selection.value = TimeRange(0.0, minOf(d, maxOf(MIN_SELECTION, d * 0.2)))
            _thumbnails.value = withContext(Dispatchers.IO) { extractThumbnails(meta.durationSec) }
        }
        viewModelScope.launch {
            while (isActive) {
                tick()
                delay(50)
            }
        }
    }

    private class Meta(val durationSec: Double, val width: Int, val height: Int, val bitrate: Int?)

    private fun readMetadata(): Meta {
        val r = MediaMetadataRetriever()
        return try {
            r.setDataSource(file.file.path)
            val dur = (r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0L) / 1000.0
            var w = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)?.toIntOrNull() ?: 9
            var h = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)?.toIntOrNull() ?: 16
            val rot = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)?.toIntOrNull() ?: 0
            if (rot == 90 || rot == 270) { val t = w; w = h; h = t }
            val br = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_BITRATE)?.toIntOrNull()
            Meta(dur, w, h, br)
        } catch (e: Exception) {
            Meta(0.0, 9, 16, null)
        } finally {
            runCatching { r.release() }
        }
    }

    private fun extractThumbnails(durationSec: Double): List<Bitmap> {
        if (durationSec <= 0) return emptyList()
        val r = MediaMetadataRetriever()
        return try {
            r.setDataSource(file.file.path)
            (0 until THUMB_COUNT).mapNotNull { i ->
                val us = ((i + 0.5) / THUMB_COUNT * durationSec * 1_000_000).toLong()
                r.getScaledFrameAtTime(us, MediaMetadataRetriever.OPTION_CLOSEST_SYNC, THUMB_PX, THUMB_PX)
            }
        } catch (e: Exception) {
            emptyList()
        } finally {
            runCatching { r.release() }
        }
    }

    /** Skip rule: while playing, jump over removed ranges; stop at the end when nothing kept remains. */
    private fun tick() {
        val t = player.currentPosition / 1000.0
        _positionSec.value = t
        val m = _model.value
        if (m.duration <= 0 || !player.isPlaying) return
        if (m.isRemoved(t)) {
            val next = m.nextKeptStart(t)
            if (next == null) {
                player.pause()
                player.seekTo((m.duration * 1000).toLong())
            } else {
                player.seekTo((next * 1000).toLong())
            }
        }
    }

    fun togglePlay() {
        if (player.isPlaying) {
            player.pause()
        } else {
            if (player.playbackState == Player.STATE_ENDED || _model.value.isRemoved(player.currentPosition / 1000.0)) {
                val start = _model.value.nextKeptStart(player.currentPosition / 1000.0) ?: _model.value.kept.firstOrNull()?.start ?: 0.0
                player.seekTo((start * 1000).toLong())
            }
            player.play()
        }
    }

    fun seek(t: Double) {
        val clamped = t.coerceIn(0.0, duration)
        player.seekTo((clamped * 1000).toLong())
        _positionSec.value = clamped
    }

    fun setSelection(r: TimeRange) {
        val d = duration
        val start = r.start.coerceIn(0.0, maxOf(0.0, d - MIN_SELECTION))
        val end = r.end.coerceIn(minOf(d, start + MIN_SELECTION), d)
        _selection.value = TimeRange(start, end)
    }

    fun removeSelection() {
        _model.value = _model.value.remove(_selection.value)
    }

    fun undo() {
        _model.value = _model.value.undo()
    }

    override fun onCleared() {
        player.release()
        super.onCleared()
    }

    companion object {
        const val MIN_SELECTION = 0.2
        private const val THUMB_COUNT = 16
        private const val THUMB_PX = 160
    }
}
