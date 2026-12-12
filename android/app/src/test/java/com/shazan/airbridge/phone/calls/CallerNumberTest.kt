package com.shazan.airbridge.phone.calls

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class CallerNumberTest {
    @Test fun sameNumberIgnoresFormattingAndCountryCode() {
        assertTrue(CallerInfo.sameNumber("+91 98765 43210", "09876543210"))
        assertTrue(CallerInfo.sameNumber("98765-43210", "+919876543210"))
    }

    @Test fun differentNumbersAreDifferent() {
        assertFalse(CallerInfo.sameNumber("+91 98765 43210", "+91 98765 43211"))
        assertFalse(CallerInfo.sameNumber("+91 98765 43210", ""))
    }
}
