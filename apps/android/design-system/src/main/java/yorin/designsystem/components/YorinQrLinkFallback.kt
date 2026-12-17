package yorin.designsystem.components

import android.graphics.Bitmap
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.unit.dp
import com.google.zxing.BarcodeFormat
import com.google.zxing.EncodeHintType
import com.google.zxing.qrcode.QRCodeWriter
import yorin.designsystem.theme.LocalDeviceCapabilities

internal fun qrBitmap(url: String, pixels: Int): Bitmap {
    val matrix = QRCodeWriter().encode(
        url,
        BarcodeFormat.QR_CODE,
        pixels,
        pixels,
        mapOf(EncodeHintType.CHARACTER_SET to "UTF-8"),
    )
    val data = IntArray(matrix.width * matrix.height) { index ->
        if (matrix[index % matrix.width, index / matrix.width]) {
            android.graphics.Color.BLACK
        } else {
            android.graphics.Color.WHITE
        }
    }
    return Bitmap.createBitmap(data, matrix.width, matrix.height, Bitmap.Config.ARGB_8888)
}

@Composable
fun YorinQrLinkFallback(
    url: String,
    title: String,
    instructions: String,
    closeLabel: String,
    onDismissRequest: () -> Unit,
) {
    if (LocalDeviceCapabilities.current.hasBrowser) {
        val handler = LocalUriHandler.current
        LaunchedEffect(url) {
            handler.openUri(url)
            onDismissRequest()
        }
        return
    }
    YorinDialog(
        onDismissRequest = onDismissRequest,
        title = title,
        confirmButton = { YorinButton(onDismissRequest) { Text(closeLabel) } },
    ) {
        val size = 240.dp
        val pixels = with(LocalDensity.current) { size.roundToPx() }
        Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
            Text(instructions)
            Image(
                bitmap = remember(url, pixels) { qrBitmap(url, pixels).asImageBitmap() },
                contentDescription = null,
                modifier = Modifier.size(size),
                filterQuality = FilterQuality.None,
            )
            Text(url)
        }
    }
}
