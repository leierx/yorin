package tachiyomi.presentation.core.components

import android.view.WindowManager
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.DialogWindowProvider
import tachiyomi.presentation.core.util.TvSafeHorizontal
import tachiyomi.presentation.core.util.TvSafeVertical
import tachiyomi.presentation.core.util.TvSidePanelColor
import tachiyomi.presentation.core.util.TvSidePanelScrim
import tachiyomi.presentation.core.util.TvSidePanelWidth

/**
 * A dialog in the TV pages' side panel: full height at the right edge, over a scrim that darkens towards it. A size
 * in [modifier] replaces the panel's width.
 */
@Composable
fun TvPanelDialog(
    onDismissRequest: () -> Unit,
    modifier: Modifier = Modifier,
    properties: DialogProperties = DialogProperties(),
    content: @Composable ColumnScope.() -> Unit,
) {
    Dialog(
        onDismissRequest = onDismissRequest,
        properties = DialogProperties(
            dismissOnBackPress = properties.dismissOnBackPress,
            dismissOnClickOutside = properties.dismissOnClickOutside,
            securePolicy = properties.securePolicy,
            usePlatformDefaultWidth = false,
            decorFitsSystemWindows = false,
        ),
    ) {
        val view = LocalView.current
        SideEffect {
            (view.parent as? DialogWindowProvider)?.window?.setSoftInputMode(
                WindowManager.LayoutParams.SOFT_INPUT_STATE_ALWAYS_HIDDEN,
            )
        }
        Box(Modifier.fillMaxSize().background(TvSidePanelScrim), contentAlignment = Alignment.CenterEnd) {
            Column(
                modifier
                    .width(TvSidePanelWidth)
                    .fillMaxHeight()
                    .background(TvSidePanelColor)
                    .padding(start = 28.dp, top = TvSafeVertical, end = TvSafeHorizontal, bottom = TvSafeVertical),
                content = content,
            )
        }
    }
}
