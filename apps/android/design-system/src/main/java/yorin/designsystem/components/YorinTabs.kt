package yorin.designsystem.components

import androidx.compose.foundation.LocalIndication
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import yorin.designsystem.theme.LocalDeviceCapabilities
import yorin.designsystem.theme.YorinFocusTokens

@Composable
fun YorinTabs(
    options: List<String>,
    selectedIndex: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    selectOnFocus: Boolean = true,
) {
    val tv = LocalDeviceCapabilities.current.isDpad
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    val select by rememberUpdatedState(onSelect)
    val swipe = if (!tv && enabled && options.isNotEmpty()) {
        Modifier.pointerInput(options.size, selectedIndex, rtl) {
            var drag = 0f
            detectHorizontalDragGestures(
                onDragStart = { drag = 0f },
                onDragEnd = {
                    if (kotlin.math.abs(drag) >= 32.dp.toPx()) {
                        val next = selectedIndex + if ((drag < 0) != rtl) 1 else -1
                        if (next in options.indices) select(next)
                    }
                },
            ) { _, delta -> drag += delta }
        }
    } else {
        Modifier
    }
    val colors = MaterialTheme.colorScheme
    Row(
        modifier.fillMaxWidth().alpha(if (enabled) 1f else 0.38f)
            .then(swipe).selectableGroup().yorinRow(),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        options.forEachIndexed { index, label ->
            val selected = selectedIndex == index
            var focused by remember { mutableStateOf(false) }
            val source = remember { MutableInteractionSource() }
            val pressed by source.collectIsPressedAsState()
            val fill = when {
                focused -> YorinFocusTokens.FocusFill
                selected -> colors.primary
                else -> colors.surfaceContainerHighest
            }
            Box(
                Modifier.weight(1f).heightIn(min = 48.dp)
                    .clip(YorinControlShape)
                    .background(if (pressed) lerp(fill, colors.primary, 0.24f) else fill)
                    .onFocusChanged {
                        focused = tv && it.isFocused
                        if (focused && enabled && selectOnFocus && !selected) select(index)
                    }
                    .selectable(
                        selected = selected,
                        interactionSource = source,
                        indication = LocalIndication.current,
                        enabled = enabled,
                        role = Role.Tab,
                    ) { select(index) },
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    label,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    style = MaterialTheme.typography.labelLarge,
                    color = when {
                        focused -> YorinFocusTokens.FocusContent
                        selected -> colors.onPrimary
                        else -> colors.onSurface
                    },
                )
            }
        }
    }
}
