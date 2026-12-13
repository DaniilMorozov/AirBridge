package com.shazan.airbridge

import android.content.ClipData
import android.content.ClipboardManager
import android.content.ContentValues
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Color
import android.os.SystemClock
import android.provider.MediaStore
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.shazan.airbridge.connection.ConnectionHub
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

/**
 * A phone that copies its screenshots without saying so (vivo): AirBridge is in the background, the picture is saved, then
 * put on the clipboard. Needs a paired, connected computer with `clip_media` (`v2probe.py host`), which must receive it.
 */
@RunWith(AndroidJUnit4::class)
class ScreenshotCopyDeviceTest {
    private val inst = InstrumentationRegistry.getInstrumentation()
    private val ctx: Context = inst.targetContext

    @Test fun aScreenshotOnTheClipboardGoesToTheComputer() {
        ctx.getSharedPreferences("AirBridgePrefs", Context.MODE_PRIVATE).edit().putBoolean("DEBUG_NO_CLIP_PREVIEW", true).commit()
        ActivityScenario.launch(MainActivity::class.java).use {
            val end = SystemClock.elapsedRealtime() + 40_000
            while (SystemClock.elapsedRealtime() < end && ConnectionHub.readySessions().none { "clip_media" in it.peerCaps }) Thread.sleep(500)
            assertTrue("no connected computer", ConnectionHub.readySessions().any { "clip_media" in it.peerCaps })
            inst.uiAutomation.performGlobalAction(android.accessibilityservice.AccessibilityService.GLOBAL_ACTION_HOME)
            Thread.sleep(3_000)
            val r = ctx.contentResolver
            val uri = r.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, ContentValues().apply {
                put(MediaStore.Images.Media.DISPLAY_NAME, "Screenshot_${System.currentTimeMillis()}.png")
                put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                put(MediaStore.Images.Media.RELATIVE_PATH, "Pictures/Screenshots")
            })!!
            r.openOutputStream(uri)!!.use { Bitmap.createBitmap(300, 600, Bitmap.Config.ARGB_8888).apply { eraseColor(Color.rgb(20, 120, 120)) }.compress(Bitmap.CompressFormat.PNG, 100, it) }
            Thread.sleep(900) // the phone takes a moment
            ctx.getSystemService(ClipboardManager::class.java).setPrimaryClip(ClipData.newUri(r, "screenshot", uri))
            Thread.sleep(8_000)
        }
    }
}
