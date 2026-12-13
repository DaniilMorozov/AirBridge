package com.shazan.airbridge.transfer

import org.junit.Assert.assertTrue
import org.junit.Test

/** A pretend Wi-Fi link: [rate] bytes a second, [delay] seconds there and back, acks every [ackStep] bytes. */
class PacerTest {
    private fun run(rate: Double, delay: Double, busy: Boolean, fine: Boolean, secs: Double = 8.0): Pair<Double, Double> {
        val p = Pacer().apply { this.fine = fine }
        val step = if (fine) Pacer.ACK_EVERY else 1L shl 20
        val chunk = if (busy) Pacer.SMALL_CHUNK else 512 * 1024
        var sent = 0L; var acked = 0L; var through = 0.0; var t = 0.0; var ackedTo = 0L
        val acks = ArrayDeque<Pair<Double, Long>>(); val waits = ArrayList<Double>()
        val dt = 0.0005
        while (t < secs) {
            while (sent + chunk - acked <= p.limit(busy)) { sent += chunk; p.sent(sent, t) }
            through = minOf(sent.toDouble(), through + rate * dt)
            while (through - ackedTo >= step) { ackedTo += step; acks.addLast(t + delay to ackedTo) }
            while (acks.isNotEmpty() && acks.first().first <= t) { acked = acks.removeFirst().second; p.acked(acked, t) }
            if (t > 2) waits += (sent - through) / rate // what a pointer move sent now waits behind
            t += dt
        }
        waits.sort()
        return waits[waits.size * 95 / 100] * 1000 to through / secs / rate
    }

    @Test fun aPointerHardlyWaitsWhileAFileIsSent() {
        for (rate in listOf(8e6, 20e6, 90e6)) {
            val (wait, used) = run(rate, 0.010, busy = true, fine = true)
            println("%.0f MB/s: waits %.0f ms, %.0f %% of the speed".format(rate / 1e6, wait, used * 100))
            assertTrue("$rate: $wait ms", wait < maxOf(45.0, 600e3 / rate * 1000))
            assertTrue("$rate: $used", used > 0.6)
        }
    }

    @Test fun nobodyThereMeansFullSpeedAndStillNoSecondsOfDelay() {
        for (rate in listOf(20e6, 90e6)) {
            val (wait, used) = run(rate, 0.010, busy = false, fine = true)
            assertTrue("$rate: $used", used > 0.95); assertTrue("$rate: $wait ms", wait < 260)
        }
    }

    @Test fun olderReceiversStillWork() {
        val (wait, used) = run(20e6, 0.010, busy = true, fine = false)
        assertTrue("$wait ms", wait < 160); assertTrue("$used", used > 0.75)
    }
}
