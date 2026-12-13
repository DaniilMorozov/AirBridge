package com.shazan.airbridge.clipboard

/**
 * "The user just copied something", from what the screen says: the name of the button that was tapped, or the short
 * message an app or the phone shows afterwards. Needed where Android's own clipboard preview doesn't exist (before
 * Android 13, and phones whose maker left it out). A wrong guess costs one look at an unchanged clipboard; nothing is
 * sent that isn't a new copy. Pure, so it can be tested.
 */
object CopySignals {
    /** Copy and Cut as buttons name them, in the languages AirBridge speaks (the phone's own words are added by [isButton]). */
    private val VERBS = listOf("copy", "cut", "कॉपी", "काटें", "कापा", "কপি", "কাট", "કૉપિ", "કોપી", "કાપો", "ನಕಲಿಸಿ", "ಕಾಪಿ", "ಕತ್ತರಿಸಿ",
        "நகலெடு", "காப்பி", "வெட்டு", "కాపీ", "కత్తిరించు", "kopieren", "ausschneiden", "copier", "couper")

    /** What says it has happened. */
    private val DONE = listOf("copied", "clipboard", "कॉपी", "क्लिपबोर्ड", "কপি", "ক্লিপবোর্ড", "કૉપિ", "કોપી", "ક્લિપબોર્ડ", "ನಕಲಿಸಲ", "ಕಾಪಿ", "ಕ್ಲಿಪ್",
        "நகலெடுக்கப்", "காப்பி", "கிளிப்போர்டு", "కాపీ", "క్లిప్", "kopiert", "zwischenablage", "copié", "presse-papiers")

    /** A tapped button called [label] (or with the id [viewId]) copies: "Copy", "Copy link", "Text kopieren"; not "Copyright". */
    fun isButton(label: CharSequence?, viewId: String? = null, systemWords: List<String> = emptyList()): Boolean {
        if (viewId != null && ID.containsMatchIn(viewId.substringAfter(":id/"))) return true
        val s = label?.toString()?.trim()?.lowercase() ?: return false
        if (s.isEmpty() || s.length > 40) return false
        return (VERBS + systemWords.map { it.trim().lowercase() }).any { it.isNotEmpty() && word(s, it) }
    }

    /** A short message like "Copied", "Link copied to clipboard". */
    fun isMessage(text: CharSequence?): Boolean {
        val s = text?.toString()?.trim()?.lowercase() ?: return false
        return s.isNotEmpty() && s.length <= 120 && DONE.any { word(s, it, openEnd = true) }
    }

    /** `copy`, `btn_copy`, `copyLink`, `action_copy_text`; not `copyright`, `photocopy`. */
    private val ID = Regex("(^|_|[a-z](?=C))(copy|Copy)(_|[A-Z]|$)")

    /** [w] in [s] as a word of its own; with [openEnd] it may go on (Indian scripts add endings to it). */
    private fun word(s: String, w: String, openEnd: Boolean = false): Boolean {
        var i = s.indexOf(w)
        while (i >= 0) {
            val before = i == 0 || !part(s[i - 1]); val e = i + w.length
            val after = e >= s.length || !part(s[e]) || (openEnd && w[0].code > 0x2FF)
            if (before && after) return true
            i = s.indexOf(w, i + 1)
        }
        return false
    }

    /** Letters, digits and the vowel signs of Indian scripts, which are not letters to Java. */
    private fun part(c: Char) = c.isLetterOrDigit() || Character.getType(c).let { it == Character.NON_SPACING_MARK.toInt() || it == Character.COMBINING_SPACING_MARK.toInt() }
}
