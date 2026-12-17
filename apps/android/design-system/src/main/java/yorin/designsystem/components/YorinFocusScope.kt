package yorin.designsystem.components

import androidx.compose.foundation.focusGroup
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import tachiyomi.presentation.core.util.LocalTvFocusMemory
import tachiyomi.presentation.core.util.TvFocusMemory
import tachiyomi.presentation.core.util.rememberTvFocusMemory
import tachiyomi.presentation.core.util.tvFocusKey
import tachiyomi.presentation.core.util.tvFocusOnEnter
import tachiyomi.presentation.core.util.tvFreshPress
import tachiyomi.presentation.core.util.tvRow
import yorin.core.capabilities.InputProfile
import yorin.designsystem.theme.LocalInputProfile

typealias YorinFocusMemory = TvFocusMemory

val LocalYorinFocusMemory = LocalTvFocusMemory

@Composable
fun rememberYorinFocusMemory(): YorinFocusMemory = rememberTvFocusMemory()

@Composable
fun Modifier.yorinFocusKey(key: String): Modifier = tvFocusKey(key)

@Composable
fun Modifier.yorinFocusOnEnter(enabled: Boolean = true): Modifier = tvFocusOnEnter(enabled)

@Composable
fun Modifier.yorinFreshPress(key: Any? = Unit): Modifier = tvFreshPress(key)

@Composable
fun Modifier.yorinRow(): Modifier = tvRow()

@Composable
fun YorinFocusScope(
    modifier: Modifier = Modifier,
    memory: YorinFocusMemory = rememberYorinFocusMemory(),
    content: @Composable () -> Unit,
) {
    if (LocalInputProfile.current == InputProfile.TOUCH) {
        Box(modifier) { content() }
        return
    }
    val group = remember { FocusRequester() }
    LaunchedEffect(memory) {
        if (memory.last == null || !memory.restore()) group.requestFocus()
    }
    CompositionLocalProvider(LocalYorinFocusMemory provides memory) {
        Box(modifier.yorinFreshPress(memory).focusRequester(group).focusGroup()) { content() }
    }
}

@Composable
fun YorinScreenContainer(
    modifier: Modifier = Modifier,
    title: String? = null,
    memory: YorinFocusMemory = rememberYorinFocusMemory(),
    content: @Composable () -> Unit,
) {
    YorinScaffold(modifier, title) { padding ->
        YorinFocusScope(Modifier.fillMaxSize().padding(padding).consumeWindowInsets(padding), memory, content)
    }
}
