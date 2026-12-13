package com.shazan.airbridge.control.target

/**
 * When a pointer that came in through an edge of this phone goes back out of it: after [need] px of pushing against it within
 * half a second, and not in the first moment, when the hand is still coming to rest. Pure.
 */
internal class EdgeLeave(private val need: Float) {
    private var pushed = 0f
    private var lastAt = 0L
    private var enteredAt = Long.MIN_VALUE / 2

    fun entered(now: Long) { pushed = 0f; enteredAt = now }

    /** [beyond] = how far this move would go past the edge; [inward] = it goes away from it. True = leave. */
    fun push(beyond: Float, inward: Boolean, now: Long): Boolean {
        if (now - enteredAt < SETTLE_MS) return false
        if (beyond <= 0f) { if (inward) pushed = 0f; return false }
        if (now - lastAt > PAUSE_MS) pushed = 0f
        lastAt = now
        pushed += beyond
        return pushed >= need
    }

    private companion object { const val SETTLE_MS = 250L; const val PAUSE_MS = 500L }
}
