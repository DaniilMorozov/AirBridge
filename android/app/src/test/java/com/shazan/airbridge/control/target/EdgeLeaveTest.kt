package com.shazan.airbridge.control.target

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class EdgeLeaveTest {
    private val e = EdgeLeave(108f)

    @Test fun theRecoilOfThePushDoesNotThrowItOut() {
        e.entered(0)
        for (t in 0L..240L step 8) assertFalse(e.push(30f, false, t))
        assertFalse("a small drift afterwards", e.push(40f, false, 300))
    }

    @Test fun aDeliberatePushLeadsBack() {
        e.entered(0)
        var out = false
        for (t in 400L..480L step 8) out = out || e.push(16f, false, t)
        assertTrue(out)
    }

    @Test fun restingAtTheEdgeStays() {
        e.entered(0)
        for (t in 1_000L..20_000L step 700) assertFalse(e.push(60f, false, t))
        assertFalse(e.push(70f, false, 30_000)); assertFalse("moved away in between", e.push(0f, true, 30_020)); assertFalse(e.push(70f, false, 30_040))
    }
}
