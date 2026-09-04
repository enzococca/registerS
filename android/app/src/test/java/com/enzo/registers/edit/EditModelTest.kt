package com.enzo.registers.edit

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class EditModelTest {

    @Test
    fun noRemovalsKeepsWhole() {
        val m = EditModel(10.0)
        assertEquals(listOf(TimeRange(0.0, 10.0)), m.kept)
        assertEquals(10.0, m.keptDuration, 1e-9)
    }

    @Test
    fun singleRemovalSplits() {
        val m = EditModel(10.0).remove(TimeRange(2.0, 4.0))
        assertEquals(listOf(TimeRange(0.0, 2.0), TimeRange(4.0, 10.0)), m.kept)
    }

    @Test
    fun overlappingAndAdjacentMerge() {
        val m = EditModel(10.0)
            .remove(TimeRange(5.0, 7.0))
            .remove(TimeRange(1.0, 3.0))
            .remove(TimeRange(2.0, 5.0))
        assertEquals(listOf(TimeRange(1.0, 7.0)), m.mergedRemoved)
        assertEquals(listOf(TimeRange(0.0, 1.0), TimeRange(7.0, 10.0)), m.kept)
    }

    @Test
    fun clampAndIgnoreEmptyOrInverted() {
        val m = EditModel(10.0)
            .remove(TimeRange(-5.0, 1.0))
            .remove(TimeRange(9.0, 20.0))
            .remove(TimeRange(5.0, 5.0))
            .remove(TimeRange(6.0, 4.0))
        assertEquals(listOf(TimeRange(0.0, 1.0), TimeRange(9.0, 10.0)), m.mergedRemoved)
    }

    @Test
    fun tinySegmentsDropped() {
        val m = EditModel(10.0).remove(TimeRange(0.0, 4.0)).remove(TimeRange(4.05, 10.0))
        assertTrue(m.kept.isEmpty())
        assertEquals(0.0, m.keptDuration, 1e-9)
    }

    @Test
    fun undoRemovesLast() {
        var m = EditModel(10.0).remove(TimeRange(1.0, 2.0)).remove(TimeRange(5.0, 6.0)).undo()
        assertEquals(listOf(TimeRange(1.0, 2.0)), m.mergedRemoved)
        m = m.undo().undo()
        assertTrue(m.mergedRemoved.isEmpty())
    }

    @Test
    fun isRemovedAndNextKeptStart() {
        var m = EditModel(10.0).remove(TimeRange(2.0, 4.0))
        assertTrue(m.isRemoved(3.0))
        assertFalse(m.isRemoved(1.0))
        assertEquals(4.0, m.nextKeptStart(3.0)!!, 1e-9)
        m = m.remove(TimeRange(8.0, 10.0))
        assertNull(m.nextKeptStart(9.0))
    }
}
