package yorin.designsystem.components

import android.view.WindowManager
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.BottomSheetDefaults
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.SheetState
import androidx.compose.material3.Surface
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.input.InputMode
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalInputModeManager
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.DialogWindowProvider
import yorin.designsystem.theme.LocalDeviceCapabilities
import yorin.designsystem.theme.YorinFocusTokens

@Composable
fun YorinSheet(
    onDismissRequest: () -> Unit,
    modifier: Modifier = Modifier,
    sheetState: SheetState = rememberModalBottomSheetState(),
    shape: Shape = BottomSheetDefaults.ExpandedShape,
    containerColor: Color = MaterialTheme.colorScheme.surfaceContainerLow.copy(alpha = 1f),
    contentColor: Color = MaterialTheme.colorScheme.onSurface,
    dragHandle: (@Composable () -> Unit)? = { BottomSheetDefaults.DragHandle() },
    contentWindowInsets: @Composable () -> WindowInsets = { BottomSheetDefaults.windowInsets },
    content: @Composable ColumnScope.() -> Unit,
) {
    if (LocalDeviceCapabilities.current.isDpad) {
        PanelWindow(onDismissRequest) { YorinSheetSurface(onDismissRequest, modifier, content) }
    } else {
        ModalBottomSheet(
            onDismissRequest = onDismissRequest,
            modifier = modifier,
            sheetState = sheetState,
            shape = shape,
            containerColor = containerColor,
            contentColor = contentColor,
            scrimColor = YorinFocusTokens.DialogScrimColor,
            dragHandle = dragHandle,
            contentWindowInsets = contentWindowInsets,
            content = content,
        )
    }
}

@Composable
internal fun PanelWindow(onDismissRequest: () -> Unit, content: @Composable () -> Unit) {
    Dialog(
        onDismissRequest = onDismissRequest,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false),
    ) {
        val view = LocalView.current
        SideEffect {
            (view.parent as? DialogWindowProvider)?.window?.setSoftInputMode(
                WindowManager.LayoutParams.SOFT_INPUT_STATE_ALWAYS_HIDDEN,
            )
        }
        content()
    }
}

@Composable
fun YorinSheetSurface(
    onDismissRequest: () -> Unit,
    modifier: Modifier = Modifier,
    content: @Composable ColumnScope.() -> Unit,
) {
    ModalLayer(onDismissRequest, Alignment.BottomCenter, panel = { Column(modifier, content = content) }) {
        Surface(
            modifier = modifier.fillMaxWidth(),
            shape = BottomSheetDefaults.ExpandedShape,
            color = MaterialTheme.colorScheme.surfaceContainerLow.copy(alpha = 1f),
        ) {
            Column {
                BottomSheetDefaults.DragHandle(Modifier.align(Alignment.CenterHorizontally))
                content()
            }
        }
    }
}

@Composable
internal fun ModalLayer(
    onDismissRequest: () -> Unit,
    touchAlignment: Alignment,
    panel: @Composable ColumnScope.() -> Unit,
    touchContent: @Composable () -> Unit,
) {
    val tv = LocalDeviceCapabilities.current.isDpad
    BackHandler(onBack = onDismissRequest)
    Box(Modifier.fillMaxSize(), contentAlignment = if (tv) Alignment.CenterEnd else touchAlignment) {
        val scrim = if (tv) {
            Modifier.background(YorinFocusTokens.SidePanelScrim)
        } else {
            Modifier.background(YorinFocusTokens.DialogScrimColor)
        }
        Box(
            Modifier.matchParentSize().then(scrim).pointerInput(onDismissRequest) {
                detectTapGestures { onDismissRequest() }
            },
        )
        if (tv) {
            val mode = LocalInputModeManager.current
            LaunchedEffect(mode) { mode.requestInputMode(InputMode.Keyboard) }
            Column(
                Modifier.width(YorinFocusTokens.SidePanelWidth).fillMaxHeight()
                    .background(YorinFocusTokens.TvBackgroundColor)
                    .background(YorinFocusTokens.SidePanelColor)
                    .pointerInput(Unit) { detectTapGestures {} }
                    .focusProperties { onExit = { cancelFocusChange() } }
                    .yorinFocusOnEnter()
                    .padding(
                        start = 28.dp,
                        top = YorinFocusTokens.SafeVertical,
                        end = YorinFocusTokens.SafeHorizontal,
                        bottom = YorinFocusTokens.SafeVertical,
                    ),
            ) {
                CompositionLocalProvider(LocalContentColor provides MaterialTheme.colorScheme.onSurface) {
                    panel()
                }
            }
        } else {
            touchContent()
        }
    }
}
