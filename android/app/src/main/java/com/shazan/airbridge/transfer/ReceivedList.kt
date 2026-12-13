package com.shazan.airbridge.transfer

import android.content.ContentUris
import android.content.Context
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.util.Log
import java.io.File

/** Everything other devices sent to this phone (Downloads/AirBridge Transfers), newest first, for the Files tab. */
object ReceivedList {
    data class Entry(val uri: Uri, val name: String, val mime: String, val size: Long, val at: Long, val from: String?, val file: File? = null)

    private const val PREFS = "received_from"
    private const val KEPT = 500

    private fun senders(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    /** Who sent it: Android keeps the file, not where it came from. */
    internal fun note(ctx: Context, uri: Uri, from: String) {
        val p = senders(ctx)
        val e = p.edit()
        if (p.all.size >= KEPT) {
            val there = load(ctx).map { it.uri.toString() }.toSet()
            p.all.keys.filter { it !in there }.forEach { e.remove(it) }
        }
        e.putString(uri.toString(), from).apply()
    }

    /** Off the main thread. */
    fun load(ctx: Context): List<Entry> {
        val from = senders(ctx)
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) fromStore(ctx, from::getString) else fromFolder(ctx, from::getString)
    }

    @androidx.annotation.RequiresApi(Build.VERSION_CODES.Q)
    private fun fromStore(ctx: Context, from: (String, String?) -> String?): List<Entry> {
        val out = ArrayList<Entry>()
        val c = MediaStore.MediaColumns._ID
        try {
            ctx.contentResolver.query(
                MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                arrayOf(c, MediaStore.MediaColumns.DISPLAY_NAME, MediaStore.MediaColumns.MIME_TYPE, MediaStore.MediaColumns.SIZE, MediaStore.MediaColumns.DATE_ADDED),
                "${MediaStore.MediaColumns.RELATIVE_PATH} LIKE ?", arrayOf("${Environment.DIRECTORY_DOWNLOADS}/${Saver.SUBDIR}/%"),
                "${MediaStore.MediaColumns.DATE_ADDED} DESC, $c DESC",
            )?.use { q ->
                while (q.moveToNext()) {
                    val uri = ContentUris.withAppendedId(MediaStore.Downloads.EXTERNAL_CONTENT_URI, q.getLong(0))
                    val name = q.getString(1) ?: continue
                    out += Entry(uri, name, q.getString(2) ?: Saver.mimeFor(name, null), q.getLong(3), q.getLong(4) * 1000, from(uri.toString(), null))
                }
            }
        } catch (e: Exception) { Log.w("AirBridge.Files", "list", e) }
        return out
    }

    private fun fromFolder(ctx: Context, from: (String, String?) -> String?): List<Entry> {
        @Suppress("DEPRECATION")
        val roots = listOfNotNull(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS), ctx.getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS), ctx.filesDir)
        return roots.flatMap { File(it, Saver.SUBDIR).listFiles()?.toList().orEmpty() }.filter { it.isFile }.mapNotNull { f ->
            val uri = try { androidx.core.content.FileProvider.getUriForFile(ctx, "${ctx.packageName}.files", f) } catch (_: Exception) { return@mapNotNull null }
            Entry(uri, f.name, Saver.mimeFor(f.name, null), f.length(), f.lastModified(), from(uri.toString(), null), f)
        }.sortedByDescending { it.at }
    }

    /** Off the main thread. False = it is still there. */
    fun delete(ctx: Context, e: Entry): Boolean {
        val gone = try { e.file?.delete() ?: (ctx.contentResolver.delete(e.uri, null, null) > 0) } catch (x: Exception) { Log.w("AirBridge.Files", "delete", x); false }
        if (gone) senders(ctx).edit().remove(e.uri.toString()).apply()
        return gone
    }
}
