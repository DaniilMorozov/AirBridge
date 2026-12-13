package com.shazan.airbridge.ui.pairing.scan

import android.graphics.Bitmap
import android.graphics.PointF
import androidx.camera.core.ImageProxy
import kotlin.math.max
import kotlin.math.min
import zxingcpp.BarcodeReader

/**
 * Reads QR codes with zxing-cpp, on the phone and without telling anyone: no service, no network, no usage reports.
 * Finds every code in the picture, at any angle, also light on dark. Not thread-safe.
 */
class QrReader {
    /**
     * What one picture gave: the texts, or, when a code is there but couldn't be read (blurred, too small), where its
     * middle is (0..1 across the upright picture) and how much of the picture's short side it spans.
     */
    class Found(val texts: List<String>, val unread: Unread? = null)
    class Unread(val at: PointF, val span: Float)

    private val reader = BarcodeReader(
        BarcodeReader.Options(
            formats = setOf(BarcodeReader.Format.QR_CODE),
            tryHarder = true, tryRotate = true, tryInvert = true, tryDownscale = true, returnErrors = true,
        ),
    )

    /** A camera frame. */
    fun read(image: ImageProxy): Found {
        val turned = image.imageInfo.rotationDegrees % 180 != 0
        return found(reader.read(image), if (turned) image.height else image.width, if (turned) image.width else image.height)
    }

    /** A photo or screenshot. */
    fun read(picture: Bitmap): Found = found(reader.read(picture), picture.width, picture.height)

    private fun found(all: List<BarcodeReader.Result>, width: Int, height: Int): Found {
        val texts = all.filter { it.error == null }.mapNotNull { it.text }.filter { it.isNotBlank() }.distinct()
        if (texts.isNotEmpty()) return Found(texts)
        val p = all.firstOrNull()?.position ?: return Found(emptyList())
        val xs = listOf(p.topLeft.x, p.topRight.x, p.bottomRight.x, p.bottomLeft.x)
        val ys = listOf(p.topLeft.y, p.topRight.y, p.bottomRight.y, p.bottomLeft.y)
        val size = max(xs.max() - xs.min(), ys.max() - ys.min())
        if (size < 12) return Found(emptyList())
        val at = PointF((xs.average() / width).toFloat().coerceIn(0f, 1f), (ys.average() / height).toFloat().coerceIn(0f, 1f))
        return Found(emptyList(), Unread(at, size.toFloat() / min(width, height)))
    }
}
