package com.enzo.registers.library

import android.content.Context
import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import android.os.Environment
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File
import java.util.concurrent.ConcurrentHashMap

/** App-private Movies directory: listing, deletion and cached metadata/thumbnails. */
class RecordingStore(private val context: Context) {

    data class RecordingInfo(val durationMs: Long, val sizeBytes: Long, val thumbnail: Bitmap?)

    private val cache = ConcurrentHashMap<String, RecordingInfo>()

    fun dir(): File {
        val d = context.getExternalFilesDir(Environment.DIRECTORY_MOVIES) ?: File(context.filesDir, "Movies")
        d.mkdirs()
        return d
    }

    /** All finished recordings (`.mp4`), newest first. Stray `.tmp` files older than one hour are removed. */
    fun list(): List<RecordingFile> {
        val files = dir().listFiles() ?: return emptyList()
        val now = System.currentTimeMillis()
        files.filter { it.name.endsWith(".tmp") && now - it.lastModified() > STALE_TMP_MS }.forEach { it.delete() }
        return files
            .filter { it.isFile && it.name.endsWith(".mp4") }
            .sortedByDescending { it.lastModified() }
            .map { RecordingFile(it) }
    }

    fun delete(f: RecordingFile) {
        cache.remove(keyOf(f))
        f.file.delete()
    }

    fun newTempFile(): File = File(dir(), RecordingNames.newBase() + ".tmp")

    suspend fun info(f: RecordingFile): RecordingInfo = withContext(Dispatchers.IO) {
        val key = keyOf(f)
        cache[key]?.let { return@withContext it }
        val retriever = MediaMetadataRetriever()
        val info = try {
            retriever.setDataSource(f.file.path)
            val durationMs = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0L
            val frame = retriever.getFrameAtTime(500_000, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                ?: retriever.getFrameAtTime(0, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
            RecordingInfo(durationMs, f.file.length(), frame?.let { scaleTo(it, THUMB_PX) })
        } catch (e: Exception) {
            RecordingInfo(0L, f.file.length(), null)
        } finally {
            runCatching { retriever.release() }
        }
        cache[key] = info
        info
    }

    private fun keyOf(f: RecordingFile) = "${f.file.path}:${f.file.lastModified()}:${f.file.length()}"

    private fun scaleTo(src: Bitmap, maxEdge: Int): Bitmap {
        val long = maxOf(src.width, src.height)
        if (long <= maxEdge) return src
        val k = maxEdge.toFloat() / long
        val out = Bitmap.createScaledBitmap(src, maxOf(1, (src.width * k).toInt()), maxOf(1, (src.height * k).toInt()), true)
        if (out !== src) src.recycle()
        return out
    }

    companion object {
        private const val STALE_TMP_MS = 60L * 60L * 1000L
        private const val THUMB_PX = 256
    }
}
