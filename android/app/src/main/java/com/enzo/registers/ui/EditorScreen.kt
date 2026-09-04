package com.enzo.registers.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import com.enzo.registers.library.RecordingFile

/** Placeholder until the editor task lands. */
@Composable
fun EditorScreen(file: RecordingFile, onBack: () -> Unit) {
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { Text(file.name) }
}
