package com.enzo.registers.ui

import androidx.compose.animation.core.animateDpAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.enzo.registers.R
import com.enzo.registers.ui.theme.RecordRed

/** The one big red button: a filled circle to record, a square while recording (tap to stop). */
@Composable
fun RecordButton(isRecording: Boolean, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val haptic = LocalHapticFeedback.current
    val label = stringResource(if (isRecording) R.string.stop else R.string.record)
    val innerSize by animateDpAsState(if (isRecording) 52.dp else 100.dp, label = "rec-size")
    val innerShape = if (isRecording) RoundedCornerShape(10.dp) else CircleShape
    Box(
        modifier = modifier
            .size(120.dp)
            .clip(CircleShape)
            .border(4.dp, RecordRed, CircleShape)
            .clickable {
                haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                onClick()
            }
            .semantics { contentDescription = label },
        contentAlignment = Alignment.Center,
    ) {
        Box(
            Modifier
                .size(innerSize)
                .clip(innerShape)
                .background(RecordRed),
        )
    }
}
