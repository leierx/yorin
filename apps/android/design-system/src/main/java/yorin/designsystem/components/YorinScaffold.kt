package yorin.designsystem.components

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.ScaffoldDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import tachiyomi.presentation.core.components.material.LocalTvSideMenu
import yorin.designsystem.theme.LocalDeviceCapabilities
import yorin.designsystem.theme.YorinFocusTokens

@Composable
fun YorinScaffold(
    modifier: Modifier = Modifier,
    title: String? = null,
    topBar: (@Composable () -> Unit)? = null,
    bottomBar: @Composable () -> Unit = {},
    content: @Composable (PaddingValues) -> Unit,
) {
    val tv = LocalDeviceCapabilities.current.isDpad
    val background = MaterialTheme.colorScheme.background
    val safe = if (tv) {
        Modifier.background(background).padding(
            start = if (LocalTvSideMenu.current) 0.dp else YorinFocusTokens.SafeHorizontal,
            end = YorinFocusTokens.SafeHorizontal,
            top = YorinFocusTokens.SafeVertical,
            bottom = YorinFocusTokens.SafeVertical,
        )
    } else {
        Modifier
    }
    Scaffold(
        modifier = modifier.then(safe),
        contentWindowInsets = if (tv) WindowInsets(0) else ScaffoldDefaults.contentWindowInsets,
        topBar = {
            if (topBar != null) {
                topBar()
            } else if (title != null && tv) {
                Text(title, Modifier.padding(bottom = 20.dp), style = MaterialTheme.typography.headlineMedium)
            } else if (title != null) {
                TopAppBar(title = { Text(title) })
            }
        },
        bottomBar = bottomBar,
        content = content,
    )
}
