package com.shazan.airbridge.control.target

import org.junit.Assert.*
import org.junit.Test

/** The ring: phone, PC, Mac, and round to the phone again. */
class PhoneDoorsTest {
    private fun ring() = PhoneDoors().apply { set("pc", PhoneDoors.Side("right", 0f, 1f)); set("mac", PhoneDoors.Side("left", 0f, 1f)) }
    private val all = setOf("pc", "mac")

    @Test fun clockwiseAndBackAgain() {
        // The Mac's pointer came in by the left edge: the right one leads on to the PC.
        assertEquals("pc", ring().at("right", .4f, "mac", true, all)!!.to)
        // It came through the PC, by the right edge: the left one is the Mac's own screen.
        val home = ring().at("left", .4f, "mac", true, all)!!
        assertNull(home.to); assertEquals(.4f, home.rel, .001f)
        // The PC's own pointer the same way round.
        assertEquals("mac", ring().at("left", .4f, "pc", true, all)!!.to)
        assertNull(ring().at("right", .4f, "pc", true, all)!!.to)
    }

    @Test fun wallsStayWalls() {
        assertNull(ring().at("top", .4f, "mac", true, all))
        assertNull("the PC is off", ring().at("right", .4f, "mac", true, setOf("mac")))
        assertNull("an older app can't pass on", ring().at("right", .4f, "mac", false, all))
        assertNotNull("but it can take its own pointer back", ring().at("left", .4f, "mac", false, all))
        val d = ring(); d.set("pc", null); assertNull(d.at("right", .4f, "mac", true, all))
    }

    @Test fun partsOfAnEdge() {
        val d = PhoneDoors().apply { set("pc", PhoneDoors.Side("right", .5f, 1f)) }
        assertEquals(.75f, d.at("right", .5f, "mac", true, all)!!.rel, .001f)
        d.set("linux", PhoneDoors.Side("right", 0f, 1f))
        assertEquals("linux", d.at("right", .2f, "mac", true, all + "linux")!!.to)
        assertEquals("pc", d.at("right", .8f, "mac", true, all + "linux")!!.to)
    }
}
