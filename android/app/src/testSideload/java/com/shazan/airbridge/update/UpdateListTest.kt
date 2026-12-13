package com.shazan.airbridge.update

import org.junit.Assert.*
import org.junit.Test

class UpdateListTest {
    private val list = """{"v":1,"version":"3.10.0","notes":"Faster.","files":{"android":{"url":"https://x/a.apk","size":12,"sha256":"ca978112ca1bbdcafac231b39a23dc4da786eff8147c4e72b9807785afee48bb"}}}"""
    private val key = "MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE72yykE44K1UD8zyx9HfjVfVJF75yAubGA5xAdP4kQ6RUhnDz0Tg0rk6HXjH4HE1Rg06QbSU/KSIbJUoOAyFZvg=="
    private val signature = "MEUCIGan1ad6cPE59xFpLv8Ud22yYU/z8CblNNN0YL/hCLZdAiEAoGfGpTcwQFkU7hm6fyYHMSpUtA7vSb/LOFs8m7hhJG4="

    @Test fun onlyASignedListCounts() {
        assertTrue(UpdateList.genuine(list.toByteArray(), signature, key))
        assertFalse("changed", UpdateList.genuine(list.replace("3.10.0", "3.11.0").toByteArray(), signature, key))
        assertFalse("another key", UpdateList.genuine(list.toByteArray(), signature))
        assertFalse(UpdateList.genuine(list.toByteArray(), "nonsense", key))
        assertFalse(UpdateList.genuine(list.toByteArray(), "", key))
    }

    @Test fun onlyANewerVersionIsOffered() {
        val l = list.toByteArray()
        assertEquals("3.10.0", UpdateList.newer(l, "android", "3.9.4")!!.version)
        assertNull(UpdateList.newer(l, "android", "3.10.0"))
        assertNull("never back", UpdateList.newer(l, "android", "4.0"))
        assertNull("nothing for this system", UpdateList.newer(l, "toaster", "3.0"))
        assertTrue(UpdateList.isNewer("3.5", "3.4.9")); assertFalse(UpdateList.isNewer("3.5", "3.5.0"))
    }
}
