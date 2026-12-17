package yorin.designsystem.components

import androidx.compose.foundation.clickable
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import tachiyomi.presentation.core.components.GroupedRow
import yorin.designsystem.theme.LocalDeviceCapabilities

@Composable
fun YorinRow(
    title: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    subtitle: String? = null,
    value: String? = null,
    enabled: Boolean = true,
    focusKey: String = title,
    leading: (@Composable () -> Unit)? = null,
    trailing: (@Composable () -> Unit)? = null,
) {
    val focus = if (enabled && LocalDeviceCapabilities.current.isDpad) Modifier.yorinFocusKey(focusKey) else Modifier
    GroupedRow(
        title = title,
        subtitle = subtitle,
        value = value,
        leading = leading,
        trailing = trailing,
        modifier = modifier.then(focus)
            .alpha(if (enabled) 1f else 0.38f)
            .clip(YorinControlShape)
            .clickable(enabled = enabled, onClick = onClick),
    )
}
