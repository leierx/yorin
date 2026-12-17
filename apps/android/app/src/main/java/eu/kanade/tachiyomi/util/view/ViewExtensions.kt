@file:Suppress("NOTHING_TO_INLINE")

package eu.kanade.tachiyomi.util.view

import android.content.res.Resources
import android.graphics.Rect
import android.view.View
import android.widget.EditText
import androidx.activity.ComponentActivity
import androidx.activity.compose.LocalOnBackPressedDispatcherOwner
import androidx.activity.compose.setContent
import androidx.compose.foundation.LocalIndication
import androidx.compose.foundation.layout.Box
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.LocalRippleConfiguration
import androidx.compose.material3.LocalRippleThemeConfiguration
import androidx.compose.material3.LocalTextStyle
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.RippleConfiguration
import androidx.compose.material3.RippleDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionContext
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.platform.ComposeView
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.platform.UriHandler
import androidx.compose.ui.platform.ViewCompositionStrategy
import androidx.compose.ui.unit.dp
import androidx.core.view.inputmethod.EditorInfoCompat
import dev.zacsweers.metrox.viewmodel.LocalMetroViewModelFactory
import eu.kanade.domain.base.BasePreferences
import eu.kanade.presentation.components.LinkQrDialog
import eu.kanade.presentation.components.canOpenLink
import eu.kanade.presentation.more.settings.LocalPreferenceMinHeight
import eu.kanade.presentation.theme.TachiyomiTheme
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.launchIn
import kotlinx.coroutines.flow.onEach
import mihon.app.di.appGraph
import tachiyomi.presentation.core.util.LocalIsTv
import tachiyomi.presentation.core.util.TvFocusIndication
import tachiyomi.presentation.core.util.isTelevision

inline fun ComponentActivity.setComposeContent(
    parent: CompositionContext? = null,
    crossinline content: @Composable () -> Unit,
) {
    setContent(parent) {
        TachiyomiTheme {
            CompositionLocalProvider(
                LocalTextStyle provides MaterialTheme.typography.bodySmall,
                LocalContentColor provides MaterialTheme.colorScheme.onBackground,
                LocalMetroViewModelFactory provides appGraph.viewModelFactory,
            ) {
                TvLocals(isTelevision()) { content() }
            }
        }
    }
}

/**
 * On TV: [LocalIsTv], a focus indication on every clickable, a stronger focus layer on Material components and
 * taller settings rows for the 10-foot UI. Links a TV can't open (most have no browser) show as a QR code for a phone.
 */
@Composable
fun TvLocals(isTv: Boolean, content: @Composable () -> Unit) {
    if (!isTv) {
        content()
        return
    }
    var unopened by remember { mutableStateOf<String?>(null) }
    val context = LocalContext.current
    val system = LocalUriHandler.current
    val uriHandler = remember(context, system) {
        object : UriHandler {
            override fun openUri(uri: String) {
                if (!context.canOpenLink(uri)) {
                    unopened = uri
                    return
                }
                try {
                    system.openUri(uri)
                } catch (_: IllegalArgumentException) {
                    unopened = uri
                }
            }
        }
    }
    CompositionLocalProvider(
        LocalIsTv provides true,
        LocalUriHandler provides uriHandler,
        LocalIndication provides TvFocusIndication(),
        // Focus shows in white, as on the TV pages: a ring round buttons and chips. The accent is for what is selected.
        LocalRippleThemeConfiguration provides RippleDefaults.InsetFocusRingThemeConfiguration,
        LocalRippleConfiguration provides RippleConfiguration(
            focus = RippleConfiguration.Focus.InsetRing(outerStrokeColor = Color.White, innerStrokeColor = Color.Black),
            color = Color.White,
        ),
        LocalPreferenceMinHeight provides 64.dp,
    ) {
        Box(Modifier.tvBackKey(), propagateMinConstraints = true) { content() }
        unopened?.let { LinkQrDialog(it, onDismissRequest = { unopened = null }) }
    }
}

/**
 * Back that no element takes goes straight back. Compose would first move focus out to the nearest focusable parent
 * (a sheet, a card around a button), which took a press per level of nesting before the screen or menu closed.
 */
@Composable
private fun Modifier.tvBackKey(): Modifier {
    val dispatcher = LocalOnBackPressedDispatcherOwner.current?.onBackPressedDispatcher ?: return this
    var pressed by remember { mutableStateOf(false) }
    return onKeyEvent { event ->
        if (event.key != Key.Back) return@onKeyEvent false
        when (event.type) {
            KeyEventType.KeyDown -> pressed = true
            KeyEventType.KeyUp -> {
                // Only a press that started here and wasn't cancelled, as Activity.onKeyUp has it.
                if (pressed && !event.nativeKeyEvent.isCanceled) dispatcher.onBackPressed()
                pressed = false
            }
        }
        true
    }
}

fun ComposeView.setComposeContent(
    content: @Composable () -> Unit,
) {
    setViewCompositionStrategy(ViewCompositionStrategy.DisposeOnViewTreeLifecycleDestroyed)
    setContent {
        TachiyomiTheme {
            CompositionLocalProvider(
                LocalTextStyle provides MaterialTheme.typography.bodySmall,
                LocalContentColor provides MaterialTheme.colorScheme.onBackground,
            ) {
                TvLocals(context.isTelevision(), content)
            }
        }
    }
}

fun View?.isVisibleOnScreen(): Boolean {
    if (this == null) {
        return false
    }
    if (!this.isShown) {
        return false
    }
    val actualPosition = Rect()
    this.getGlobalVisibleRect(actualPosition)
    val screen =
        Rect(0, 0, Resources.getSystem().displayMetrics.widthPixels, Resources.getSystem().displayMetrics.heightPixels)
    return actualPosition.intersect(screen)
}

/**
 * Sets [EditorInfoCompat.IME_FLAG_NO_PERSONALIZED_LEARNING] in imeOptions while [BasePreferences.incognitoMode] is
 * true. Some IMEs may not respect this flag.
 */
fun EditText.setIncognito(basePreferences: BasePreferences, viewScope: CoroutineScope) {
    basePreferences.incognitoMode.changes()
        .onEach {
            imeOptions = if (it) {
                imeOptions or EditorInfoCompat.IME_FLAG_NO_PERSONALIZED_LEARNING
            } else {
                imeOptions and EditorInfoCompat.IME_FLAG_NO_PERSONALIZED_LEARNING.inv()
            }
        }
        .launchIn(viewScope)
}
