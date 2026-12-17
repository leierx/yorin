package yorin.shell.tv

import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import tachiyomi.presentation.core.util.TvSafeHorizontal
import tachiyomi.presentation.core.util.TvSafeVertical
import yorin.designsystem.components.YorinFocusScope

@Composable
fun DpadPlayerHudContainer(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    DpadHudContainer(modifier, content)
}

@Composable
fun DpadReaderHudContainer(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    DpadHudContainer(modifier, content)
}

@Composable
private fun DpadHudContainer(modifier: Modifier, content: @Composable () -> Unit) {
    YorinFocusScope(
        modifier = modifier.fillMaxSize().padding(horizontal = TvSafeHorizontal, vertical = TvSafeVertical),
        content = content,
    )
}
