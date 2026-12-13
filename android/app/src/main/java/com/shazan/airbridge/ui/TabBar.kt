package com.shazan.airbridge.ui

import androidx.compose.foundation.layout.Column
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Devices
import androidx.compose.material.icons.filled.Folder
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.outlined.Devices
import androidx.compose.material.icons.outlined.Folder
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import com.shazan.airbridge.R
import com.shazan.airbridge.ui.theme.fitOneLine

private class TabItem(val screen: Screen, val label: Int, val icon: ImageVector, val on: ImageVector)

private val tabs = listOf(
    TabItem(Screen.DEVICES, R.string.devices, Icons.Outlined.Devices, Icons.Filled.Devices),
    TabItem(Screen.FILES, R.string.files, Icons.Outlined.Folder, Icons.Filled.Folder),
    TabItem(Screen.SETTINGS, R.string.settings, Icons.Outlined.Settings, Icons.Filled.Settings),
)

internal fun hasTabs(s: Screen) = tabs.any { it.screen == s }

/** The three places of the app. The chosen one is white and filled, no shape behind it. */
@Composable
internal fun TabBar(current: Screen, onPick: (Screen) -> Unit) = Column {
    HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
    NavigationBar(containerColor = MaterialTheme.colorScheme.background, tonalElevation = 0.dp) {
        for (t in tabs) NavigationBarItem(
            selected = t.screen == current,
            onClick = { if (t.screen != current) onPick(t.screen) },
            icon = { Icon(if (t.screen == current) t.on else t.icon, contentDescription = null) },
            label = { val st = MaterialTheme.typography.labelMedium; Text(stringResource(t.label), style = st, maxLines = 1, autoSize = fitOneLine(st, 9f)) },
            colors = NavigationBarItemDefaults.colors(
                indicatorColor = Color.Transparent,
                selectedIconColor = MaterialTheme.colorScheme.onBackground, selectedTextColor = MaterialTheme.colorScheme.onBackground,
                unselectedIconColor = MaterialTheme.colorScheme.onSurfaceVariant, unselectedTextColor = MaterialTheme.colorScheme.onSurfaceVariant,
            ),
        )
    }
}
