package eu.kanade.presentation.webview

import android.content.Context
import android.os.SystemClock
import android.view.InputDevice
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.ViewConfiguration
import android.webkit.WebView
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.isSpecified
import androidx.compose.ui.geometry.isUnspecified
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import tachiyomi.i18n.MR
import tachiyomi.presentation.core.i18n.stringResource
import kotlin.math.min

/** A WebView that offers its keys to [onKey] before the page can turn the arrows into its own focus moves. */
internal class TvWebView(context: Context) : WebView(context) {
    var onKey: (KeyEvent) -> Boolean = { false }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean = onKey(event) || super.dispatchKeyEvent(event)
}

/** Shown once per app run: the first TV WebView explains the pointer. */
private var hintShown = false

/**
 * The D-pad pointer that stands in for touch in the WebView on TV. Arrows move it, faster while held, and scroll
 * what is under it once it presses against an edge; OK is a real touch under it (held, a long press), so
 * cross-origin frames such as Cloudflare's checkbox get it too. Up against the top of a page that can't scroll up,
 * or Menu, calls [onLeave].
 */
@Stable
internal class TvWebCursor(private val onLeave: () -> Unit) {
    var position by mutableStateOf(Offset.Unspecified)
        private set
    var hint by mutableStateOf(!hintShown)
        private set
    private var size = IntSize.Zero
    private var pressedAt: Long? = null

    init {
        hintShown = true
    }

    fun onSize(size: IntSize) {
        this.size = size
        position = clamp(if (position.isUnspecified) Offset(size.width / 2f, size.height / 2f) else position)
    }

    fun onKey(view: WebView, event: KeyEvent): Boolean {
        // An on-screen keyboard's own keys (its Enter, arrows over the text) belong to the field being typed in.
        if (event.flags and KeyEvent.FLAG_SOFT_KEYBOARD != 0 || position.isUnspecified) return false
        hint = false
        val down = event.action == KeyEvent.ACTION_DOWN
        when (event.keyCode) {
            KeyEvent.KEYCODE_DPAD_LEFT -> if (down) move(view, -1, 0, event.repeatCount)
            KeyEvent.KEYCODE_DPAD_RIGHT -> if (down) move(view, 1, 0, event.repeatCount)
            KeyEvent.KEYCODE_DPAD_UP -> if (down) move(view, 0, -1, event.repeatCount)
            KeyEvent.KEYCODE_DPAD_DOWN -> if (down) move(view, 0, 1, event.repeatCount)
            KeyEvent.KEYCODE_DPAD_CENTER, KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER -> {
                val pressed = pressedAt
                if (down && event.repeatCount == 0) {
                    val time = SystemClock.uptimeMillis()
                    pressedAt = time
                    dispatch(view, pointerEvent(time, MotionEvent.ACTION_DOWN))
                } else if (!down && pressed != null) {
                    pressedAt = null
                    dispatch(view, pointerEvent(pressed, MotionEvent.ACTION_UP))
                }
            }
            KeyEvent.KEYCODE_MENU -> if (down) onLeave()
            else -> return false
        }
        return true
    }

    private fun move(view: WebView, dx: Int, dy: Int, repeat: Int) {
        val step = STEP_DP * view.resources.displayMetrics.density * min(1f + repeat / 2f, MAX_SPEEDUP)
        val target = position + Offset(dx * step, dy * step)
        position = clamp(target)
        val over = target - position
        if (over == Offset.Zero) return
        if (over.y < 0 && !view.canScrollVertically(-1)) {
            // Holding Up to scroll back to the top stops there; a fresh press then leaves for the toolbar.
            if (repeat == 0) onLeave()
            return
        }
        // A mouse wheel under the pointer, so the box it is over scrolls, not only the page.
        val config = ViewConfiguration.get(view.context)
        val wheel = pointerEvent(SystemClock.uptimeMillis(), MotionEvent.ACTION_SCROLL) {
            it.setAxisValue(MotionEvent.AXIS_HSCROLL, over.x / config.scaledHorizontalScrollFactor)
            it.setAxisValue(MotionEvent.AXIS_VSCROLL, -over.y / config.scaledVerticalScrollFactor)
        }
        view.dispatchGenericMotionEvent(wheel)
        wheel.recycle()
    }

    private fun dispatch(view: WebView, event: MotionEvent) {
        view.dispatchTouchEvent(event)
        event.recycle()
    }

    private fun pointerEvent(
        downTime: Long,
        action: Int,
        wheel: ((MotionEvent.PointerCoords) -> Unit)? = null,
    ): MotionEvent {
        val properties = MotionEvent.PointerProperties().apply {
            toolType = if (wheel != null) MotionEvent.TOOL_TYPE_MOUSE else MotionEvent.TOOL_TYPE_FINGER
        }
        val coords = MotionEvent.PointerCoords().apply {
            x = position.x
            y = position.y
            pressure = 1f
            wheel?.invoke(this)
        }
        return MotionEvent.obtain(
            downTime,
            SystemClock.uptimeMillis(),
            action,
            1,
            arrayOf(properties),
            arrayOf(coords),
            0,
            0,
            1f,
            1f,
            0,
            0,
            if (wheel != null) InputDevice.SOURCE_MOUSE else InputDevice.SOURCE_TOUCHSCREEN,
            0,
        )
    }

    private fun clamp(offset: Offset) = Offset(
        offset.x.coerceIn(0f, (size.width - 1f).coerceAtLeast(0f)),
        offset.y.coerceIn(0f, (size.height - 1f).coerceAtLeast(0f)),
    )

    private companion object {
        const val STEP_DP = 8f
        const val MAX_SPEEDUP = 8f
    }
}

/** Draws [cursor] over the WebView it shares bounds with, and its hint the first time. */
@Composable
internal fun TvWebCursorOverlay(cursor: TvWebCursor, modifier: Modifier = Modifier) {
    val accent = MaterialTheme.colorScheme.primary
    Box(
        modifier
            .onSizeChanged(cursor::onSize)
            .drawWithContent {
                drawContent()
                val at = cursor.position
                if (at.isSpecified) {
                    drawCircle(Color.Black.copy(alpha = 0.4f), 13.dp.toPx(), at)
                    drawCircle(Color.White, 10.dp.toPx(), at, style = Stroke(3.dp.toPx()))
                    drawCircle(accent, 4.dp.toPx(), at)
                }
            },
    ) {
        if (cursor.hint) {
            Surface(
                modifier = Modifier
                    .align(Alignment.BottomCenter)
                    .padding(bottom = 32.dp),
                shape = MaterialTheme.shapes.medium,
                color = MaterialTheme.colorScheme.inverseSurface.copy(alpha = 0.9f),
                contentColor = MaterialTheme.colorScheme.inverseOnSurface,
            ) {
                Text(
                    stringResource(MR.strings.webview_tv_hint),
                    style = MaterialTheme.typography.bodyLarge,
                    modifier = Modifier.padding(horizontal = 20.dp, vertical = 12.dp),
                )
            }
        }
    }
}
