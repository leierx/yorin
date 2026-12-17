package yorin.designsystem.components

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.AlertDialogDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ProvideTextStyle
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.unit.dp
import yorin.designsystem.theme.LocalDeviceCapabilities

@Composable
fun YorinDialog(
    onDismissRequest: () -> Unit,
    title: String,
    confirmButton: @Composable () -> Unit,
    modifier: Modifier = Modifier,
    dismissButton: (@Composable () -> Unit)? = null,
    content: @Composable () -> Unit,
) {
    if (LocalDeviceCapabilities.current.isDpad) {
        PanelWindow(onDismissRequest) {
            YorinDialogSurface(onDismissRequest, title, confirmButton, modifier, dismissButton, content)
        }
    } else {
        AlertDialog(
            onDismissRequest = onDismissRequest,
            modifier = modifier,
            title = { Text(title) },
            text = content,
            confirmButton = confirmButton,
            dismissButton = dismissButton,
            containerColor = MaterialTheme.colorScheme.surfaceContainerHigh.copy(alpha = 1f),
        )
    }
}

@Composable
fun YorinDialogSurface(
    onDismissRequest: () -> Unit,
    title: String,
    confirmButton: @Composable () -> Unit,
    modifier: Modifier = Modifier,
    dismissButton: (@Composable () -> Unit)? = null,
    content: @Composable () -> Unit,
) {
    val body: @Composable () -> Unit = {
        Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(20.dp)) {
            Text(title, style = MaterialTheme.typography.headlineSmall)
            ProvideTextStyle(MaterialTheme.typography.bodyLarge, content)
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp, Alignment.End)) {
                dismissButton?.invoke()
                confirmButton()
            }
        }
    }
    ModalLayer(onDismissRequest, Alignment.Center, panel = { Box(modifier) { body() } }) {
        Surface(
            modifier = modifier.padding(horizontal = 24.dp).widthIn(max = 560.dp),
            color = MaterialTheme.colorScheme.surfaceContainerHigh.copy(alpha = 1f),
            shape = AlertDialogDefaults.shape,
        ) {
            Box(Modifier.padding(24.dp)) { body() }
        }
    }
}
