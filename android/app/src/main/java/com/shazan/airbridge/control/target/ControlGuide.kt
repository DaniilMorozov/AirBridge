package com.shazan.airbridge.control.target

import android.animation.ValueAnimator
import android.app.Activity
import android.content.Context
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.RippleDrawable
import android.content.res.ColorStateList
import android.os.Build
import android.os.Bundle
import android.util.Log
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import com.shazan.airbridge.R

/**
 * "Your phone, from this keyboard": what the keys and the trackpad of a computer do on this phone, as pictures of the keys.
 * Shown by itself once, the first time another device's pointer comes over, where the hand and the eyes are: on the phone. Always there again in Settings. Either keyboard can be looked up from either computer.
 */
object ControlGuide {
    private class Item(val label: Int, val mac: String?, val pc: String?, val hand: Int = 0, val macOnly: Boolean = false)
    private class Section(val title: Int, val items: List<Item>)

    /** Keys: a space joins keys pressed together, "|" = either. A leading "~" = words, not a key. */
    private val sections = listOf(
        Section(R.string.cg_around, listOf(
            Item(R.string.cg_home, "⌘", "Win"),
            Item(R.string.cg_back, "esc", "Esc"),
            Item(R.string.cg_open_apps, "⌫", "Win Tab", R.string.cg_not_typing, macOnly = true),
            Item(R.string.cg_last_app, "⌘ tab", "Alt Tab"),
            Item(R.string.cg_all_apps, "⌘ space", "Win S"),
            Item(R.string.cg_notifs, "right ⌘", "Win N", R.string.cg_shade),
        )),
        Section(R.string.cg_hand, listOf(
            Item(R.string.cg_scroll, null, null, R.string.cg_scroll_how),
            Item(R.string.cg_hold, "H", "H", R.string.cg_hold_how),
            Item(R.string.cg_drag, "D", "D", R.string.cg_drag_how),
            Item(R.string.cg_go_home, null, null, R.string.cg_go_home_how),
        )),
        Section(R.string.cg_sound, listOf(
            Item(R.string.cg_volume, "F11|F12", "Vol −|Vol +"),
            Item(R.string.cg_brightness, "F1|F2", "Win F5|Win F6"),
            Item(R.string.cg_music, "F7|F8|F9", "Win F7|Win F8|Win F9"),
            Item(R.string.cg_dnd, "F6", "Win F10"),
        )),
        Section(R.string.cg_write, listOf(
            Item(R.string.cg_word, "⌥ ⌫", "Ctrl ⌫"),
            Item(R.string.cg_line, "⌘ ⌫", "Shift Home ⌫"),
            Item(R.string.cg_copy, "⌘ C|⌘ V", "Ctrl C|Ctrl V"),
            Item(R.string.cg_undo, "⌘ Z", "Ctrl Z"),
        )),
    )

    private const val PAGE = 0xFF111113.toInt()
    private const val CARD = 0xFF1B1B1F.toInt()
    private const val KEY = 0xFF2E2E34.toInt()
    private const val KEY_EDGE = 0xFF4A4A52.toInt()
    private const val TEXT = 0xFFF4F4F6.toInt()
    private const val MUTED = 0xFFA1A1AA.toInt()

    private fun prefs(c: Context) = c.getSharedPreferences("AirBridgePrefs", Context.MODE_PRIVATE)
    private const val SEEN = "CONTROL_GUIDE_SEEN"
    private const val DECIDED = "CONTROL_GUIDE_DECIDED"

    /** Once, at the first start of a version that has the guide: whoever had devices paired before knows their way around, and an
     *  update is no reason to explain it to them. It stays in Settings. */
    fun decide(c: Context, usedBefore: Boolean) {
        val p = prefs(c)
        if (p.getBoolean(DECIDED, false)) return
        p.edit().putBoolean(DECIDED, true).putBoolean(SEEN, usedBefore || p.contains("CONTROL_GUIDE_PC") || p.contains("CONTROL_GUIDE_MAC"))
            .remove("CONTROL_GUIDE_PC").remove("CONTROL_GUIDE_MAC").apply()
    }

    // ---------------------------------------------------------------- over everything (accessibility overlay)

    private var shown: View? = null
    val visible: Boolean get() = shown != null

    /** The first time another device's pointer is on this phone, whichever device it is: once, it has both keyboards. True = it is
     *  up now, and the pointer has to go on top of it. Main thread. */
    fun showOnce(service: Context, pc: Boolean): Boolean {
        if (shown != null || prefs(service).getBoolean(SEEN, false)) return false
        show(service, pc)
        return shown != null
    }

    fun show(service: Context, pc: Boolean) {
        hide()
        val wm = service.getSystemService(WindowManager::class.java) ?: return
        val root = FrameLayout(service).apply { setBackgroundColor(0xB3000000.toInt()) }
        root.addView(page(service, pc) { done(service) },
            FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT).apply {
                val m = dp(service, 14); setMargins(m, dp(service, 44), m, dp(service, 34))
            })
        val lp = WindowManager.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY, WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT)
        try {
            wm.addView(root, lp)
            shown = root
            if (ValueAnimator.areAnimatorsEnabled()) { root.alpha = 0f; root.animate().alpha(1f).setDuration(180).start() }
        } catch (t: Throwable) { Log.w("AirBridgeGuide", "overlay", t) }
    }

    /** "Got it", from the keyboard. */
    fun done(service: Context) { prefs(service).edit().putBoolean(SEEN, true).apply(); hide() }

    fun hide() {
        val v = shown ?: return
        shown = null
        try { v.context.getSystemService(WindowManager::class.java)?.removeView(v) } catch (_: Throwable) {}
    }

    // ---------------------------------------------------------------- the page

    internal fun page(c: Context, pcFirst: Boolean, done: () -> Unit): View {
        val box = LinearLayout(c).apply {
            orientation = LinearLayout.VERTICAL
            background = round(PAGE, dp(c, 24), KEY)
            clipToOutline = true
        }
        val head = LinearLayout(c).apply { orientation = LinearLayout.VERTICAL; setPadding(dp(c, 20), dp(c, 20), dp(c, 20), dp(c, 12)) }
        head.addView(text(c, c.getString(R.string.cg_title), 20f, TEXT, bold = true))
        head.addView(text(c, c.getString(R.string.cg_intro), 13f, MUTED).apply { setPadding(0, dp(c, 4), 0, dp(c, 14)) })
        val body = LinearLayout(c).apply { orientation = LinearLayout.VERTICAL; setPadding(dp(c, 14), 0, dp(c, 14), dp(c, 14)) }
        val tabs = LinearLayout(c).apply { background = round(CARD, dp(c, 12)); setPadding(dp(c, 3), dp(c, 3), dp(c, 3), dp(c, 3)) }
        fun fill(pc: Boolean) {
            tabs.removeAllViews()
            for (isPc in listOf(false, true)) tabs.addView(text(c, c.getString(if (isPc) R.string.cg_windows else R.string.cg_mac), 13f, if (isPc == pc) PAGE else MUTED, bold = isPc == pc).apply {
                gravity = Gravity.CENTER
                minHeight = dp(c, 40)
                background = if (isPc == pc) round(TEXT, dp(c, 10)) else null
                contentDescription = text
                isSelected = isPc == pc
                setOnClickListener { fill(isPc) }
            }, LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f))
            body.removeAllViews()
            for (s in sections) {
                body.addView(text(c, c.getString(s.title), 12f, MUTED, bold = true).apply { setPadding(dp(c, 6), dp(c, 12), 0, dp(c, 8)) })
                for (pair in s.items.chunked(2)) {
                    val row = LinearLayout(c)
                    for ((i, item) in pair.withIndex()) row.addView(card(c, item, pc), LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.MATCH_PARENT, 1f).apply { if (i == 0) marginEnd = dp(c, 8) })
                    if (pair.size == 1) row.addView(View(c), LinearLayout.LayoutParams(0, 1, 1f))
                    body.addView(row, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { bottomMargin = dp(c, 8) })
                }
            }
        }
        fill(pcFirst)
        head.addView(tabs, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
        box.addView(head)
        box.addView(ScrollView(c).apply { addView(body); isVerticalScrollBarEnabled = false }, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f))
        box.addView(text(c, c.getString(R.string.cg_done), 15f, PAGE, bold = true).apply {
            gravity = Gravity.CENTER
            minHeight = dp(c, 50)
            background = RippleDrawable(ColorStateList.valueOf(0x33000000), round(TEXT, dp(c, 14)), null)
            setOnClickListener { done() }
        }, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { val m = dp(c, 14); setMargins(m, dp(c, 4), m, m) })
        return box
    }

    private fun card(c: Context, item: Item, pc: Boolean): View {
        val v = LinearLayout(c).apply { orientation = LinearLayout.VERTICAL; background = round(CARD, dp(c, 14)); val p = dp(c, 12); setPadding(p, p, p, p) }
        val keys = if (pc) item.pc else item.mac
        if (keys != null) v.addView(keycaps(c, keys))
        v.addView(text(c, c.getString(item.label), 13.5f, TEXT, bold = true).apply { if (keys != null) setPadding(0, dp(c, 9), 0, 0) })
        if (item.hand != 0 && !(pc && item.macOnly)) v.addView(text(c, c.getString(item.hand), 12f, MUTED).apply { setPadding(0, dp(c, 2), 0, 0) })
        return v
    }

    private fun keycaps(c: Context, keys: String): View {
        val row = Flow(c, dp(c, 4))
        for ((i, way) in keys.split("|").withIndex()) {
            if (i > 0) row.addView(text(c, "·", 14f, MUTED).apply { setPadding(dp(c, 2), dp(c, 5), dp(c, 2), 0) })
            val parts = if (way == "right ⌘" || way.startsWith("Vol")) listOf(way) else way.split(" ")
            for (k in parts) row.addView(text(c, k, 13f, TEXT, bold = true).apply {
                gravity = Gravity.CENTER
                minWidth = dp(c, 30); minHeight = dp(c, 30)
                setPadding(dp(c, 8), 0, dp(c, 8), dp(c, 1))
                background = round(KEY, dp(c, 7), KEY_EDGE)
            })
        }
        return row
    }

    /** Keys side by side, on to a new line when there is no room. */
    private class Flow(c: Context, private val gap: Int) : ViewGroup(c) {
        private fun place(width: Int, put: ((View, Int, Int) -> Unit)?): Int {
            var x = 0; var y = 0; var line = 0
            for (i in 0 until childCount) {
                val v = getChildAt(i)
                if (x > 0 && x + v.measuredWidth > width) { x = 0; y += line + gap; line = 0 }
                put?.invoke(v, x, y)
                x += v.measuredWidth + gap; line = maxOf(line, v.measuredHeight)
            }
            return y + line
        }
        override fun onMeasure(w: Int, h: Int) {
            val width = MeasureSpec.getSize(w)
            for (i in 0 until childCount) getChildAt(i).measure(MeasureSpec.makeMeasureSpec(width, MeasureSpec.AT_MOST), MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED))
            setMeasuredDimension(width, place(width, null))
        }
        override fun onLayout(changed: Boolean, l: Int, t: Int, r: Int, b: Int) { place(r - l) { v, x, y -> v.layout(x, y, x + v.measuredWidth, y + v.measuredHeight) } }
    }

    private fun text(c: Context, s: String, sp: Float, color: Int, bold: Boolean = false) = TextView(c).apply {
        text = s; setTextSize(TypedValue.COMPLEX_UNIT_SP, sp); setTextColor(color); includeFontPadding = false
        typeface = if (bold) Typeface.create("sans-serif-medium", Typeface.NORMAL) else Typeface.DEFAULT
    }

    private fun round(fill: Int, radius: Int, edge: Int = 0) = GradientDrawable().apply { setColor(fill); cornerRadius = radius.toFloat(); if (edge != 0) setStroke(2, edge) }
    private fun dp(c: Context, v: Int) = (v * c.resources.displayMetrics.density + 0.5f).toInt()
}

/** The same page from Settings. */
class ControlGuideActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.setBackgroundDrawable(android.graphics.drawable.ColorDrawable(Color.BLACK))
        val root = FrameLayout(this).apply { if (Build.VERSION.SDK_INT >= 20) fitsSystemWindows = true }
        root.addView(ControlGuide.page(this, pcFirst = false) { finish() })
        setContentView(root)
    }
}
