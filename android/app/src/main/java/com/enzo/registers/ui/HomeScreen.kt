package com.enzo.registers.ui

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.projection.MediaProjectionManager
import android.net.Uri
import android.os.Build
import android.os.StatFs
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Mic
import androidx.compose.material.icons.filled.MicOff
import androidx.compose.material.icons.filled.TouchApp
import androidx.compose.material.icons.filled.Videocam
import androidx.compose.material.icons.filled.VideocamOff
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.enzo.registers.R
import com.enzo.registers.library.RecordingFile
import com.enzo.registers.recording.RecordingService
import com.enzo.registers.recording.RecordingState
import kotlinx.coroutines.launch

private const val MIN_FREE_BYTES = 500L * 1024L * 1024L

private fun Context.granted(permission: String) =
    ContextCompat.checkSelfPermission(this, permission) == PackageManager.PERMISSION_GRANTED

private fun Context.openOverlaySettings() {
    startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName")).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
}

// Android only draws touch dots itself ("Show taps", a developer option): apps can neither see touches that land
// in other apps nor flip that private system setting, so the chip reads its state and sends the user there.
private fun Context.showTapsOn() = Settings.System.getInt(contentResolver, "show_touches", 0) == 1

private fun Context.developerOptionsOn() =
    Settings.Global.getInt(contentResolver, Settings.Global.DEVELOPMENT_SETTINGS_ENABLED, 0) == 1

private fun Context.openShowTapsSettings() {
    val action = if (developerOptionsOn()) Settings.ACTION_APPLICATION_DEVELOPMENT_SETTINGS else Settings.ACTION_DEVICE_INFO_SETTINGS
    runCatching { startActivity(Intent(action).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
        .onFailure { runCatching { startActivity(Intent(Settings.ACTION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) } }
}

@Composable
fun HomeScreen(vm: HomeViewModel, onOpen: (RecordingFile) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val recordings by vm.recordings.collectAsStateWithLifecycle()
    val isRecording by vm.isRecording.collectAsStateWithLifecycle()
    val micEnabled by vm.micEnabled.collectAsStateWithLifecycle()
    val cameraEnabled by vm.cameraEnabled.collectAsStateWithLifecycle()
    val lastError by RecordingState.lastError.collectAsStateWithLifecycle()
    val snackbar = remember { SnackbarHostState() }
    var showLowSpace by remember { mutableStateOf(false) }
    var showTaps by remember { mutableStateOf(context.showTapsOn()) }
    var showTapsHelp by remember { mutableStateOf(false) }

    val micDenied = stringResource(R.string.mic_denied)
    val cameraDenied = stringResource(R.string.camera_denied)
    val overlayNeeded = stringResource(R.string.overlay_needed)
    fun toast(msg: String) { scope.launch { snackbar.showSnackbar(msg) } }

    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { vm.reload(); showTaps = context.showTapsOn() }
    LaunchedEffect(lastError) {
        lastError?.let { snackbar.showSnackbar(it); RecordingState.clearError() }
    }

    // --- start flow ---
    val projectionManager = remember { context.getSystemService(MediaProjectionManager::class.java) }
    val projectionLauncher = rememberLauncherForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
        val data = result.data
        if (result.resultCode == Activity.RESULT_OK && data != null) {
            RecordingService.start(context, result.resultCode, data, vm.micEnabled.value, vm.cameraEnabled.value)
        }
    }
    fun launchProjection() = projectionLauncher.launch(projectionManager.createScreenCaptureIntent())

    val recordPermissions = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { results ->
        if (results[Manifest.permission.RECORD_AUDIO] == false && vm.micEnabled.value) { vm.setMic(false); toast(micDenied) }
        if (results[Manifest.permission.CAMERA] == false && vm.cameraEnabled.value) { vm.setCamera(false); toast(cameraDenied) }
        launchProjection()
    }

    fun onRecordTapped() {
        if (isRecording) { RecordingService.stop(context); return }
        val free = runCatching { StatFs(vm.store.dir().path).availableBytes }.getOrDefault(Long.MAX_VALUE)
        if (free < MIN_FREE_BYTES) { showLowSpace = true; return }
        if (cameraEnabled && !Settings.canDrawOverlays(context)) { context.openOverlaySettings(); toast(overlayNeeded); return }
        val needed = mutableListOf<String>()
        if (Build.VERSION.SDK_INT >= 33 && !context.granted(Manifest.permission.POST_NOTIFICATIONS)) needed += Manifest.permission.POST_NOTIFICATIONS
        // Internal audio capture needs RECORD_AUDIO too; if denied the recording is silent.
        if (!context.granted(Manifest.permission.RECORD_AUDIO)) needed += Manifest.permission.RECORD_AUDIO
        if (cameraEnabled && !context.granted(Manifest.permission.CAMERA)) needed += Manifest.permission.CAMERA
        if (needed.isEmpty()) launchProjection() else recordPermissions.launch(needed.toTypedArray())
    }

    // --- lazy toggle permissions ---
    val micPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { ok ->
        if (ok) vm.setMic(true) else { vm.setMic(false); toast(micDenied) }
    }
    val cameraPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { ok ->
        if (ok) {
            vm.setCamera(true)
            if (!Settings.canDrawOverlays(context)) { context.openOverlaySettings(); toast(overlayNeeded) }
        } else { vm.setCamera(false); toast(cameraDenied) }
    }
    fun toggleMic(on: Boolean) {
        if (!on) { vm.setMic(false); return }
        if (context.granted(Manifest.permission.RECORD_AUDIO)) vm.setMic(true) else micPermission.launch(Manifest.permission.RECORD_AUDIO)
    }
    fun toggleCamera(on: Boolean) {
        if (!on) { vm.setCamera(false); return }
        if (context.granted(Manifest.permission.CAMERA)) {
            vm.setCamera(true)
            if (!Settings.canDrawOverlays(context)) { context.openOverlaySettings(); toast(overlayNeeded) }
        } else cameraPermission.launch(Manifest.permission.CAMERA)
    }

    Scaffold(snackbarHost = { SnackbarHost(snackbar) }) { padding ->
        Column(
            Modifier
                .fillMaxSize()
                .padding(padding),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Spacer(Modifier.height(32.dp))
            RecordButton(isRecording = isRecording, onClick = ::onRecordTapped)
            Spacer(Modifier.height(12.dp))
            Text(
                stringResource(if (isRecording) R.string.recording_in_progress else R.string.tap_to_record),
                style = MaterialTheme.typography.bodyMedium,
                color = if (isRecording) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
                textAlign = TextAlign.Center,
            )
            Spacer(Modifier.height(16.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                FilterChip(
                    selected = micEnabled,
                    onClick = { toggleMic(!micEnabled) },
                    enabled = !isRecording,
                    label = { Text(stringResource(R.string.microphone)) },
                    leadingIcon = { Icon(if (micEnabled) Icons.Default.Mic else Icons.Default.MicOff, null, Modifier.size(FilterChipDefaults.IconSize)) },
                )
                FilterChip(
                    selected = cameraEnabled,
                    onClick = { toggleCamera(!cameraEnabled) },
                    enabled = !isRecording,
                    label = { Text(stringResource(R.string.front_camera)) },
                    leadingIcon = { Icon(if (cameraEnabled) Icons.Default.Videocam else Icons.Default.VideocamOff, null, Modifier.size(FilterChipDefaults.IconSize)) },
                )
            }
            Spacer(Modifier.height(8.dp))
            FilterChip(
                selected = showTaps,
                onClick = { showTapsHelp = true },
                enabled = !isRecording,
                label = { Text(stringResource(R.string.show_taps)) },
                leadingIcon = { Icon(Icons.Default.TouchApp, null, Modifier.size(FilterChipDefaults.IconSize)) },
            )
            Spacer(Modifier.height(20.dp))
            HorizontalDivider()
            if (recordings.isEmpty()) {
                Box(Modifier.fillMaxSize().padding(32.dp), contentAlignment = Alignment.Center) {
                    Text(
                        stringResource(R.string.empty_list),
                        style = MaterialTheme.typography.bodyLarge,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        textAlign = TextAlign.Center,
                    )
                }
            } else {
                LazyColumn(Modifier.fillMaxSize()) {
                    items(recordings, key = { it.file.path }) { rec ->
                        RecordingRow(
                            file = rec,
                            loadInfo = vm::info,
                            onOpen = { onOpen(rec) },
                            onDelete = { vm.delete(rec) },
                        )
                        HorizontalDivider(Modifier.padding(start = 94.dp), thickness = 0.5.dp)
                    }
                }
            }
        }
    }

    if (showTapsHelp) {
        AlertDialog(
            onDismissRequest = { showTapsHelp = false },
            confirmButton = { TextButton(onClick = { showTapsHelp = false; context.openShowTapsSettings() }) { Text(stringResource(R.string.open_settings)) } },
            dismissButton = { TextButton(onClick = { showTapsHelp = false }) { Text(stringResource(R.string.close)) } },
            title = { Text(stringResource(R.string.show_taps)) },
            text = { Text(stringResource(if (context.developerOptionsOn()) R.string.show_taps_how else R.string.show_taps_enable_dev)) },
        )
    }

    if (showLowSpace) {
        AlertDialog(
            onDismissRequest = { showLowSpace = false },
            confirmButton = { TextButton(onClick = { showLowSpace = false }) { Text(stringResource(R.string.ok)) } },
            text = { Text(stringResource(R.string.low_space)) },
        )
    }
}
