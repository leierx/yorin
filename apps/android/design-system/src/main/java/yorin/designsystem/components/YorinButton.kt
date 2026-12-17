package yorin.designsystem.components

import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.IconButton
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.lerp
import yorin.designsystem.theme.LocalDeviceCapabilities
import yorin.designsystem.theme.YorinFocusTokens

internal val YorinControlShape = RoundedCornerShape(YorinFocusTokens.FocusCornerRadius)

@Composable
fun YorinButton(
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    content: @Composable RowScope.() -> Unit,
) {
    val source = remember { MutableInteractionSource() }
    val pressed by source.collectIsPressedAsState()
    val palette = MaterialTheme.colorScheme
    Button(
        onClick = onClick,
        interactionSource = source,
        colors = ButtonDefaults.buttonColors(
            containerColor = if (pressed) lerp(palette.primary, palette.onPrimary, 0.2f) else palette.primary,
        ),
        modifier = modifier,
        enabled = enabled,
        shape = if (LocalDeviceCapabilities.current.isDpad) YorinControlShape else ButtonDefaults.shape,
        content = content,
    )
}

@Composable
fun YorinOutlinedButton(
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    content: @Composable RowScope.() -> Unit,
) {
    OutlinedButton(
        onClick = onClick,
        modifier = modifier,
        enabled = enabled,
        shape = if (LocalDeviceCapabilities.current.isDpad) YorinControlShape else ButtonDefaults.outlinedShape,
        content = content,
    )
}

@Composable
fun YorinTextButton(
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    content: @Composable RowScope.() -> Unit,
) {
    TextButton(
        onClick = onClick,
        modifier = modifier,
        enabled = enabled,
        shape = if (LocalDeviceCapabilities.current.isDpad) YorinControlShape else ButtonDefaults.textShape,
        content = content,
    )
}

@Composable
fun YorinIconButton(
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    content: @Composable () -> Unit,
) {
    IconButton(
        onClick = onClick,
        modifier = modifier,
        enabled = enabled,
        shape = if (LocalDeviceCapabilities.current.isDpad) YorinControlShape else IconButtonDefaults.standardShape,
        content = content,
    )
}
