package yorin.designsystem.components

import androidx.compose.foundation.layout.Box
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
@Composable
fun YorinSelect(
    label: String,
    options: List<String>,
    selectedIndex: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
) {
    var expanded by remember { mutableStateOf(false) }
    Box(modifier) {
        YorinRow(
            title = label,
            value = options.getOrNull(selectedIndex),
            enabled = enabled && options.isNotEmpty(),
            onClick = { expanded = true },
        )
        YorinDropdownMenu(expanded && enabled, onDismissRequest = { expanded = false }) {
            options.forEachIndexed { index, option ->
                YorinDropdownMenuItem(
                    label = option,
                    selected = index == selectedIndex,
                    onClick = {
                        expanded = false
                        onSelect(index)
                    },
                )
            }
        }
    }
}
