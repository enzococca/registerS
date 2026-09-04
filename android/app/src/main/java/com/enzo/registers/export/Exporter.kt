package com.enzo.registers.export

import android.content.Context
import android.media.MediaMetadataRetriever
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.core.net.toUri
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.effect.Presentation
import androidx.media3.transformer.Composition
import androidx.media3.transformer.DefaultEncoderFactory
import androidx.media3.transformer.EditedMediaItem
import androidx.media3.transformer.EditedMediaItemSequence
import androidx.media3.transformer.Effects
import androidx.media3.transformer.ExportException
import androidx.media3.transformer.ExportResult
import androidx.media3.transformer.ProgressHolder
import androidx.media3.transformer.Transformer
import androidx.media3.transformer.VideoEncoderSettings
import com.enzo.registers.edit.TimeRange
import com.enzo.registers.library.RecordingFile
import com.enzo.registers.library.RecordingNames
import com.enzo.registers.library.RecordingStore
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.channels.awaitClose
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.callbackFlow
import kotlinx.coroutines.flow.flowOn
import java.io.File

sealed interface ExportState {
    data class Progress(val fraction: Float) : ExportState
    data class Done(val file: File) : ExportState
    data class Failed(val error: Throwable) : ExportState
}

/** Source video facts needed to size and estimate an export. */
data class SourceInfo(val width: Int, val height: Int, val bitrate: Int?, val durationSec: Double) {
    companion object {
        fun read(file: File): SourceInfo {
            val r = MediaMetadataRetriever()
            return try {
                r.setDataSource(file.path)
                var w = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)?.toIntOrNull() ?: 0
                var h = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)?.toIntOrNull() ?: 0
                val rot = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)?.toIntOrNull() ?: 0
                if (rot == 90 || rot == 270) { val t = w; w = h; h = t }
                val br = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_BITRATE)?.toIntOrNull()
                val dur = (r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0L) / 1000.0
                SourceInfo(w, h, br, dur)
            } catch (e: Exception) {
                SourceInfo(0, 0, null, 0.0)
            } finally {
                runCatching { r.release() }
            }
        }
    }
}

/** Exports the kept segments of a recording with Media3 Transformer (H.264 + AAC MP4). */
class Exporter(private val context: Context) {

    /** Rough output size in bytes for the UI. */
    fun estimateBytes(source: SourceInfo, kept: List<TimeRange>, preset: ExportPreset): Long {
        val dur = kept.sumOf { it.duration }
        val video = preset.bitrate(source.bitrate).toLong() * dur / 8
        val audio = AUDIO_BITRATE.toLong() * dur / 8
        return (video + audio).toLong()
    }

    fun export(file: RecordingFile, kept: List<TimeRange>, preset: ExportPreset): Flow<ExportState> = callbackFlow {
        val source = SourceInfo.read(file.file)
        val outFile = File(RecordingStore(context).dir(), RecordingNames.exportName(file.base, System.currentTimeMillis()))
        val segments = kept.filter { it.duration > 0.05 }.ifEmpty { listOf(TimeRange(0.0, source.durationSec)) }

        val (ow, oh) = preset.outputSize(source.width, source.height)
        val needsScale = source.width > 0 && source.height > 0 && (ow != source.width || oh != source.height)
        val effects = if (needsScale) {
            Effects(emptyList(), listOf(Presentation.createForWidthAndHeight(ow, oh, Presentation.LAYOUT_SCALE_TO_FIT)))
        } else {
            Effects.EMPTY
        }
        val items = segments.map { seg ->
            val mediaItem = MediaItem.Builder()
                .setUri(file.file.toUri())
                .setClippingConfiguration(
                    MediaItem.ClippingConfiguration.Builder()
                        .setStartPositionMs((seg.start * 1000).toLong())
                        .setEndPositionMs((seg.end * 1000).toLong())
                        .build(),
                )
                .build()
            EditedMediaItem.Builder(mediaItem).setEffects(effects).build()
        }
        val sequence = EditedMediaItemSequence.Builder().apply { items.forEach { addItem(it) } }.build()
        val composition = Composition.Builder(sequence).build()

        val encoderFactory = DefaultEncoderFactory.Builder(context)
            .setRequestedVideoEncoderSettings(
                VideoEncoderSettings.Builder().setBitrate(preset.bitrate(source.bitrate)).build(),
            )
            .build()

        var finished = false
        val transformer = Transformer.Builder(context)
            .setVideoMimeType(MimeTypes.VIDEO_H264)
            .setAudioMimeType(MimeTypes.AUDIO_AAC)
            .setEncoderFactory(encoderFactory)
            .addListener(object : Transformer.Listener {
                override fun onCompleted(composition: Composition, exportResult: ExportResult) {
                    finished = true
                    Log.i(TAG, "Export done: ${outFile.name} ${outFile.length()} bytes, ${exportResult.width}x${exportResult.height}")
                    trySend(ExportState.Done(outFile))
                    close()
                }

                override fun onError(composition: Composition, exportResult: ExportResult, exportException: ExportException) {
                    finished = true
                    Log.e(TAG, "Export failed", exportException)
                    outFile.delete()
                    trySend(ExportState.Failed(exportException))
                    close()
                }
            })
            .build()

        Log.i(TAG, "Export ${file.name} -> ${outFile.name}: ${segments.size} segment(s), ${ow}x$oh @ ${preset.bitrate(source.bitrate)} bps")
        trySend(ExportState.Progress(0f))
        transformer.start(composition, outFile.path)

        val handler = Handler(Looper.getMainLooper())
        val holder = ProgressHolder()
        val poll = object : Runnable {
            override fun run() {
                if (finished) return
                if (transformer.getProgress(holder) == Transformer.PROGRESS_STATE_AVAILABLE) {
                    trySend(ExportState.Progress(holder.progress / 100f))
                }
                handler.postDelayed(this, 200)
            }
        }
        handler.post(poll)

        awaitClose {
            handler.removeCallbacks(poll)
            if (!finished) {
                runCatching { transformer.cancel() }
                outFile.delete()
            }
        }
    }.flowOn(Dispatchers.Main)

    companion object {
        private const val TAG = "Exporter"
        const val AUDIO_BITRATE = 128_000
    }
}
