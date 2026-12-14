package com.shazan.airbridge.transfer

import android.content.ContentUris
import android.content.Context
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.util.Log
import java.io.File
import kotlinx.coroutines.launch

/** Everything other devices sent to this phone (Downloads/AirBridge Transfers), newest first, for the Files tab. */
object ReceivedList {
    data class Entry(val uri: Uri, val name: String, val mime: String, val size: Long, val at: Long, val from: String?, val file: File? = null)

    private val scope = kotlinx.coroutines.CoroutineScope(kotlinx.coroutines.SupervisorJob() + kotlinx.coroutines.Dispatchers.IO)
    private val _files = kotlinx.coroutines.flow.MutableStateFlow<List<Entry>?>(null)
    /** Kept for as long as the app runs, so the Files tab opens with its list in place. null = not read yet. */
    val files: kotlinx.coroutines.flow.StateFlow<List<Entry>?> = _files
    private var watching = false
    private var reading: kotlinx.coroutines.Job? = null

    /** Reads the list once and from then on only when something in Downloads changed. */
    fun watch(ctx: Context) {
        if (watching) return
        watching = true
        val app = ctx.applicationContext
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) app.contentResolver.registerContentObserver(MediaStore.Downloads.EXTERNAL_CONTENT_URI, true,
            object : android.database.ContentObserver(null) { override fun onChange(selfChange: Boolean) = refresh(app) })
        refresh(app)
    }

    /** Many files arriving at once report one by one: read when they have. */
    fun refresh(ctx: Context) {
        val app = ctx.applicationContext
        reading?.cancel()
        reading = scope.launch {
            if (_files.value != null) kotlinx.coroutines.delay(200)
            _files.value = load(app)
            _files.value?.take(12)?.forEach { thumbnail(app, it) } // what the tab shows first
        }
    }

    private val thumbs = object : android.util.LruCache<Uri, android.graphics.Bitmap>(8 * 1024 * 1024) {
        override fun sizeOf(key: Uri, value: android.graphics.Bitmap) = value.allocationByteCount
    }

    fun readyThumbnail(e: Entry): android.graphics.Bitmap? = thumbs.get(e.uri)

    /** Off the main thread. */
    fun thumbnail(ctx: Context, e: Entry): android.graphics.Bitmap? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q || !(e.mime.startsWith("image/") || e.mime.startsWith("video/"))) return null
        thumbs.get(e.uri)?.let { return it }
        return try { ctx.contentResolver.loadThumbnail(e.uri, android.util.Size(160, 160), null).also { it.prepareToDraw(); thumbs.put(e.uri, it) } } catch (_: Exception) { null }
    }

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
        if (gone) { senders(ctx).edit().remove(e.uri.toString()).apply(); _files.value = _files.value?.filter { it.uri != e.uri } }
        return gone
    }
}
