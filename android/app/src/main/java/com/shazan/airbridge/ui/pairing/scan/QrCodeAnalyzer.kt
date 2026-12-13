package com.shazan.airbridge.ui.pairing.scan

import android.os.SystemClock
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Reports the QR codes in view (all of them, so the screen can tell a pairing code from a web link). While it is
 * unpaused a code is reported once; call [reset] to listen again. [zoomTo] zooms the camera in by itself when a code is
 * there but too small to read, and back out when that didn't help ([zoom] is the camera's zoom now).
 */
class QrCodeAnalyzer(
    private val zoom: () -> Float = { 1f },
    private val zoomTo: ((Float) -> Boolean)? = null,
    private val onCodes: (List<String>) -> Unit,
) : ImageAnalysis.Analyzer {
    private val reader = QrReader()
    private val paused = AtomicBoolean(false)
    private var buf = ByteArray(0)
    private var small = 0
    private var zoomedAt = 0L

    fun reset() = paused.set(false)

    override fun analyze(imageProxy: ImageProxy) {
        imageProxy.use { img ->
            if (paused.get()) return
            val plane = img.planes.firstOrNull() ?: return
            val n = plane.buffer.remaining()
            if (buf.size != n) buf = ByteArray(n)
            plane.buffer.get(buf)
            val found = try { reader.read(buf, plane.rowStride, img.width, img.height) } catch (_: RuntimeException) { return }
            if (found.texts.isNotEmpty()) {
                small = 0
                if (paused.compareAndSet(false, true)) onCodes(found.texts)
            } else closer(found.span)
        }
    }

    private fun closer(span: Float?) {
        val set = zoomTo ?: return
        val now = SystemClock.elapsedRealtime()
        if (zoomedAt != 0L && now - zoomedAt < 900) return // the camera is still getting there
        if (span != null && span < 0.35f) small++ else if (small > 0) small--
        if (small >= 3) {
            small = 0
            if (set((zoom() * (0.5f / span!!).coerceIn(1.2f, 2.5f)).coerceAtMost(5f))) zoomedAt = now
        } else if (zoomedAt != 0L && now - zoomedAt > 4_000 && zoom() > 1.05f) {
            if (set(1f)) zoomedAt = 0L
        }
    }
}
