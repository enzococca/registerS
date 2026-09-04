package com.enzo.registers.export

import org.junit.Assert.assertEquals
import org.junit.Test

class ExportPresetTest {

    @Test
    fun originalKeepsSizeEven() {
        assertEquals(1178 to 2556, ExportPreset.ORIGINAL.outputSize(1179, 2556))
    }

    @Test
    fun mediumPortrait() {
        assertEquals(590 to 1280, ExportPreset.MEDIUM.outputSize(1179, 2556))
    }

    @Test
    fun smallLandscape() {
        assertEquals(854 to 394, ExportPreset.SMALL.outputSize(2556, 1179))
    }

    @Test
    fun neverUpscales() {
        assertEquals(640 to 480, ExportPreset.MEDIUM.outputSize(640, 480))
    }

    @Test
    fun bitrates() {
        assertEquals(4_000_000, ExportPreset.MEDIUM.bitrate(null))
        assertEquals(1_500_000, ExportPreset.SMALL.bitrate(null))
        assertEquals(12_000_000, ExportPreset.ORIGINAL.bitrate(12_000_000))
        assertEquals(8_000_000, ExportPreset.ORIGINAL.bitrate(2_000_000))
    }
}
