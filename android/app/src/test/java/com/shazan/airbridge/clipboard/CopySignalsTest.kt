package com.shazan.airbridge.clipboard

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class CopySignalsTest {
    @Test fun buttonsThatCopy() {
        for (s in listOf("Copy", "COPY", " Copy ", "Cut", "Copy link", "Copy text", "Copy code", "Copy to clipboard", "Tap to copy", "Link kopieren", "Copier le lien", "कॉपी करें", "লিংক কপি করুন", "లింక్ కాపీ చేయి", "நகலெடு"))
            assertTrue(s, CopySignals.isButton(s))
        assertTrue("the phone's own word", CopySignals.isButton("Copiar", null, listOf("Copiar", "Cortar")))
        for (id in listOf("android:id/copy", "com.app:id/btn_copy", "com.app:id/copyLink", "x:id/action_copy_text", "x:id/ivCopy")) assertTrue(id, CopySignals.isButton(null, id))
    }

    @Test fun buttonsThatDoNot() {
        for (s in listOf("Copyright", "Photocopy shop", "Share", "Paste", "Cutlery", "Shortcut", "Haircut offers", "", "Send a copy of this very long sentence to everyone you know")) assertFalse(s, CopySignals.isButton(s))
        for (id in listOf("x:id/copyright", "x:id/photocopy", "x:id/share", "x:id/shortcut")) assertFalse(id, CopySignals.isButton(null, id))
        assertFalse(CopySignals.isButton(null))
    }

    @Test fun messagesAfterACopy() {
        for (s in listOf("Copied", "Copied to clipboard", "Link copied", "Message copied", "Text copied to clipboard.", "In die Zwischenablage kopiert", "Copié dans le presse-papiers", "क्लिपबोर्ड पर कॉपी किया गया", "কপি করা হয়েছে", "కాపీ చేయబడింది", "ನಕಲಿಸಲಾಗಿದೆ"))
            assertTrue(s, CopySignals.isMessage(s))
        for (s in listOf("Saved", "Message sent", "Photocopied notes uploaded", "", "No internet connection")) assertFalse(s, CopySignals.isMessage(s))
    }
}
