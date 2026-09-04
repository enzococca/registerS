package com.enzo.registers.export

import kotlin.math.roundToInt

/**
 * Export quality presets. Rules match the iOS implementation: never upscale,
 * keep the aspect ratio (rounded), force even dimensions for H.264.
 */
enum class ExportPreset(val maxLongEdge: Int?, val videoBitrate: Int?) {
    ORIGINAL(null, null),
    MEDIUM(1280, 4_000_000),
    SMALL(854, 1_500_000);

    fun outputSize(w: Int, h: Int): Pair<Int, Int> {
        var ow = w.toDouble()
        var oh = h.toDouble()
        val long = maxOf(ow, oh)
        if (maxLongEdge != null && long > maxLongEdge) {
            val k = maxLongEdge / long
            ow = (ow * k).roundToInt().toDouble()
            oh = (oh * k).roundToInt().toDouble()
        }
        fun even(v: Double): Int {
            val i = v.roundToInt()
            return i - (i % 2)
        }
        return even(ow) to even(oh)
    }

    /** ORIGINAL re-encodes at max(source, 8 Mbps); the others use their fixed bitrate. */
    fun bitrate(sourceBitrate: Int?): Int = videoBitrate ?: maxOf(sourceBitrate ?: 0, 8_000_000)
}
