package com.enzo.registers.library

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Calendar

class RecordingFileTest {

    @Test
    fun baseNameFormat() {
        val c = Calendar.getInstance().apply { set(2026, 8, 4, 7, 30, 12) }
        assertEquals("20260904-073012", RecordingNames.newBase(c.timeInMillis))
    }

    @Test
    fun exportDetection() {
        assertTrue(RecordingNames.isExport("20260904-073012-export-081500.mp4"))
        assertFalse(RecordingNames.isExport("20260904-073012.mp4"))
    }

    @Test
    fun exportName() {
        val c = Calendar.getInstance().apply { set(2026, 8, 4, 8, 15, 0) }
        assertEquals("20260904-073012-export-081500.mp4", RecordingNames.exportName("20260904-073012", c.timeInMillis))
    }
}
