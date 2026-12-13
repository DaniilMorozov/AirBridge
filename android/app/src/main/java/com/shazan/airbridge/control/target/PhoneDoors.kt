package com.shazan.airbridge.control.target

/**
 * Where the edges of this phone lead (docs/protocol.md §8.6 "Passing on"). The phone has no arrangement of its own to set up: every
 * computer says where it sits (`ctl_map`), so devices around a desk form a ring by themselves. Pure.
 */
internal class PhoneDoors {
    /** [start]..[end]: the part of that computer's edge this phone has. */
    class Side(val edge: String, val start: Float, val end: Float)

    /** [to] null = the controller's own screen. [rel]: how far along the edge over there. */
    class Exit(val to: String?, val rel: Float)

    private val sides = java.util.concurrent.ConcurrentHashMap<String, Side>()

    fun set(peer: String, side: Side?) { if (side == null) sides.remove(peer) else sides[peer] = side }

    /**
     * The pointer of [controller] goes out through [edge], which is not the one it came in by, [rel] along it. Null = a wall.
     * [ready]: the connected devices that can be controlled. Several on one edge share it, in equal parts.
     */
    fun at(edge: String, rel: Float, controller: String, passes: Boolean, ready: Set<String>): Exit? {
        val here = sides.filter { (id, s) -> s.edge == edge && (id == controller || passes && id in ready) }.keys.sorted()
        if (here.isEmpty()) return null
        val i = (rel * here.size).toInt().coerceIn(0, here.size - 1)
        val mine = (rel * here.size - i).coerceIn(0f, 1f)
        val id = here[i]; val s = sides.getValue(id)
        // The controller knows which part of its edge this phone has; another device gets the place on its whole edge.
        return if (id == controller) Exit(null, mine) else Exit(id, s.start + mine * (s.end - s.start))
    }
}
