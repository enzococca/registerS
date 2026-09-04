package com.enzo.registers.recording

import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.asStateFlow
import java.io.File

/** Process-wide recording state shared between [RecordingService] and the UI. */
object RecordingState {
    private val _isRecording = MutableStateFlow(false)
    val isRecording: StateFlow<Boolean> = _isRecording.asStateFlow()

    private val _lastError = MutableStateFlow<String?>(null)
    val lastError: StateFlow<String?> = _lastError.asStateFlow()

    private val _finished = MutableSharedFlow<File>(extraBufferCapacity = 4)
    val finished: SharedFlow<File> = _finished.asSharedFlow()

    internal fun setRecording(recording: Boolean) { _isRecording.value = recording }
    internal fun setError(message: String?) { _lastError.value = message }
    internal fun emitFinished(file: File) { _finished.tryEmit(file) }

    fun clearError() { _lastError.value = null }
}
