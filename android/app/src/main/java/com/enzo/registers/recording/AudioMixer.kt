package com.enzo.registers.recording

/** Pure 16-bit PCM mixer: out[i] = clamp(a[i] + b[i]); samples past an input's end count as 0. */
object AudioMixer {
    fun mix(a: ShortArray, b: ShortArray, out: ShortArray, n: Int) {
        for (i in 0 until n) {
            val s = (if (i < a.size) a[i].toInt() else 0) + (if (i < b.size) b[i].toInt() else 0)
            out[i] = s.coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt()).toShort()
        }
    }
}
