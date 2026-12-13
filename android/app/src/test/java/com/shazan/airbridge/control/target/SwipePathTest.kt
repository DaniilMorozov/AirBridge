package com.shazan.airbridge.control.target

import org.junit.Assert.*
import org.junit.Test

class SwipePathTest {
    private val screens = listOf(Triple(1080f, 2400f, 2.6f), Triple(2400f, 1080f, 2.6f), Triple(720f, 1600f, 2f), Triple(1600f, 2560f, 2f))

    @Test fun everySwipeHasRoomAndStaysOffTheEdges() {
        for ((w, h, d) in screens) for (x in listOf(0f, w * .5f, w - 1)) for (y in listOf(0f, h * .5f, h - 1)) for (dir in listOf("up", "down", "left", "right")) {
            val p = SwipePath.of(dir, x, y, w, h, d)!!
            val dx = p.toX - p.fromX; val dy = p.toY - p.fromY
            val far = minOf(w, h) * .3f
            when (dir) { "up" -> assertTrue(dy < -far); "down" -> assertTrue(dy > far); "left" -> assertTrue(dx < -far); else -> assertTrue(dx > far) }
            for (v in listOf(p.fromX, p.toX)) assertTrue("$dir $x,$y", v >= minOf(40 * d, w / 5) - 1 && v <= w - minOf(40 * d, w / 5) + 1)
            for (v in listOf(p.fromY, p.toY)) assertTrue("$dir $x,$y", v >= minOf(160 * d, h / 4) - 1 && v <= h - minOf(160 * d, h / 4) + 1)
        }
    }

    @Test fun startsAtTheCursorWhenThereIsRoom() {
        assertEquals(1200f, SwipePath.of("up", 500f, 1200f, 1080f, 2400f, 2.6f)!!.fromY, 0f)
        assertEquals(500f, SwipePath.of("up", 500f, 1200f, 1080f, 2400f, 2.6f)!!.fromX, 0f)
    }
}
