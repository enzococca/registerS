package com.enzo.registers.recording

import android.Manifest
import android.app.Notification
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.util.Log
import androidx.core.content.ContextCompat
import androidx.lifecycle.LifecycleService
import androidx.lifecycle.lifecycleScope
import com.enzo.registers.App
import com.enzo.registers.MainActivity
import com.enzo.registers.R
import com.enzo.registers.library.RecordingStore
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Foreground service (mediaProjection|microphone|camera) that owns the MediaProjection
 * and the [ScreenRecorder] for the duration of one recording.
 */
class RecordingService : LifecycleService() {

    private var recorder: ScreenRecorder? = null
    private var projection: MediaProjection? = null
    private val stopping = AtomicBoolean(false)

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        super.onStartCommand(intent, flags, startId)
        when (intent?.action) {
            ACTION_START -> if (recorder == null) startRecording(intent) else Log.w(TAG, "Already recording")
            ACTION_STOP -> stopRecording()
            else -> stopSelf()
        }
        return START_NOT_STICKY
    }

    private fun startRecording(intent: Intent) {
        val resultCode = intent.getIntExtra(EXTRA_RESULT_CODE, Int.MIN_VALUE)
        @Suppress("DEPRECATION")
        val data = intent.getParcelableExtra<Intent>(EXTRA_RESULT_DATA)
        val mic = intent.getBooleanExtra(EXTRA_MIC, false) && granted(Manifest.permission.RECORD_AUDIO)
        val camera = intent.getBooleanExtra(EXTRA_CAMERA, false) && granted(Manifest.permission.CAMERA)
        if (resultCode == Int.MIN_VALUE || data == null) {
            fail("Consenso alla registrazione mancante")
            return
        }

        // startForeground must precede getMediaProjection (Android 14+).
        var types = ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION
        if (mic) types = types or ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
        if (camera) types = types or ServiceInfo.FOREGROUND_SERVICE_TYPE_CAMERA
        try {
            startForeground(NOTIFICATION_ID, buildNotification(), types)
        } catch (e: Exception) {
            Log.e(TAG, "startForeground failed", e)
            fail(e.message ?: e.toString())
            return
        }

        try {
            val mpm = getSystemService(MediaProjectionManager::class.java)
            val proj = mpm.getMediaProjection(resultCode, data) ?: throw IllegalStateException("MediaProjection nulla")
            projection = proj
            val store = RecordingStore(this)
            val rec = ScreenRecorder(this, proj, store.newTempFile(), mic) { stopRecording() }
            rec.start()
            recorder = rec
            RecordingState.setError(null)
            RecordingState.setRecording(true)
            if (camera) showCameraOverlay()
        } catch (e: Exception) {
            Log.e(TAG, "Failed to start recording", e)
            runCatching { recorder?.stop() }
            recorder = null
            runCatching { projection?.stop() }
            projection = null
            fail(e.message ?: e.toString())
        }
    }

    /** Overlay hook; wired to CameraOverlay by the camera task. */
    private fun showCameraOverlay() { cameraOverlayShow?.invoke(this) }
    private fun hideCameraOverlay() { cameraOverlayHide?.invoke() }

    private fun stopRecording() {
        val rec = recorder ?: return
        if (!stopping.compareAndSet(false, true)) return
        recorder = null
        hideCameraOverlay()
        lifecycleScope.launch(Dispatchers.IO) {
            val result = runCatching { rec.stop() }
            withContext(Dispatchers.Main) {
                result.onSuccess { file ->
                    Log.i(TAG, "Recording saved: ${file.name} (${file.length()} bytes)")
                    RecordingState.emitFinished(file)
                }.onFailure { e ->
                    Log.e(TAG, "Recording failed", e)
                    RecordingState.setError(
                        if (e is NoFramesRecordedException) getString(R.string.no_frames) else (e.message ?: e.toString()),
                    )
                }
                projection = null
                finish()
            }
        }
    }

    private fun fail(message: String) {
        RecordingState.setError(message)
        finish()
    }

    private fun finish() {
        RecordingState.setRecording(false)
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    override fun onDestroy() {
        // Best effort if the system kills us while recording.
        recorder?.let { rec ->
            recorder = null
            hideCameraOverlay()
            runCatching { rec.stop() }.onSuccess { RecordingState.emitFinished(it) }
            RecordingState.setRecording(false)
        }
        super.onDestroy()
    }

    private fun granted(permission: String) =
        ContextCompat.checkSelfPermission(this, permission) == PackageManager.PERMISSION_GRANTED

    private fun buildNotification(): Notification {
        val stopIntent = PendingIntent.getService(
            this, 1,
            Intent(this, RecordingService::class.java).setAction(ACTION_STOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val openIntent = PendingIntent.getActivity(
            this, 0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val stopAction = Notification.Action.Builder(null, getString(R.string.stop), stopIntent).build()
        return Notification.Builder(this, App.CHANNEL_RECORDING)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(getString(R.string.notif_recording))
            .setContentIntent(openIntent)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .addAction(stopAction)
            .apply { if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE) }
            .build()
    }

    companion object {
        private const val TAG = "RecordingService"
        const val ACTION_START = "com.enzo.registers.action.START"
        const val ACTION_STOP = "com.enzo.registers.action.STOP"
        const val EXTRA_RESULT_CODE = "resultCode"
        const val EXTRA_RESULT_DATA = "resultData"
        const val EXTRA_MIC = "mic"
        const val EXTRA_CAMERA = "camera"
        private const val NOTIFICATION_ID = 1

        /** Set by the camera overlay module; keeps the service compilable without it. */
        @Volatile var cameraOverlayShow: ((LifecycleService) -> Unit)? = null
        @Volatile var cameraOverlayHide: (() -> Unit)? = null

        fun start(context: Context, resultCode: Int, data: Intent, mic: Boolean, camera: Boolean) {
            val intent = Intent(context, RecordingService::class.java)
                .setAction(ACTION_START)
                .putExtra(EXTRA_RESULT_CODE, resultCode)
                .putExtra(EXTRA_RESULT_DATA, data)
                .putExtra(EXTRA_MIC, mic)
                .putExtra(EXTRA_CAMERA, camera)
            ContextCompat.startForegroundService(context, intent)
        }

        fun stop(context: Context) {
            context.startService(Intent(context, RecordingService::class.java).setAction(ACTION_STOP))
        }
    }
}
