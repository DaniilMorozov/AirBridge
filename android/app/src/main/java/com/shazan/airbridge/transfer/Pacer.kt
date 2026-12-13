package com.shazan.airbridge.transfer

/** Whether a hand is at a pointer or keyboard between this phone and another device right now (either way). */
object InputActivity {
    @Volatile private var at = Long.MIN_VALUE / 2
    fun note(type: String?) { if (type != null && (type == "key" || type == "ctl_enter" || type.startsWith("ptr_"))) at = System.nanoTime() / 1_000_000 }
    /** Within the last second and a half. */
    val busy: Boolean get() = System.nanoTime() / 1_000_000 - at < 1_500
}

/**
 * How much of a file may be on its way at once (docs/protocol.md §6.1 "Files give way"). Everything between two devices goes
 * through one connection, so a pointer move waits behind all file data sent before it. While a hand is controlling something
 * only a few milliseconds' worth is let out, worked out from the speed and the delay the acks show; otherwise enough for full
 * speed, but never seconds' worth. Pure; the same on the Mac and Windows. Any thread. Times in seconds.
 */
class Pacer {
    /** The receiver acks as often as asked; older ones only every MiB. */
    @Volatile var fine = false
    private val marks = ArrayDeque<Pair<Long, Double>>()
    private val rates = ArrayDeque<Pair<Double, Double>>()
    private var base = Double.POSITIVE_INFINITY
    private var fromBytes = -1L
    private var fromAt = 0.0

    @Synchronized fun sent(total: Long, now: Double) { marks.addLast(total to now) }

    @Synchronized fun acked(total: Long, now: Double) {
        var last: Double? = null
        while (marks.isNotEmpty() && marks.first().first <= total) last = marks.removeFirst().second
        if (last != null) base = minOf(base, maxOf(0.001, now - last)) // the way there and back with nothing waiting
        if (fromBytes < 0) { fromBytes = total; fromAt = now; return }
        if (now - fromAt < 0.25) return
        rates.addLast(now to (total - fromBytes) / (now - fromAt))
        while (now - rates.first().first > 2) rates.removeFirst()
        fromBytes = total; fromAt = now
    }

    /** The most that may be unacknowledged. */
    @Synchronized fun limit(busy: Boolean): Long {
        val least = if (fine) 2 * ACK_EVERY else 5L shl 19
        if (rates.isEmpty() || base.isInfinite()) return if (busy) maxOf(least, 1L shl 20) else 4L shl 20
        // A hand there: the usual speed, not the best moment's, and next to nothing waiting.
        return if (busy) maxOf(least, (rates.sumOf { it.second } / rates.size * (base + 0.008)).toLong())
        else maxOf(4L shl 20, (rates.maxOf { it.second } * (base + 0.15)).toLong())
    }

    companion object {
        /** Acks this often are asked for in `xfer_offer`. */
        const val ACK_EVERY = 128L * 1024
        /** Smaller pieces while a hand is controlling: one piece is the least a pointer move can wait. */
        const val SMALL_CHUNK = 64 * 1024
    }
}
