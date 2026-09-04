package com.enzo.registers.library

import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** Pure naming helpers shared by the recorder, the exporter and the store. */
object RecordingNames {
    private const val BASE_PATTERN = "yyyyMMdd-HHmmss"
    private const val EXPORT_MARK = "-export-"

    /** `yyyyMMdd-HHmmss` in local time, e.g. `20260904-073012`. */
    fun newBase(time: Long = System.currentTimeMillis()): String =
        SimpleDateFormat(BASE_PATTERN, Locale.US).format(Date(time))

    fun isExport(name: String): Boolean = name.contains(EXPORT_MARK)

    /** `base-export-HHmmss.mp4`. */
    fun exportName(base: String, time: Long): String =
        base + EXPORT_MARK + SimpleDateFormat("HHmmss", Locale.US).format(Date(time)) + ".mp4"

    /** The recording base of any name (an export keeps the base of its source). */
    fun baseOf(name: String): String = name.removeSuffix(".mp4").removeSuffix(".tmp").substringBefore(EXPORT_MARK)
}

data class RecordingFile(val file: File) {
    val name: String get() = file.name
    val base: String get() = RecordingNames.baseOf(file.name)
    val isExport: Boolean get() = RecordingNames.isExport(file.name)
    val createdAt: Long = file.lastModified()
}
