package eu.kanade.presentation.reader.appbars

import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.Role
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
 * On TV the focused button names itself: a remote has no tooltips, and an icon alone doesn't say what OK does. It
 * turns into a solid pill rather than taking the app's focus ring, which a long label would switch to a row's fill.
 */
@Composable
internal fun ReaderBarButton(icon: ImageVector, label: String, onClick: () -> Unit) {
    if (!LocalIsTv.current) {
        IconButton(onClick = onClick) {
            Icon(imageVector = icon, contentDescription = label)
        }
        return
    }
    var focused by remember { mutableStateOf(false) }
    Row(
        modifier = Modifier
            .onFocusChanged { focused = it.isFocused }
            .clip(CircleShape)
            .background(if (focused) MaterialTheme.colorScheme.onSurface else Color.Transparent)
            .clickable(interactionSource = null, indication = null, role = Role.Button, onClick = onClick)
            .animateContentSize()
            .padding(12.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        CompositionLocalProvider(
            LocalContentColor provides if (focused) MaterialTheme.colorScheme.surface else LocalContentColor.current,
        ) {
            Icon(imageVector = icon, contentDescription = label.takeIf { !focused })
            if (focused) Text(text = label, style = MaterialTheme.typography.labelLarge)
        }
    }
}
