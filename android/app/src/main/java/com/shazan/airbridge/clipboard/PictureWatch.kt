package com.shazan.airbridge.clipboard

import android.app.KeyguardManager
import android.content.Context
import android.database.ContentObserver
import android.hardware.camera2.CameraManager
import android.net.Uri
import android.os.Handler
import android.os.PowerManager
import android.provider.MediaStore
import android.util.Log
import com.shazan.airbridge.control.accessibility.TypingAccessibilityService

/**
 * Pictures being saved, mostly screenshots: [Screenshots] reads them from the folder the user picked. Some phones also put them
 * on the clipboard. Nothing announces that copy, so the sign is the
 * picture being saved. Android tells every app that a picture was added, not what it is: this needs no permission and never
 * looks at the picture. The clipboard is then looked at once, and only a new copy is sent. Main thread only.
 */
/** [onSaved]: any picture was saved (once per burst); [onPicture]: and the clipboard may be looked at now. */
internal class PictureWatch(private val context: Context, private val main: Handler, private val onSaved: () -> Unit, private val onPicture: () -> Unit) {
    private var savedAt = 0L
    private var lastAt = 0L
    private val openCameras = HashSet<String>()
    private var cameraClosedAt = 0L
    private var on = false

    private val observer = object : ContentObserver(main) {
        override fun onChange(selfChange: Boolean, uri: Uri?) = saved()
    }
    private val cameras = object : CameraManager.AvailabilityCallback() {
        override fun onCameraUnavailable(cameraId: String) { openCameras += cameraId }
        override fun onCameraAvailable(cameraId: String) { if (openCameras.remove(cameraId)) cameraClosedAt = now() }
    }

    fun start() {
        if (on) return
        on = true
        try { context.contentResolver.registerContentObserver(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, true, observer) }
        catch (e: Exception) { Log.w(TAG, "pictures can't be watched", e) }
        try { context.getSystemService(CameraManager::class.java)?.registerAvailabilityCallback(cameras, main) } catch (e: Exception) { Log.w(TAG, "camera state unknown", e) }
    }

    fun stop() {
        if (!on) return
        on = false
        context.contentResolver.unregisterContentObserver(observer)
        try { context.getSystemService(CameraManager::class.java)?.unregisterAvailabilityCallback(cameras) } catch (_: Exception) {}
        openCameras.clear()
    }

    private fun saved() {
        val t = now()
        if (t - savedAt >= GAP_MS) { savedAt = t; onSaved() }
        val because = skip(t)
        if (because != null) { Log.d(TAG, "picture saved: $because"); return }
        lastAt = t
        onPicture()
    }

    private fun skip(t: Long): String? = when {
        t - lastAt < GAP_MS -> "just looked" // one picture is announced several times
        openCameras.isNotEmpty() || t - cameraClosedAt < CAMERA_MS -> "a photo" // looking would take the focus from the camera app
        context.getSystemService(PowerManager::class.java)?.isInteractive == false -> "screen off"
        context.getSystemService(KeyguardManager::class.java)?.isKeyguardLocked == true -> "locked"
        TypingAccessibilityService.keyboardShown() -> "typing" // it would close the keyboard
        else -> null
    }

    private fun now() = android.os.SystemClock.elapsedRealtime()

    private companion object {
        const val TAG = "PictureWatch"
        const val GAP_MS = 1_500L
        const val CAMERA_MS = 3_000L
    }
}
