package com.enzo.registers.recording

import org.junit.Assert.assertArrayEquals
import org.junit.Test

class AudioMixerTest {

    @Test
    fun sumsAndClips() {
        val a = shortArrayOf(1000, 30000, -30000, 5)
        val b = shortArrayOf(2000, 10000, -10000)
        val out = ShortArray(4)
        AudioMixer.mix(a, b, out, 4)
        assertArrayEquals(shortArrayOf(3000, Short.MAX_VALUE, Short.MIN_VALUE, 5), out)
    }
}
