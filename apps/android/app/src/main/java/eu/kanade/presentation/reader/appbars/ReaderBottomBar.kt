package eu.kanade.presentation.reader.appbars

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.layout
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import eu.kanade.presentation.reader.capture.ReaderScreenshotButton
import eu.kanade.tachiyomi.ui.reader.setting.ReaderOrientation
import eu.kanade.tachiyomi.ui.reader.setting.ReadingMode
import mihon.icons.custommaterialsymbols.CustomMaterialSymbols
import mihon.icons.custommaterialsymbols.rounded.CropOff
import mihon.icons.materialsymbols.MaterialSymbols
import mihon.icons.materialsymbols.rounded.Crop
import mihon.icons.materialsymbols.rounded.Settings
import mihon.icons.materialsymbols.roundedfilled.Pause
import mihon.icons.materialsymbols.roundedfilled.PlayArrow
import tachiyomi.i18n.MR
import tachiyomi.presentation.core.i18n.stringResource
import tachiyomi.presentation.core.util.LocalIsTv
import tachiyomi.presentation.core.util.tvRow

@Composable
fun ReaderBottomBar(
    readingMode: ReadingMode,
    onClickReadingMode: () -> Unit,
    orientation: ReaderOrientation,
    onClickOrientation: () -> Unit,
    cropEnabled: Boolean,
    onClickCropBorder: () -> Unit,
    onClickSettings: () -> Unit,
    onLongScreenshot: () -> Unit,
    onStyledScreenshot: () -> Unit,
    onPageAsIs: () -> Unit,
    onMakeCard: (() -> Unit)?,
    autoScrolling: Boolean?,
    onToggleAutoScroll: () -> Unit,
    modifier: Modifier = Modifier,
    showRotationLock: Boolean = true,
    showCrop: Boolean = true,
) {
    Row(
        modifier = modifier
            .pointerInput(Unit) {}
            .tvRow(),
        horizontalArrangement = Arrangement.SpaceEvenly,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        ReaderBarButton(readingMode.icon, stringResource(MR.strings.viewer), onClickReadingMode)

        if (showRotationLock) {
            ReaderBarButton(orientation.icon, stringResource(MR.strings.rotation_type), onClickOrientation)
        }

        if (showCrop) {
            ReaderBarButton(
                icon = if (cropEnabled) MaterialSymbols.Rounded.Crop else CustomMaterialSymbols.Rounded.CropOff,
                label = stringResource(MR.strings.pref_crop_borders),
                onClick = onClickCropBorder,
            )
        }

        if (autoScrolling != null) {
            ReaderBarButton(
                icon = if (autoScrolling) {
                    MaterialSymbols.RoundedFilled.Pause
                } else {
                    MaterialSymbols.RoundedFilled.PlayArrow
                },
                label = stringResource(MR.strings.auto_scroll),
                onClick = onToggleAutoScroll,
            )
        }

        ReaderScreenshotButton(
            onLongScreenshot = onLongScreenshot,
            onStyledScreenshot = onStyledScreenshot,
            onPageAsIs = onPageAsIs,
            onMakeCard = onMakeCard,
        )

        ReaderBarButton(MaterialSymbols.Rounded.Settings, stringResource(MR.strings.action_settings), onClickSettings)
    }
}

/**
 * On TV a fixed-size circle that fills on focus, as the TV pages' buttons do, with its label faded in underneath:
 * remotes have no hover tooltips, and a button that widened for its label pushed the whole bar around.
 */
@Composable
internal fun ReaderBarButton(
    icon: ImageVector,
    label: String,
    onClick: () -> Unit,
    enabled: Boolean = true,
    showLabel: Boolean = true,
    restColor: Color = Color.Transparent,
    iconModifier: Modifier = Modifier,
) {
    if (!LocalIsTv.current) {
        IconButton(onClick = onClick, enabled = enabled) {
            Icon(imageVector = icon, contentDescription = label, modifier = iconModifier)
        }
        return
    }
    var focused by remember { mutableStateOf(false) }
    val progress by animateFloatAsState(if (focused) 1f else 0f, tween(150), label = "readerBarFocus")
    val onSurface = MaterialTheme.colorScheme.onSurface
    Column(horizontalAlignment = Alignment.CenterHorizontally) {
        Box(
            modifier = Modifier
                .graphicsLayer {
                    scaleX = 1f + 0.1f * progress
                    scaleY = scaleX
                }
                .size(48.dp)
                .onFocusChanged { focused = it.isFocused }
                .clip(CircleShape)
                .background(lerp(restColor, onSurface, progress))
                .clickable(
                    enabled = enabled,
                    interactionSource = null,
                    indication = null,
                    role = Role.Button,
                    onClick = onClick,
                ),
            contentAlignment = Alignment.Center,
        ) {
            Icon(
                imageVector = icon,
                contentDescription = label,
                tint = lerp(LocalContentColor.current, MaterialTheme.colorScheme.surface, progress)
                    .copy(alpha = if (enabled) 1f else DISABLED_ALPHA),
                modifier = iconModifier,
            )
        }
        if (showLabel) {
            Text(
                text = label,
                style = MaterialTheme.typography.labelMedium,
                maxLines = 1,
                softWrap = false,
                modifier = Modifier
                    .padding(top = 4.dp)
                    // Takes no width, so a long label never resizes or moves its neighbours.
                    .layout { measurable, constraints ->
                        val placeable = measurable.measure(
                            constraints.copy(minWidth = 0, maxWidth = Constraints.Infinity),
                        )
                        layout(0, placeable.height) { placeable.place(-placeable.width / 2, 0) }
                    }
                    .graphicsLayer { alpha = progress }
                    .clearAndSetSemantics {},
            )
        }
    }
}

private const val DISABLED_ALPHA = 0.38f
