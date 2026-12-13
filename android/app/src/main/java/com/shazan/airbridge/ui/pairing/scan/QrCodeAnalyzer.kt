package com.shazan.airbridge.ui.pairing.scan

import android.os.SystemClock
import android.util.Log
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import com.shazan.airbridge.BuildConfig
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Reports the QR codes in view (all of them, so the screen can tell a pairing code from a web link). While it is
 * unpaused a code is reported once; call [reset] to listen again. A code that is there but can't be read is either out
 * of focus or too small: [focus] gets the place to focus on, and [zoomTo] zooms in by itself, and back out when that
 * didn't help ([zoom] is the camera's zoom now).
 */
class QrCodeAnalyzer(
    private val zoom: () -> Float = { 1f },
    private val zoomTo: ((Float) -> Boolean)? = null,
    private val focus: ((QrReader.Unread) -> Unit)? = null,
    private val onCodes: (List<String>) -> Unit,
) : ImageAnalysis.Analyzer {
    private val reader by lazy { QrReader() }
    private val paused = AtomicBoolean(false)
    private var small = 0
    private var zoomedAt = 0L
    private var focusedAt = 0L
    private var frames = 0
    private var since = 0L

    fun reset() = paused.set(false)

    override fun analyze(imageProxy: ImageProxy) {
        imageProxy.use { img ->
            if (paused.get()) return
            val t = SystemClock.elapsedRealtimeNanos()
            if (frames++ == 0) since = t
            val found = try { reader.read(img) } catch (_: RuntimeException) { return }
            if (BuildConfig.DEBUG && (frames % 60 == 1 || found.texts.isNotEmpty())) {
                val now = SystemClock.elapsedRealtimeNanos()
                Log.d("AirBridge.Qr", "frame $frames, ${img.width}x${img.height}, read in ${(now - t) / 1_000_000} ms, ${(now - since) / 1_000_000} ms since the first, codes ${found.texts.size}")
            }
            if (found.texts.isNotEmpty()) {
                small = 0
                frames = 0
                if (paused.compareAndSet(false, true)) onCodes(found.texts)
            } else help(found.unread)
        }
    }

    private fun help(seen: QrReader.Unread?) {
        val now = SystemClock.elapsedRealtime()
        if (seen != null && now - focusedAt > 1_500) { focusedAt = now; focus?.invoke(seen) }
        val set = zoomTo ?: return
        if (zoomedAt != 0L && now - zoomedAt < 900) return // the camera is still getting there
        if (seen != null && seen.span < 0.35f) small++ else if (small > 0) small--
        if (small >= 3) {
            small = 0
            if (set((zoom() * (0.5f / seen!!.span).coerceIn(1.2f, 2.5f)).coerceAtMost(5f))) zoomedAt = now
        } else if (zoomedAt != 0L && now - zoomedAt > 4_000 && zoom() > 1.05f) {
            if (set(1f)) zoomedAt = 0L
        }
    }
}
