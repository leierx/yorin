package yorin.designsystem.components

import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.MenuDefaults
import androidx.compose.material3.MenuItemColors
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.unit.DpOffset
import androidx.compose.ui.unit.dp
import yorin.designsystem.theme.LocalDeviceCapabilities

@Composable
fun YorinDropdownMenu(
    expanded: Boolean,
    onDismissRequest: () -> Unit,
    modifier: Modifier = Modifier,
    offset: DpOffset = DpOffset(0.dp, 0.dp),
    shape: Shape = MenuDefaults.shape,
    containerColor: Color = MaterialTheme.colorScheme.surfaceContainer.copy(alpha = 1f),
    content: @Composable ColumnScope.() -> Unit,
) {
    if (LocalDeviceCapabilities.current.isTouch) {
        DropdownMenu(
            expanded = expanded,
            onDismissRequest = onDismissRequest,
            modifier = modifier,
            offset = offset,
            shape = shape,
            containerColor = containerColor,
            content = content,
        )
    } else if (expanded) {
        YorinSheet(onDismissRequest, modifier.verticalScroll(rememberScrollState()), content = content)
    }
}

@Composable
fun YorinDropdownMenuItem(
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    selected: Boolean? = null,
    subtitle: String? = null,
    labelContent: (@Composable () -> Unit)? = null,
    leadingIcon: (@Composable () -> Unit)? = null,
    trailingIcon: (@Composable () -> Unit)? = null,
    colors: MenuItemColors = MenuDefaults.itemColors(),
) {
    val leading: (@Composable () -> Unit)? = leadingIcon ?: selected?.let {
        { RadioButton(selected = it, onClick = null, enabled = enabled) }
    }
    if (LocalDeviceCapabilities.current.isDpad) {
        YorinRow(
            title = label,
            onClick = onClick,
            modifier = modifier,
            subtitle = subtitle,
            enabled = enabled,
            leading = leading,
            trailing = trailingIcon,
        )
    } else {
        DropdownMenuItem(
            text = labelContent ?: { Text(label) },
            onClick = onClick,
            modifier = modifier,
            enabled = enabled,
            leadingIcon = if (labelContent != null) null else leading,
            trailingIcon = trailingIcon,
            colors = colors,
        )
    }
}
