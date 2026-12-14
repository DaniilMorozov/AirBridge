package com.shazan.airbridge.control.target

/** Where a one-key swipe starts and ends: at the cursor, moved only as far as it needs to have room and stay off the edges. */
internal data class SwipePath(val fromX: Float, val toX: Float, val fromY: Float, val toY: Float) {
    companion object {
        private const val SIDE_DP = 40f
        /** Also clear of an app's own bars at the top and bottom: those don't scroll. */
        private const val BAR_DP = 160f

        fun of(dir: String, x: Float, y: Float, w: Float, h: Float, density: Float): SwipePath? {
            val side = minOf(SIDE_DP * density, w / 5); val bar = minOf(BAR_DP * density, h / 4)
            val across = minOf(w * 0.5f, w - 2 * side); val along = minOf(minOf(w, h) * 0.5f, h - 2 * bar)
            val atX = x.coerceIn(side, w - side); val atY = y.coerceIn(bar, h - bar)
            return when (dir) {
                "up" -> maxOf(atY, bar + along).let { SwipePath(atX, atX, it, it - along) }
                "down" -> minOf(atY, h - bar - along).let { SwipePath(atX, atX, it, it + along) }
                "left" -> maxOf(atX, side + across).let { SwipePath(it, it - across, atY, atY) }
                "right" -> minOf(atX, w - side - across).let { SwipePath(it, it + across, atY, atY) }
                else -> null
            }
        }
    }
}
