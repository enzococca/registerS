package com.enzo.registers.ui

import android.app.Application
import android.content.Context
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.enzo.registers.library.RecordingFile
import com.enzo.registers.library.RecordingStore
import com.enzo.registers.recording.RecordingState
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class HomeViewModel(app: Application) : AndroidViewModel(app) {

    val store = RecordingStore(app)
    private val prefs = app.getSharedPreferences("prefs", Context.MODE_PRIVATE)

    private val _recordings = MutableStateFlow<List<RecordingFile>>(emptyList())
    val recordings: StateFlow<List<RecordingFile>> = _recordings.asStateFlow()

    val isRecording: StateFlow<Boolean> = RecordingState.isRecording

    private val _micEnabled = MutableStateFlow(prefs.getBoolean(KEY_MIC, false))
    val micEnabled: StateFlow<Boolean> = _micEnabled.asStateFlow()

    private val _cameraEnabled = MutableStateFlow(prefs.getBoolean(KEY_CAMERA, false))
    val cameraEnabled: StateFlow<Boolean> = _cameraEnabled.asStateFlow()

    init {
        reload()
        viewModelScope.launch { RecordingState.finished.collect { reload() } }
    }

    fun setMic(enabled: Boolean) {
        _micEnabled.value = enabled
        prefs.edit().putBoolean(KEY_MIC, enabled).apply()
    }

    fun setCamera(enabled: Boolean) {
        _cameraEnabled.value = enabled
        prefs.edit().putBoolean(KEY_CAMERA, enabled).apply()
    }

    fun reload() {
        viewModelScope.launch { _recordings.value = withContext(Dispatchers.IO) { store.list() } }
    }

    fun delete(f: RecordingFile) {
        viewModelScope.launch {
            withContext(Dispatchers.IO) { store.delete(f) }
            reload()
        }
    }

    suspend fun info(f: RecordingFile): RecordingStore.RecordingInfo = store.info(f)

    private companion object {
        const val KEY_MIC = "mic"
        const val KEY_CAMERA = "camera"
    }
}
