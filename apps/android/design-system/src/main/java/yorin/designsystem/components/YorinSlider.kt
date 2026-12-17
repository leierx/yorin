package yorin.designsystem.components

import androidx.compose.foundation.indication
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderColors
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.rememberSliderState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.key
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import tachiyomi.presentation.core.util.tvSliderKeys
import yorin.designsystem.theme.LocalDeviceCapabilities
import yorin.designsystem.theme.YorinFocusIndication

@Composable
fun YorinSlider(
    value: Float,
    onValueChange: (Float) -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    valueRange: ClosedFloatingPointRange<Float> = 0f..1f,
    steps: Int = 0,
    colors: SliderColors = SliderDefaults.colors(),
    onValueChangeFinished: (() -> Unit)? = null,
) {
    val source = remember { MutableInteractionSource() }
    val focus = if (LocalDeviceCapabilities.current.isDpad) {
        Modifier.tvSliderKeys().indication(source, YorinFocusIndication()).padding(horizontal = 10.dp, vertical = 6.dp)
    } else {
        Modifier
    }
    val state = key(steps, valueRange) {
        rememberSliderState(value = value, steps = steps, trackRange = valueRange)
    }
    state.value = value
    Slider(
        state = state,
        onValueChange = onValueChange,
        modifier = modifier.then(focus),
        enabled = enabled,
        colors = colors,
        onValueChangeFinished = onValueChangeFinished,
        interactionSource = source,
    )
}
