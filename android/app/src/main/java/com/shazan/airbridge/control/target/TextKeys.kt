package com.shazan.airbridge.control.target

import com.shazan.airbridge.control.keyboard.Hid
import com.shazan.airbridge.control.keyboard.Mods

/** A computer's text keys in Android's terms. Pure. */
internal object TextKeys {
    /** The presses that do the same on Android, or null when the key means the same there (or nothing). */
    /** Windows and Linux already use Android's keys, but for Ctrl+Y (redo). */
    fun fromPc(hid: Int, mods: Int): List<Pair<Int, Int>>? =
        if (hid == Hid.Y && mods and (Mods.CTRL or Mods.ALT or Mods.GUI) == Mods.CTRL) listOf(Hid.Z to (Mods.CTRL or Mods.SHIFT)) else null

    fun fromMac(hid: Int, mods: Int): List<Pair<Int, Int>>? {
        val cmd = mods and Mods.GUI != 0; val option = mods and Mods.ALT != 0; val shift = mods and Mods.SHIFT
        if (mods and Mods.CTRL != 0 || cmd == option) return null
        return when (hid) {
            Hid.LEFT -> listOf(if (cmd) Hid.HOME to shift else Hid.LEFT to (Mods.CTRL or shift))
            Hid.RIGHT -> listOf(if (cmd) Hid.END to shift else Hid.RIGHT to (Mods.CTRL or shift))
            Hid.UP -> if (cmd) listOf(Hid.HOME to (Mods.CTRL or shift)) else null
            Hid.DOWN -> if (cmd) listOf(Hid.END to (Mods.CTRL or shift)) else null
            // ⌘⌫: everything before the cursor on this line; ⌥⌫: a word.
            Hid.BACKSPACE -> if (cmd) listOf(Hid.HOME to Mods.SHIFT, Hid.BACKSPACE to 0) else listOf(Hid.BACKSPACE to Mods.CTRL)
            Hid.DELETE -> if (option) listOf(Hid.DELETE to Mods.CTRL) else null
            else -> null
        }
    }
}
