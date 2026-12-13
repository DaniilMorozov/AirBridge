package com.shazan.airbridge.connection

import com.shazan.airbridge.connection.pairing.PairedPeer

/** How devices are listed everywhere: connected ones first, then those on their way, then the rest; by name within each. */
object DeviceOrder {
    private fun rank(s: PeerStatus?) = when (s) {
        PeerStatus.CONNECTED -> 0
        PeerStatus.CONNECTING, PeerStatus.RECONNECTING -> 1
        else -> 2
    }

    fun sort(peers: List<PairedPeer>, status: Map<String, PeerStatus>): List<PairedPeer> =
        peers.sortedWith(compareBy({ rank(status[it.id]) }, { it.name.lowercase() }, { it.id }))

    fun connected(peers: List<PairedPeer>, status: Map<String, PeerStatus>): List<PairedPeer> =
        sort(peers, status).filter { status[it.id] == PeerStatus.CONNECTED }
}
