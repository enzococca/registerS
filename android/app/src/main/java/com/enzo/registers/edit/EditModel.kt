package com.enzo.registers.edit

/** A closed-open time interval in seconds. */
data class TimeRange(val start: Double, val end: Double) {
    val duration: Double get() = end - start
}

/**
 * Immutable edit state: a recording of [duration] seconds plus the ordered list of
 * ranges the user removed. [remove] and [undo] return a new instance so Compose
 * state can observe changes. The semantics are shared with the iOS EditModel:
 *  1. clamp to [0, duration], drop empty/inverted ranges, sort, merge overlapping/adjacent;
 *  2. kept = complement of the merged removals, dropping segments shorter than [MIN_SEGMENT].
 */
class EditModel(duration: Double, val removed: List<TimeRange> = emptyList()) {

    val duration: Double = maxOf(0.0, duration)

    companion object {
        const val MIN_SEGMENT = 0.1
    }

    fun remove(r: TimeRange): EditModel {
        val s = r.start.coerceIn(0.0, duration)
        val e = r.end.coerceIn(0.0, duration)
        return if (e > s) EditModel(duration, removed + TimeRange(s, e)) else this
    }

    fun undo(): EditModel = if (removed.isEmpty()) this else EditModel(duration, removed.dropLast(1))

    val canUndo: Boolean get() = removed.isNotEmpty()

    val mergedRemoved: List<TimeRange>
        get() {
            val out = mutableListOf<TimeRange>()
            for (r in removed.sortedBy { it.start }) {
                val last = out.lastOrNull()
                if (last != null && r.start <= last.end) {
                    out[out.size - 1] = TimeRange(last.start, maxOf(last.end, r.end))
                } else {
                    out += r
                }
            }
            return out
        }

    val kept: List<TimeRange>
        get() {
            val out = mutableListOf<TimeRange>()
            var cursor = 0.0
            for (r in mergedRemoved) {
                if (r.start - cursor >= MIN_SEGMENT) out += TimeRange(cursor, r.start)
                cursor = r.end
            }
            if (duration - cursor >= MIN_SEGMENT) out += TimeRange(cursor, duration)
            return out
        }

    val keptDuration: Double get() = kept.sumOf { it.duration }

    fun isRemoved(t: Double): Boolean = mergedRemoved.any { t >= it.start && t < it.end }

    /** The time playback should continue from when at [after]; null when nothing kept remains. */
    fun nextKeptStart(after: Double): Double? =
        if (!isRemoved(after)) after else kept.firstOrNull { it.start > after }?.start
}
