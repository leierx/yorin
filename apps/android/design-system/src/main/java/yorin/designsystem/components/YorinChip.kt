package yorin.designsystem.components

import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.FilterChip
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import yorin.designsystem.theme.LocalDeviceCapabilities

@Composable
fun YorinChip(
    selected: Boolean,
    onClick: () -> Unit,
    label: @Composable () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
) {
    FilterChip(
        selected = selected,
        onClick = onClick,
        label = label,
        modifier = modifier,
        enabled = enabled,
        shape = if (LocalDeviceCapabilities.current.isDpad) YorinControlShape else ButtonDefaults.shape,
    )
}
