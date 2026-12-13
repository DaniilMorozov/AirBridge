package com.shazan.airbridge.ui.pairing.scan

import com.google.zxing.BarcodeFormat
import com.google.zxing.BinaryBitmap
import com.google.zxing.DecodeHintType
import com.google.zxing.LuminanceSource
import com.google.zxing.NotFoundException
import com.google.zxing.PlanarYUVLuminanceSource
import com.google.zxing.RGBLuminanceSource
import com.google.zxing.ResultPoint
import com.google.zxing.ResultPointCallback
import com.google.zxing.common.GlobalHistogramBinarizer
import com.google.zxing.common.HybridBinarizer
import com.google.zxing.multi.qrcode.QRCodeMultiReader
import com.google.zxing.qrcode.QRCodeReader
import kotlin.math.max

/**
 * Reads QR codes with ZXing, on the phone and without telling anyone: no service, no network, no usage reports.
 * Finds every code in the picture, at any angle, also light on dark. Not thread-safe.
 */
class QrReader {
    /** What one picture gave: the texts, or, when a code is there but too small to read, how much of the picture it spans. */
    class Found(val texts: List<String>, val span: Float? = null)

    private val corners = ArrayList<ResultPoint>()
    private var turn = 0
    private val hints = mapOf(
        DecodeHintType.POSSIBLE_FORMATS to listOf(BarcodeFormat.QR_CODE),
        DecodeHintType.TRY_HARDER to true,
        DecodeHintType.NEED_RESULT_POINT_CALLBACK to ResultPointCallback { p -> if (corners.size < 60) corners += p },
    )

    /** A camera frame's brightness plane. */
    fun read(luma: ByteArray, rowStride: Int, width: Int, height: Int): Found =
        read(PlanarYUVLuminanceSource(luma, rowStride, luma.size / rowStride, 0, 0, width, minOf(height, luma.size / rowStride), false), still = false)

    /** A photo or screenshot: worth a few more tries. */
    fun read(pixels: IntArray, width: Int, height: Int): Found = read(RGBLuminanceSource(width, height, pixels), still = true)

    private fun read(src: LuminanceSource, still: Boolean): Found {
        corners.clear()
        many(src)?.let { return Found(it) }
        one(src, hybrid = true)?.let { return Found(it) } // better than the first try at a code seen from the side
        if (still) one(src, hybrid = false)?.let { return Found(it) }
        // A small code: look at the middle of the picture twice as large.
        corners.clear()
        val near = Enlarged(src)
        one(near, hybrid = true)?.let { return Found(it) }
        val span = span(near.width, near.height)?.div(2) // the tries below look at changed pictures
        one(src.invert(), hybrid = true)?.let { return Found(it) }
        // Held at a slant a square code is an oblong one, which ZXing doesn't recognise: squeeze it back, one way per frame.
        for (across in if (still) listOf(true, false) else listOf(turn++ % 2 == 0)) one(Squeezed(src, across), hybrid = true)?.let { return Found(it) }
        return Found(emptyList(), span)
    }

    private fun many(src: LuminanceSource): List<String>? = try {
        QRCodeMultiReader().decodeMultiple(BinaryBitmap(HybridBinarizer(src)), hints).mapNotNull { it.text }.filter { it.isNotBlank() }.distinct().ifEmpty { null }
    } catch (_: NotFoundException) { null }

    private fun one(src: LuminanceSource, hybrid: Boolean): List<String>? = try {
        QRCodeReader().decode(BinaryBitmap(if (hybrid) HybridBinarizer(src) else GlobalHistogramBinarizer(src)), hints).text?.takeIf { it.isNotBlank() }?.let { listOf(it) }
    } catch (_: Exception) { null } // not found, or found but damaged: the next picture may do

    /** Corner marks that were seen, though the code wasn't read: how far apart, as a share of the picture. */
    private fun span(w: Int, h: Int): Float? {
        if (corners.size < 2) return null
        val size = max(corners.maxOf { it.x } - corners.minOf { it.x }, corners.maxOf { it.y } - corners.minOf { it.y })
        return if (size < 12) null else size / minOf(w, h)
    }

    /** The middle half of [src], twice as large, smoothed. */
    private class Enlarged(src: LuminanceSource) : LuminanceSource(src.width / 2 * 2, src.height / 2 * 2) {
        private val m = ByteArray(width * height)

        init {
            val w = width; val x0 = src.width / 4; val y0 = src.height / 4
            var a = src.getRow(y0, null).copyOf(); var b = ByteArray(a.size)
            for (y in 0 until height / 2) {
                src.getRow(minOf(y0 + y + 1, src.height - 1), b)
                for (x in 0 until w / 2) {
                    val x1 = minOf(x0 + x + 1, src.width - 1)
                    val p = a[x0 + x].toInt() and 0xFF; val q = a[x1].toInt() and 0xFF; val r = b[x0 + x].toInt() and 0xFF; val s = b[x1].toInt() and 0xFF
                    val o = 2 * y * w + 2 * x
                    m[o] = p.toByte(); m[o + 1] = ((p + q) / 2).toByte(); m[o + w] = ((p + r) / 2).toByte(); m[o + w + 1] = ((p + q + r + s) / 4).toByte()
                }
                val t = a; a = b; b = t
            }
        }

        override fun getRow(y: Int, row: ByteArray?): ByteArray = (if (row != null && row.size >= width) row else ByteArray(width)).also { m.copyInto(it, 0, y * width, (y + 1) * width) }
        override fun getMatrix(): ByteArray = m
    }

    /** [src] at 72 % of its width ([across]) or height. */
    private class Squeezed(private val src: LuminanceSource, private val across: Boolean) :
        LuminanceSource(if (across) (src.width * K).toInt() else src.width, if (across) src.height else (src.height * K).toInt()) {
        private var line = ByteArray(0)
        private val at = IntArray(width) { if (across) (it / K).toInt().coerceAtMost(src.width - 1) else it }

        override fun getRow(y: Int, row: ByteArray?): ByteArray {
            line = src.getRow(if (across) y else (y / K).toInt().coerceAtMost(src.height - 1), line)
            val out = if (row != null && row.size >= width) row else ByteArray(width)
            for (x in 0 until width) out[x] = line[at[x]]
            return out
        }

        override fun getMatrix(): ByteArray = ByteArray(width * height).also { m -> for (y in 0 until height) getRow(y, null).copyInto(m, y * width) }
        private companion object { const val K = 0.72f }
    }
}
