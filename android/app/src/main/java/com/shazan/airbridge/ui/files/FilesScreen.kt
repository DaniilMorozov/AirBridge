package com.shazan.airbridge.ui.files

import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.database.ContentObserver
import android.graphics.Bitmap
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.text.format.DateUtils
import android.text.format.Formatter
import android.util.Size
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.InsertDriveFile
import androidx.compose.material.icons.outlined.Android
import androidx.compose.material.icons.outlined.AudioFile
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.material.icons.outlined.Description
import androidx.compose.material.icons.outlined.Folder
import androidx.compose.material.icons.outlined.FolderOpen
import androidx.compose.material.icons.outlined.FolderZip
import androidx.compose.material.icons.outlined.Image
import androidx.compose.material.icons.outlined.Movie
import androidx.compose.material.icons.outlined.MoreVert
import androidx.compose.material.icons.outlined.PictureAsPdf
import androidx.compose.material.icons.outlined.Share
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.shazan.airbridge.R
import com.shazan.airbridge.connection.ConnectionHub
import com.shazan.airbridge.transfer.ReceivedFiles
import com.shazan.airbridge.transfer.ReceivedList
import com.shazan.airbridge.ui.common.rememberResumeTick
import com.shazan.airbridge.ui.common.toast
import com.shazan.airbridge.ui.devices.TransferCard
import com.shazan.airbridge.ui.theme.AbCard
import com.shazan.airbridge.ui.theme.AbScaffold
import com.shazan.airbridge.ui.theme.AbTheme
import com.shazan.airbridge.ui.theme.Dimens
import com.shazan.airbridge.ui.theme.EmptyState
import com.shazan.airbridge.ui.theme.LocalBarRoom
import com.shazan.airbridge.ui.theme.SecondaryButton
import com.shazan.airbridge.ui.theme.SectionHeader
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** Transfers going on now and the files this phone received: the same tab as on the iPhone. */
@Composable
internal fun FilesScreen(onBack: () -> Unit) {
    BackHandler(onBack = onBack)
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    val transfers by ConnectionHub.transfers.collectAsState()
    val resumeTick = rememberResumeTick()
    var changed by remember { mutableIntStateOf(0) }
    // null = not read yet, so "nothing here" never flashes up first.
    var files by remember { mutableStateOf<List<ReceivedList.Entry>?>(null) }
    var deleting by remember { mutableStateOf<ReceivedList.Entry?>(null) }

    DisposableEffect(Unit) {
        val o = object : ContentObserver(Handler(Looper.getMainLooper())) { override fun onChange(selfChange: Boolean) { changed++ } }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) ctx.contentResolver.registerContentObserver(MediaStore.Downloads.EXTERNAL_CONTENT_URI, true, o)
        onDispose { ctx.contentResolver.unregisterContentObserver(o) }
    }
    val finished = transfers.values.count { it.received != null }
    LaunchedEffect(changed, finished, resumeTick) {
        if (files != null) kotlinx.coroutines.delay(150) // a transfer of many files reports each one
        files = withContext(Dispatchers.IO) { ReceivedList.load(ctx) }
    }

    deleting?.let { f ->
        AlertDialog(
            onDismissRequest = { deleting = null },
            title = { Text(stringResource(R.string.files_delete_q, f.name), maxLines = 3, overflow = TextOverflow.Ellipsis) },
            text = { Text(stringResource(R.string.files_delete_body)) },
            confirmButton = {
                TextButton(onClick = {
                    deleting = null
                    scope.launch {
                        if (withContext(Dispatchers.IO) { ReceivedList.delete(ctx, f) }) files = files?.filter { it.uri != f.uri }
                        else toast(ctx, ctx.getString(R.string.files_delete_failed))
                    }
                }) { Text(stringResource(R.string.files_delete), color = AbTheme.status.danger) }
            },
            dismissButton = { TextButton(onClick = { deleting = null }) { Text(stringResource(R.string.cancel)) } },
        )
    }

    AbScaffold(title = stringResource(R.string.files)) {
        LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(bottom = LocalBarRoom.current), verticalArrangement = Arrangement.spacedBy(Dimens.sm)) {
            // What has arrived is in the list below.
            val now = transfers.values.filter { it.received == null }.sortedBy { it.key }
            if (now.isNotEmpty()) {
                item { SectionHeader(stringResource(R.string.transfers)) }
                items(now, key = { "xfer:" + it.key }) { TransferCard(it) }
            }
            item { SectionHeader(stringResource(R.string.files_received)) }
            val list = files
            if (list != null && list.isEmpty()) item {
                AbCard { EmptyState(Icons.Outlined.Folder, stringResource(R.string.files_empty), stringResource(R.string.files_empty_sub)) }
            }
            items(list.orEmpty(), key = { it.uri.toString() }) { f ->
                FileRow(f, Modifier.animateItem(), onOpen = { ReceivedFiles(listOf(ReceivedFiles.Item(f.uri, f.mime))).open(ctx) }, onShare = { share(ctx, f) }, onDelete = { deleting = f })
            }
            if (list != null) item {
                SecondaryButton(stringResource(R.string.files_open_folder), icon = Icons.Outlined.FolderOpen, modifier = Modifier.padding(top = Dimens.sm), onClick = { openFolder(ctx) })
            }
            item { Spacer(Modifier.height(Dimens.md)) }
        }
    }
}

@Composable
private fun FileRow(f: ReceivedList.Entry, modifier: Modifier, onOpen: () -> Unit, onShare: () -> Unit, onDelete: () -> Unit) {
    val ctx = LocalContext.current
    var menu by remember { mutableStateOf(false) }
    val details = remember(f) {
        // Today the time, before that the day.
        val on = DateUtils.formatDateTime(ctx, f.at, if (DateUtils.isToday(f.at)) DateUtils.FORMAT_SHOW_TIME else DateUtils.FORMAT_SHOW_DATE or DateUtils.FORMAT_ABBREV_MONTH)
        listOfNotNull(f.from?.let { ctx.getString(R.string.files_from, it) }, Formatter.formatShortFileSize(ctx, f.size), on).joinToString(" · ")
    }
    AbCard(modifier, onClick = onOpen) {
        Row(Modifier.heightIn(min = 68.dp).padding(start = Dimens.md, top = Dimens.sm, bottom = Dimens.sm, end = Dimens.xs), verticalAlignment = Alignment.CenterVertically) {
            Preview(f)
            Spacer(Modifier.width(Dimens.md))
            Column(Modifier.weight(1f)) {
                Text(f.name, style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurface, maxLines = 1, overflow = TextOverflow.MiddleEllipsis)
                Text(details, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 2, overflow = TextOverflow.Ellipsis)
            }
            Box {
                IconButton(onClick = { menu = true }) { Icon(Icons.Outlined.MoreVert, contentDescription = stringResource(R.string.files_more, f.name), tint = MaterialTheme.colorScheme.onSurfaceVariant) }
                DropdownMenu(menu, onDismissRequest = { menu = false }) {
                    DropdownMenuItem(text = { Text(stringResource(R.string.files_share)) }, leadingIcon = { Icon(Icons.Outlined.Share, null) }, onClick = { menu = false; onShare() })
                    DropdownMenuItem(text = { Text(stringResource(R.string.files_delete), color = AbTheme.status.danger) },
                        leadingIcon = { Icon(Icons.Outlined.Delete, null, tint = AbTheme.status.danger) }, onClick = { menu = false; onDelete() })
                }
            }
        }
    }
}

/** A small picture of photos and videos, a plain symbol for everything else. */
@Composable
private fun Preview(f: ReceivedList.Entry) {
    val ctx = LocalContext.current
    val picture by produceState<Bitmap?>(null, f.uri, f.size) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && (f.mime.startsWith("image/") || f.mime.startsWith("video/")))
            value = withContext(Dispatchers.IO) { try { ctx.contentResolver.loadThumbnail(f.uri, Size(192, 192), null) } catch (_: Exception) { null } }
    }
    Box(Modifier.size(Dimens.avatar).clip(MaterialTheme.shapes.medium).background(MaterialTheme.colorScheme.surfaceVariant), contentAlignment = Alignment.Center) {
        val p = picture
        if (p != null) Image(p.asImageBitmap(), contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
        else Icon(symbol(f), contentDescription = null, tint = MaterialTheme.colorScheme.onSurface, modifier = Modifier.size(Dimens.iconMd))
    }
}

private fun symbol(f: ReceivedList.Entry): ImageVector = when {
    f.mime.startsWith("image/") -> Icons.Outlined.Image
    f.mime.startsWith("video/") -> Icons.Outlined.Movie
    f.mime.startsWith("audio/") -> Icons.Outlined.AudioFile
    f.mime == "application/pdf" -> Icons.Outlined.PictureAsPdf
    f.mime == "application/vnd.android.package-archive" -> Icons.Outlined.Android
    f.name.substringAfterLast('.', "").lowercase() in setOf("zip", "rar", "7z", "gz", "tar") -> Icons.Outlined.FolderZip
    f.mime.startsWith("text/") || "document" in f.mime || "msword" in f.mime -> Icons.Outlined.Description
    else -> Icons.AutoMirrored.Outlined.InsertDriveFile
}

private fun share(ctx: Context, f: ReceivedList.Entry) {
    val send = Intent(Intent.ACTION_SEND).setType(f.mime).putExtra(Intent.EXTRA_STREAM, f.uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    send.clipData = ClipData.newRawUri(f.name, f.uri)
    try { ctx.startActivity(Intent.createChooser(send, null)) } catch (_: ActivityNotFoundException) { toast(ctx, ctx.getString(R.string.not_available)) }
}

private fun openFolder(ctx: Context) = ReceivedFiles(emptyList()).open(ctx)
