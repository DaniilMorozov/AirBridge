package com.shazan.airbridge.connection

import com.shazan.airbridge.connection.pairing.PairedPeer
import org.junit.Assert.assertEquals
import org.junit.Test

class DeviceOrderTest {
    private fun peer(id: String, name: String) = PairedPeer(id, name, "macos", "lan", null, 0)
    private val all = listOf(peer("l", "airbridge-linux"), peer("i", "My iPhone"), peer("m", "MacBook"), peer("z", "Zed"))

    @Test fun `connected devices come first, then the ones on their way, then by name`() {
        val st = mapOf("l" to PeerStatus.DISCONNECTED, "i" to PeerStatus.OFFLINE, "m" to PeerStatus.CONNECTED, "z" to PeerStatus.RECONNECTING)
        assertEquals(listOf("MacBook", "Zed", "airbridge-linux", "My iPhone"), DeviceOrder.sort(all, st).map { it.name })
    }

    @Test fun `only connected devices are share targets`() {
        assertEquals(listOf("m"), DeviceOrder.connected(all, mapOf("m" to PeerStatus.CONNECTED, "l" to PeerStatus.CONNECTING)).map { it.id })
        assertEquals(emptyList<String>(), DeviceOrder.connected(all, emptyMap()).map { it.id })
    }
}
