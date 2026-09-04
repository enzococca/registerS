package com.enzo.registers.camera

import android.annotation.SuppressLint
import android.graphics.Color
import android.graphics.Outline
import android.graphics.PixelFormat
import android.provider.Settings
import android.util.Log
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.view.ViewOutlineProvider
import android.view.WindowManager
import android.widget.FrameLayout
import androidx.camera.core.CameraSelector
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.core.content.ContextCompat
import androidx.lifecycle.LifecycleService

/**
 * A small draggable window showing the front camera, drawn above every app so the
 * MediaProjection captures it. Requires "display over other apps".
 */
object CameraOverlay {
    private const val TAG = "CameraOverlay"
    private const val WIDTH_DP = 160
    private const val HEIGHT_DP = 213
    private const val MARGIN_X_DP = 16
    private const val MARGIN_Y_DP = 120
    private const val CORNER_DP = 16

    private var windowManager: WindowManager? = null
    private var view: View? = null
    private var provider: ProcessCameraProvider? = null

    val isShowing: Boolean get() = view != null

    @SuppressLint("ClickableViewAccessibility")
    fun show(service: LifecycleService) {
        if (view != null) return
        if (!Settings.canDrawOverlays(service)) {
            Log.w(TAG, "Overlay permission not granted; camera window skipped")
            return
        }
        val density = service.resources.displayMetrics.density
        fun dp(v: Int) = (v * density).toInt()

        val wm = service.getSystemService(WindowManager::class.java)
        val params = WindowManager.LayoutParams(
            dp(WIDTH_DP), dp(HEIGHT_DP),
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = dp(MARGIN_X_DP)
            y = dp(MARGIN_Y_DP)
        }

        val container = FrameLayout(service).apply {
            setBackgroundColor(Color.BLACK)
            outlineProvider = object : ViewOutlineProvider() {
                override fun getOutline(v: View, outline: Outline) {
                    outline.setRoundRect(0, 0, v.width, v.height, dp(CORNER_DP).toFloat())
                }
            }
            clipToOutline = true
        }
        val preview = PreviewView(service).apply {
            implementationMode = PreviewView.ImplementationMode.COMPATIBLE
            scaleType = PreviewView.ScaleType.FILL_CENTER
        }
        container.addView(preview, ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)

        var downX = 0f; var downY = 0f; var startX = 0; var startY = 0
        container.setOnTouchListener { _, event ->
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    downX = event.rawX; downY = event.rawY
                    startX = params.x; startY = params.y
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    params.x = startX + (event.rawX - downX).toInt()
                    params.y = startY + (event.rawY - downY).toInt()
                    runCatching { wm.updateViewLayout(container, params) }
                    true
                }
                else -> true
            }
        }

        try {
            wm.addView(container, params)
        } catch (e: Exception) {
            Log.e(TAG, "Cannot add overlay window", e)
            return
        }
        windowManager = wm
        view = container

        val future = ProcessCameraProvider.getInstance(service)
        future.addListener({
            if (view !== container) return@addListener // hidden before the camera was ready
            try {
                val p = future.get()
                provider = p
                val useCase = Preview.Builder().build().also { it.surfaceProvider = preview.surfaceProvider }
                p.unbindAll()
                p.bindToLifecycle(service, CameraSelector.DEFAULT_FRONT_CAMERA, useCase)
            } catch (e: Exception) {
                Log.e(TAG, "Front camera unavailable", e)
            }
        }, ContextCompat.getMainExecutor(service))
    }

    fun hide() {
        runCatching { provider?.unbindAll() }
        provider = null
        val v = view ?: return
        view = null
        runCatching { windowManager?.removeView(v) }
        windowManager = null
    }
}
