package com.enzo.registers.ui

import android.widget.Toast
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import com.enzo.registers.R
import com.enzo.registers.edit.TimeRange
import com.enzo.registers.export.ExportPreset
import com.enzo.registers.export.ExportState
import com.enzo.registers.export.Exporter
import com.enzo.registers.export.GallerySaver
import com.enzo.registers.export.SourceInfo
import com.enzo.registers.library.RecordingFile
import com.enzo.registers.recording.RecordingState
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File

private sealed interface SheetPhase {
    data object Choose : SheetPhase
    data class Exporting(val fraction: Float) : SheetPhase
    data class Done(val file: File) : SheetPhase
    data class Failed(val message: String) : SheetPhase
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ExportSheet(file: RecordingFile, kept: List<TimeRange>, onDismiss: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val exporter = remember { Exporter(context) }
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    var preset by remember { mutableStateOf(ExportPreset.MEDIUM) }
    var phase by remember { mutableStateOf<SheetPhase>(SheetPhase.Choose) }
    var attempt by remember { mutableStateOf(0) }
    val source by produceState<SourceInfo?>(null, file) { value = withContext(Dispatchers.IO) { SourceInfo.read(file.file) } }
    val savedText = stringResource(R.string.saved)

    LaunchedEffect(attempt) {
        if (attempt == 0) return@LaunchedEffect
        phase = SheetPhase.Exporting(0f)
        exporter.export(file, kept, preset).collect { state ->
            phase = when (state) {
                is ExportState.Progress -> SheetPhase.Exporting(state.fraction)
                is ExportState.Done -> { RecordingState.emitFinished(state.file); SheetPhase.Done(state.file) }
                is ExportState.Failed -> SheetPhase.Failed(state.error.message ?: state.error.toString())
            }
        }
    }

    ModalBottomSheet(onDismissRequest = onDismiss, sheetState = sheetState) {
        Column(
            Modifier
                .fillMaxWidth()
                .padding(horizontal = 20.dp)
                .padding(bottom = 32.dp),
        ) {
            when (val p = phase) {
                SheetPhase.Choose -> {
                    Text(stringResource(R.string.export), style = MaterialTheme.typography.titleLarge)
                    Spacer(Modifier.height(8.dp))
                    PresetRow(ExportPreset.ORIGINAL, R.string.quality_original, R.string.quality_original_sub, preset) { preset = it }
                    PresetRow(ExportPreset.MEDIUM, R.string.quality_medium, R.string.quality_medium_sub, preset) { preset = it }
                    PresetRow(ExportPreset.SMALL, R.string.quality_small, R.string.quality_small_sub, preset) { preset = it }
                    Spacer(Modifier.height(8.dp))
                    val keptSec = kept.sumOf { it.duration }
                    val estimate = source?.let { formatSize(exporter.estimateBytes(it, kept, preset)) } ?: "…"
                    Text(
                        "${stringResource(R.string.final_duration)} ${formatDuration((keptSec * 1000).toLong())} · ${stringResource(R.string.estimated_size, estimate)}",
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    Spacer(Modifier.height(16.dp))
                    Button(onClick = { attempt++ }, modifier = Modifier.fillMaxWidth()) { Text(stringResource(R.string.export)) }
                }
                is SheetPhase.Exporting -> {
                    Text(stringResource(R.string.exporting), style = MaterialTheme.typography.titleMedium)
                    Spacer(Modifier.height(16.dp))
                    LinearProgressIndicator(progress = { p.fraction }, modifier = Modifier.fillMaxWidth())
                    Spacer(Modifier.height(8.dp))
                    Text("${(p.fraction * 100).toInt()} %", style = MaterialTheme.typography.bodyMedium)
                }
                is SheetPhase.Done -> {
                    Text(stringResource(R.string.export_done), style = MaterialTheme.typography.titleMedium)
                    Spacer(Modifier.height(4.dp))
                    Text("${p.file.name} · ${formatSize(p.file.length())}", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Spacer(Modifier.height(16.dp))
                    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        Button(
                            onClick = {
                                scope.launch {
                                    runCatching { GallerySaver.save(context, p.file) }
                                        .onSuccess { Toast.makeText(context, savedText, Toast.LENGTH_SHORT).show() }
                                        .onFailure { Toast.makeText(context, it.message ?: it.toString(), Toast.LENGTH_LONG).show() }
                                }
                            },
                            modifier = Modifier.weight(1f),
                        ) { Text(stringResource(R.string.save_to_gallery)) }
                        OutlinedButton(
                            onClick = { context.startActivity(GallerySaver.shareIntent(context, p.file)) },
                            modifier = Modifier.weight(1f),
                        ) { Text(stringResource(R.string.share)) }
                    }
                }
                is SheetPhase.Failed -> {
                    Text(stringResource(R.string.export_error), style = MaterialTheme.typography.titleMedium, color = MaterialTheme.colorScheme.error)
                    Spacer(Modifier.height(4.dp))
                    Text(p.message, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Spacer(Modifier.height(16.dp))
                    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        Button(onClick = { attempt++ }, modifier = Modifier.weight(1f)) { Text(stringResource(R.string.retry)) }
                        OutlinedButton(onClick = onDismiss, modifier = Modifier.weight(1f)) { Text(stringResource(R.string.close)) }
                    }
                }
            }
        }
    }
}

@Composable
private fun PresetRow(value: ExportPreset, title: Int, subtitle: Int, selected: ExportPreset, onSelect: (ExportPreset) -> Unit) {
    Row(
        Modifier
            .fillMaxWidth()
            .clickable { onSelect(value) }
            .padding(vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        RadioButton(selected = selected == value, onClick = { onSelect(value) })
        Spacer(Modifier.width(4.dp))
        Column {
            Text(stringResource(title), style = MaterialTheme.typography.bodyLarge)
            Text(stringResource(subtitle), style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}
