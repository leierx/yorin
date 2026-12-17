package eu.kanade.presentation.components

import android.content.Context
import android.content.Intent
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.unit.dp
import androidx.core.net.toUri
import mihon.feature.transfer.qrBitmap
import tachiyomi.i18n.MR
import tachiyomi.presentation.core.components.material.AlertDialog
import tachiyomi.presentation.core.i18n.stringResource
import tachiyomi.presentation.core.util.tvFocusOnEnter

/**
 * Whether an app here opens [url]. Android TV's framework stubs take web links on TVs without a browser, only to say
 * there's none, so they don't count.
 */
fun Context.canOpenLink(url: String): Boolean {
    val handler = Intent(Intent.ACTION_VIEW, url.toUri()).resolveActivity(packageManager)?.packageName
    return handler != null && handler != TV_FRAMEWORK_STUBS
}

private const val TV_FRAMEWORK_STUBS = "com.android.tv.frameworkpackagestubs"

/** A link this device can't open (a TV without a browser), as a QR code to open it on a phone. */
@Composable
fun LinkQrDialog(url: String, onDismissRequest: () -> Unit) {
    val qr = remember(url) { qrBitmap(url) }
    AlertDialog(
        onDismissRequest = onDismissRequest,
        modifier = Modifier.tvFocusOnEnter(),
        title = { Text(stringResource(MR.strings.tv_link_title)) },
        text = {
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Text(stringResource(MR.strings.tv_link_message))
                Box(
                    Modifier.size(220.dp).clip(RoundedCornerShape(16.dp)).background(Color.White).padding(12.dp),
                ) {
                    Image(
                        qr,
                        contentDescription = null,
                        filterQuality = FilterQuality.None,
                        modifier = Modifier.fillMaxSize(),
                    )
                }
                Text(url, style = MaterialTheme.typography.bodySmall)
            }
        },
        confirmButton = {
            TextButton(onClick = onDismissRequest) { Text(stringResource(MR.strings.action_ok)) }
        },
    )
}
