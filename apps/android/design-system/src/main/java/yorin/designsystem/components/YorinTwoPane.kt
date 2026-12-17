package yorin.designsystem.components

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.focusGroup
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.focusRestorer
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.unit.dp
import yorin.designsystem.theme.LocalDeviceCapabilities

@Composable
fun YorinTwoPane(
    showDetail: Boolean,
    list: @Composable () -> Unit,
    modifier: Modifier = Modifier,
    detail: @Composable () -> Unit,
) {
    val tv = LocalDeviceCapabilities.current.isDpad
    BoxWithConstraints(modifier.fillMaxSize()) {
        if (!tv && maxWidth < 720.dp) {
            if (showDetail) detail() else list()
        } else {
            val master = remember { FocusRequester() }
            var inDetail by remember { mutableStateOf(false) }
            BackHandler(enabled = tv && inDetail) { master.requestFocus() }
            Row(Modifier.fillMaxSize(), horizontalArrangement = Arrangement.spacedBy(24.dp)) {
                Box(
                    Modifier.weight(0.4f).fillMaxHeight()
                        .focusRequester(master).focusRestorer().focusGroup(),
                ) { list() }
                Box(
                    Modifier.weight(0.6f).fillMaxHeight()
                        .onFocusChanged { inDetail = it.hasFocus }.focusRestorer().focusGroup(),
                ) { detail() }
            }
        }
    }
}
