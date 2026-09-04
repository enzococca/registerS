package com.enzo.registers.ui

import android.graphics.Bitmap
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.awaitTouchSlopOrCancellation
import androidx.compose.foundation.gestures.drag
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.systemGestureExclusion
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import com.enzo.registers.edit.EditModel
import com.enzo.registers.edit.TimeRange
import com.enzo.registers.ui.theme.RecordRed
import kotlin.math.abs

private enum class DragMode { START, END, SCRUB }

/**
 * Filmstrip with removed ranges (hatched), the current selection (red, two handles)
 * and the playhead. Dragging near a handle moves it; dragging elsewhere scrubs.
 */
@Composable
fun Timeline(
    model: EditModel,
    selection: TimeRange,
    position: Double,
    thumbnails: List<Bitmap>,
    onSeek: (Double) -> Unit,
    onSelectionChange: (TimeRange) -> Unit,
    modifier: Modifier = Modifier,
) {
    val density = LocalDensity.current
    val handleW = with(density) { 14.dp.toPx() }
    val grabRadius = with(density) { 24.dp.toPx() }
    val hatchStep = with(density) { 8.dp.toPx() }
    val stroke2 = with(density) { 2.dp.toPx() }

    val currentModel = rememberUpdatedState(model)
    val currentSelection = rememberUpdatedState(selection)
    val currentOnSeek = rememberUpdatedState(onSeek)
    val currentOnSelection = rememberUpdatedState(onSelectionChange)
    val images = remember(thumbnails) { thumbnails.map { it.asImageBitmap() } }

    Canvas(
        modifier
            .fillMaxWidth()
            .height(72.dp)
            .systemGestureExclusion()
            .pointerInput(Unit) {
                awaitEachGesture {
                    val down = awaitFirstDown()
                    val d = currentModel.value.duration
                    if (d <= 0) return@awaitEachGesture
                    val w = size.width.toFloat()
                    fun timeAt(x: Float) = (x / w * d).coerceIn(0.0, d)
                    // Decide from the press position (before touch slop) which handle, if any, is grabbed.
                    val sel = currentSelection.value
                    val sx = (sel.start / d * w).toFloat()
                    val ex = (sel.end / d * w).toFloat()
                    val ds = abs(down.position.x - sx)
                    val de = abs(down.position.x - ex)
                    val mode = when {
                        ds <= grabRadius && ds <= de -> DragMode.START
                        de <= grabRadius -> DragMode.END
                        else -> DragMode.SCRUB
                    }
                    fun apply(x: Float) {
                        val t = timeAt(x)
                        val s = currentSelection.value
                        when (mode) {
                            DragMode.START -> currentOnSelection.value(TimeRange(minOf(t, s.end - EditorViewModel.MIN_SELECTION), s.end))
                            DragMode.END -> currentOnSelection.value(TimeRange(s.start, maxOf(t, s.start + EditorViewModel.MIN_SELECTION)))
                            DragMode.SCRUB -> currentOnSeek.value(t)
                        }
                    }
                    if (mode == DragMode.SCRUB) apply(down.position.x)
                    val first = awaitTouchSlopOrCancellation(down.id) { change, _ -> change.consume() } ?: return@awaitEachGesture
                    apply(first.position.x)
                    drag(first.id) { change ->
                        change.consume()
                        apply(change.position.x)
                    }
                }
            },
    ) {
        val w = size.width
        val h = size.height
        val d = model.duration
        fun x(t: Double): Float = if (d > 0) (t / d * w).toFloat() else 0f

        // Filmstrip
        drawRect(Color(0xFF2A2A2A))
        if (images.isNotEmpty()) {
            val cell = w / images.size
            images.forEachIndexed { i, img ->
                val left = i * cell
                clipRect(left, 0f, left + cell, h) {
                    // scale to fill the cell height, centered horizontally
                    val scale = maxOf(cell / img.width, h / img.height)
                    val dw = (img.width * scale).toInt()
                    val dh = (img.height * scale).toInt()
                    drawImage(
                        img,
                        dstOffset = IntOffset((left + (cell - dw) / 2).toInt(), ((h - dh) / 2).toInt()),
                        dstSize = IntSize(dw, dh),
                    )
                }
            }
        }

        // Removed ranges: grey with diagonal hatch
        for (r in model.mergedRemoved) {
            val l = x(r.start); val rr = x(r.end)
            drawRect(Color(0x99303030), topLeft = Offset(l, 0f), size = Size(rr - l, h))
            clipRect(l, 0f, rr, h) {
                var s = l - h
                while (s < rr) {
                    drawLine(Color(0x66FFFFFF), Offset(s, h), Offset(s + h, 0f), strokeWidth = stroke2 / 2)
                    s += hatchStep
                }
            }
        }

        // Selection
        if (d > 0) {
            val sx = x(selection.start); val ex = x(selection.end)
            drawRect(RecordRed.copy(alpha = 0.18f), topLeft = Offset(sx, 0f), size = Size(ex - sx, h))
            drawRect(RecordRed, topLeft = Offset(sx, 0f), size = Size(ex - sx, h), style = Stroke(stroke2))
            for (hx in listOf(sx - handleW / 2, ex - handleW / 2)) {
                drawRoundRect(RecordRed, topLeft = Offset(hx, 0f), size = Size(handleW, h), cornerRadius = CornerRadius(handleW / 3))
                drawLine(Color.White, Offset(hx + handleW / 2, h * 0.3f), Offset(hx + handleW / 2, h * 0.7f), strokeWidth = stroke2)
            }
        }

        // Playhead
        val px = x(position)
        drawLine(Color.White, Offset(px, 0f), Offset(px, h), strokeWidth = stroke2)
    }
}
