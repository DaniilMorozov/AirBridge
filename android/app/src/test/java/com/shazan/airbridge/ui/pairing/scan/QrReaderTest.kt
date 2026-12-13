package com.shazan.airbridge.ui.pairing.scan

import com.google.zxing.BarcodeFormat
import com.google.zxing.EncodeHintType
import com.google.zxing.common.BitMatrix
import com.google.zxing.qrcode.QRCodeWriter
import com.google.zxing.qrcode.decoder.ErrorCorrectionLevel
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Random
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.sin

/** Camera frames drawn in memory: what the scanner has to cope with. */
class QrReaderTest {
    private val pair = "airbridge://pair?v=2&id=7f3c1a52-9b0e-4d7a-8a51-2f6f0c9d1e44&name=Shazan%27s%20MacBook%20Pro&plat=macos&addr=192.168.1.24&port=47632&k=Zm9vYmFyYmF6cXV4MTIzNDU2Nzg5MDEyMzQ1Ng"
    private val web = "http://192.168.1.20:47650/?t=Fl1Wt1Jms4pHSPlcDT43Dg"

    private fun code(text: String, ec: ErrorCorrectionLevel = ErrorCorrectionLevel.M): BitMatrix =
        QRCodeWriter().encode(text, BarcodeFormat.QR_CODE, 0, 0, mapOf(EncodeHintType.MARGIN to 4, EncodeHintType.ERROR_CORRECTION to ec))

    private class Frame(val w: Int = 1280, val h: Int = 720, val stride: Int = 1344, back: Int = 120) {
        val y = ByteArray(stride * h) { back.toByte() }
        /** Draws [m] [size] px wide around (cx, cy), turned by [deg], squeezed by [squash] as when seen from the side. */
        fun draw(m: BitMatrix, cx: Int, cy: Int, size: Int, deg: Double = 0.0, dark: Int = 30, light: Int = 225, squash: Double = 1.0) = apply {
            val a = Math.toRadians(deg); val n = m.width
            for (py in 0 until h) for (px in 0 until w) {
                val dx = (px - cx) / squash; val dy = (py - cy).toDouble()
                val u = floor((dx * cos(a) + dy * sin(a)) / size * n + n / 2.0).toInt(); val v = floor((-dx * sin(a) + dy * cos(a)) / size * n + n / 2.0).toInt()
                if (u in 0 until n && v in 0 until n) y[py * stride + px] = (if (m[u, v]) dark else light).toByte()
            }
        }
        fun blurAndNoise(seed: Long, noise: Int) = apply {
            val r = Random(seed); val src = y.copyOf()
            for (py in 1 until h - 1) for (px in 1 until w - 1) {
                var s = 0
                for (oy in -1..1) for (ox in -1..1) s += src[(py + oy) * stride + px + ox].toInt() and 0xFF
                y[py * stride + px] = (s / 9 + r.nextInt(2 * noise + 1) - noise).coerceIn(0, 255).toByte()
            }
        }
        fun read() = QrReader().read(y, stride, w, h)
    }

    @Test fun aPairingCodeInFrontOfTheCamera() = assertEquals(listOf(pair), Frame().draw(code(pair), 640, 360, 480).read().texts)

    @Test fun atAnyAngle() { for (deg in listOf(17.0, 45.0, 90.0, 180.0, 251.0)) assertEquals("$deg degrees", listOf(pair), Frame().draw(code(pair), 640, 360, 460, deg).read().texts) }

    /** A live camera gets several frames: a slanted code has to be read within two. */
    @Test fun seenFromTheSide() {
        for (q in listOf(0.85, 0.75, 0.65, 1.0 / 0.75)) {
            val f = Frame().draw(code(pair), 640, 360, 460, 6.0, squash = q); val r = QrReader()
            val got = r.read(f.y, f.stride, f.w, f.h).texts.ifEmpty { r.read(f.y, f.stride, f.w, f.h).texts }
            assertEquals("squeezed to $q", listOf(pair), got)
        }
    }

    @Test fun blurredNoisyAndInDimLight() {
        assertEquals(listOf(pair), Frame(back = 60).draw(code(pair), 600, 340, 520, 4.0, dark = 40, light = 130).blurAndNoise(7, 9).read().texts)
    }

    @Test fun lightOnDark() = assertEquals(listOf(web), Frame(back = 10).draw(code(web), 640, 360, 400, dark = 230, light = 15).read().texts)

    @Test fun twoCodesAtOnce() = assertEquals(setOf(pair, web), Frame().draw(code(pair), 330, 360, 480).draw(code(web), 940, 360, 360).read().texts.toSet())

    @Test fun aSmallOneIsStillRead() = assertEquals(listOf(web), Frame().draw(code(web), 900, 200, 130).read().texts)

    @Test fun tooFarAwaySaysSoTheCameraCanZoom() {
        for (px in listOf(110, 125, 140, 155, 170, 190, 210)) { val f = Frame().draw(code(pair), 640, 360, px).blurAndNoise(3, 3).read(); println("$px px: read=${f.texts.size} span=${f.span}") }
        val f = Frame().draw(code(pair), 640, 360, 140).blurAndNoise(3, 3).read()
        assertTrue(f.texts.isEmpty())
        assertNotNull("the corner marks are seen", f.span)
        assertTrue("about its share of the picture: ${f.span}", f.span!! in 0.05f..0.3f)
    }

    @Test fun nothingThere() { val f = Frame().blurAndNoise(5, 40).read(); assertTrue(f.texts.isEmpty()) }

    @Test fun aScreenshot() {
        val m = code(pair); val w = 1080; val h = 2400
        val px = IntArray(w * h) { 0xFF101014.toInt() }
        for (y in 0 until 800) for (x in 0 until 800) px[(y + 700) * w + x + 140] = if (m[x * m.width / 800, y * m.height / 800]) 0xFF000000.toInt() else 0xFFFFFFFF.toInt()
        assertEquals(listOf(pair), QrReader().read(px, w, h).texts)
    }

    @Test fun fastEnoughForALiveCamera() {
        val f = Frame().blurAndNoise(5, 20); val r = QrReader(); repeat(3) { r.read(f.y, f.stride, f.w, f.h) }
        val t = System.nanoTime(); repeat(5) { r.read(f.y, f.stride, f.w, f.h) }
        val ms = (System.nanoTime() - t) / 5_000_000
        println("empty frame: $ms ms"); assertTrue("$ms ms", ms < 150)
    }
}
