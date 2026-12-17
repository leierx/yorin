package tachiyomi.presentation.core.util

import android.app.UiModeManager
import android.content.Context
import android.content.pm.PackageManager
import android.content.res.Configuration
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.IndicationNodeFactory
import androidx.compose.foundation.LocalIndication
import androidx.compose.foundation.focusGroup
import androidx.compose.foundation.interaction.FocusInteraction
import androidx.compose.foundation.interaction.InteractionSource
import androidx.compose.foundation.interaction.PressInteraction
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshots.Snapshot
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.focus.FocusDirection
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.ContentDrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.node.DelegatableNode
import androidx.compose.ui.node.DrawModifierNode
import androidx.compose.ui.node.invalidateDraw
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** True when the app runs on a TV (leanback, driven by a remote). */
val LocalIsTv = staticCompositionLocalOf { false }

/** The overscan-safe margins of a TV screen. */
val TvSafeHorizontal = 48.dp
val TvSafeVertical = 27.dp

/** The TV side panel that pickers, sheets and dialogs open in, over a scrim that darkens towards it. */
val TvSidePanelWidth = 640.dp
val TvSidePanelColor = Color(0xFF17171D).copy(alpha = 0.97f)
val TvSidePanelScrim = Brush.horizontalGradient(listOf(Color.Transparent, Color.Black.copy(alpha = 0.7f)))

fun Context.isTelevision(): Boolean {
    // Asked through the application: an activity's own UiModeManager reads the activity's display id, which on
    // Android 17 throws before the activity is attached (BaseActivity.attachBaseContext asks this that early).
    val context = applicationContext ?: this
    val uiMode = runCatching { context.getSystemService(UiModeManager::class.java)?.currentModeType }.getOrNull()
    return uiMode == Configuration.UI_MODE_TYPE_TELEVISION ||
        context.packageManager.hasSystemFeature(PackageManager.FEATURE_LEANBACK)
}

/**
 * On TV, moves D-pad focus to the element this is applied to (before its `clickable`) once [enabled]. Keeps at it for
 * a moment: a window that has just opened (a dialog, a sheet) can't take focus on its first frame, and once it gets
 * window focus it hands focus to its first item.
 */
@Composable
fun tvInitialFocus(enabled: Boolean = true): Modifier {
    if (!LocalIsTv.current) return Modifier
    val requester = remember { FocusRequester() }
    var focused by remember { mutableStateOf(false) }
    LaunchedEffect(enabled) {
        if (!enabled) return@LaunchedEffect
        var held = 0
        repeat(20) {
            if (focused) {
                if (++held == 3) return@LaunchedEffect
            } else {
                held = 0
                runCatching { requester.requestFocus() }
            }
            withFrameNanos {}
            delay(50)
        }
    }
    return Modifier
        .onFocusChanged { focused = it.isFocused }
        .focusRequester(requester)
}

/**
 * True for a moment after entering composition, longer than [tvInitialFocus] keeps retrying: a list dialog's selected
 * row takes focus only on opening, not again when it is scrolled out of view and back.
 */
@Composable
fun rememberOpening(): Boolean {
    var opening by remember { mutableStateOf(true) }
    LaunchedEffect(Unit) {
        delay(1_500)
        opening = false
    }
    return opening
}

/**
 * On TV, moves D-pad focus into this container's first focusable child as soon as it has one: for dialogs and
 * sheets, whose new window otherwise opens with nothing focused, so the remote does nothing. Retries while the
 * content is still loading. Pass a menu's `expanded` as [enabled]: its modifier is created with the anchor, so the
 * request has to rerun each time the menu opens.
 */
@Composable
fun Modifier.tvFocusOnEnter(enabled: Boolean = true): Modifier {
    if (!LocalIsTv.current) return this
    val requester = remember { FocusRequester() }
    var focused by remember { mutableStateOf(false) }
    LaunchedEffect(enabled) {
        // Not reset on opening: a popup's window can hand focus to the first item before this starts, and requesting
        // again re-enters the group at its first item, undoing the user's first moves.
        if (!enabled) {
            focused = false
            return@LaunchedEffect
        }
        repeat(20) {
            withFrameNanos {}
            if (focused || runCatching { requester.requestFocus() }.getOrDefault(false)) return@LaunchedEffect
            delay(100)
        }
    }
    return this
        .tvFreshPress(enabled)
        .onFocusChanged { focused = it.hasFocus }
        .focusRequester(requester)
        .focusGroup()
}

/**
 * On TV, drops the rest of an OK press that began before this container appeared: holding OK long-presses a card,
 * whose menu or screen then opens with OK still down, and the release would click whatever took focus there (TV
 * Material's buttons click on any release). A press that starts inside passes, long presses included. A new [key]
 * starts over, for a container that stays composed between openings.
 */
@Composable
fun Modifier.tvFreshPress(key: Any? = Unit): Modifier {
    if (!LocalIsTv.current) return this
    var started by remember(key) { mutableStateOf(false) }
    return onPreviewKeyEvent { event ->
        if (event.key != Key.DirectionCenter && event.key != Key.Enter && event.key != Key.NumPadEnter) {
            return@onPreviewKeyEvent false
        }
        if (event.type == KeyEventType.KeyDown && event.nativeKeyEvent.repeatCount == 0) started = true
        !started
    }
}

/**
 * On TV, Left and Right stay in this row at its ends, as on Google TV: focus search would otherwise drop to whatever
 * lies below or above and to the side. Apply before a lazy row's `focusRestorer`. The TV menu is still reached from a
 * row's start: its page sends Left there itself.
 */
@Composable
fun Modifier.tvRow(): Modifier {
    if (!LocalIsTv.current) return this
    return focusProperties {
        onExit = {
            if (requestedFocusDirection == FocusDirection.Left || requestedFocusDirection == FocusDirection.Right) {
                cancelFocusChange()
            }
        }
    }.focusGroup()
}

/**
 * On TV, Up/Down leave a focused slider instead of changing it: a Material slider takes all four arrows, so the
 * rows below it are otherwise unreachable. Left/Right still adjust it. Apply before the slider's own modifiers.
 */
@Composable
fun Modifier.tvSliderKeys(): Modifier {
    if (!LocalIsTv.current) return this
    val focusManager = LocalFocusManager.current
    return onPreviewKeyEvent { event ->
        val direction = when (event.key) {
            Key.DirectionUp -> FocusDirection.Up
            Key.DirectionDown -> FocusDirection.Down
            else -> return@onPreviewKeyEvent false
        }
        if (event.type == KeyEventType.KeyDown) focusManager.moveFocus(direction)
        true
    }
}

/** MENU on the remote does what a long press does: a long press is hard to find, and many remotes have the key. */
fun Modifier.tvMenuKey(action: (() -> Unit)?): Modifier = if (action == null) {
    this
} else {
    onKeyEvent { event ->
        if (event.key == Key.Menu && event.type == KeyEventType.KeyDown) {
            action()
            true
        } else {
            false
        }
    }
}

/**
 * Where focus returns on a page coming back from a screen it opened: the key of the element last focused ("row/card",
 * "card:…"). Every move writes it, so it's read unobserved: observed, each press would recompose the page and its cards.
 */
class TvFocusMemory(private val saved: MutableState<String?>) {
    val requester = FocusRequester()
    private val view = BringIntoViewRequester()

    var last: String?
        get() = Snapshot.withoutReadObservation { saved.value }
        set(value) {
            saved.value = value
        }

    /** Records focus on the element [key], which takes [requester] when it is the [target]. */
    fun modifier(key: String, target: String?): Modifier = Modifier
        .onFocusChanged { if (it.hasFocus) saved.value = key }
        .then(if (key == target) Modifier.focusRequester(requester).bringIntoViewRequester(view) else Modifier)

    /** Focuses the target; false when it isn't there. */
    suspend fun restore(): Boolean {
        withFrameNanos {}
        if (!runCatching { requester.requestFocus() }.getOrDefault(false)) return false
        // The list loses its scroll while the titles load: focused, the card could sit half off the screen.
        withFrameNanos {}
        view.bringIntoView()
        return true
    }
}

@Composable
fun rememberTvFocusMemory(): TvFocusMemory {
    val saved = rememberSaveable { mutableStateOf<String?>(null) }
    return remember { TvFocusMemory(saved) }
}

/** On TV, the focus memory of the phone screen on show in the TV shell, which its rows record with [tvFocusKey]. */
val LocalTvFocusMemory = staticCompositionLocalOf<TvFocusMemory?> { null }

/** Marks an element of a phone screen shown on TV, so that Back to the screen focuses it again. */
@Composable
fun Modifier.tvFocusKey(key: String): Modifier {
    val memory = LocalTvFocusMemory.current ?: return this
    return this then memory.modifier(key, memory.last)
}

/**
 * The app-wide indication on TV, in the TV pages' white (accent marks what is selected, never where focus is): while
 * an element that uses `LocalIndication` holds D-pad focus, a list row gets a light fill and a card or button grows
 * slightly inside a white ring, so the remote's position shows without per-screen code.
 */
data class TvFocusIndication(
    /** Fills every focused element, buttons included, and never draws the ring (the player, over video). */
    val fillOnly: Boolean = false,
) : IndicationNodeFactory {
    override fun create(interactionSource: InteractionSource): DelegatableNode =
        TvFocusNode(interactionSource, fillOnly)
}

private class TvFocusNode(
    private val interactionSource: InteractionSource,
    private val fillOnly: Boolean,
) : Modifier.Node(), DrawModifierNode {

    private val focus = Animatable(0f)
    private var pressed = false

    override fun onAttach() {
        coroutineScope.launch {
            var focused = 0
            var presses = 0
            interactionSource.interactions.collect { interaction ->
                when (interaction) {
                    is FocusInteraction.Focus -> focused++
                    is FocusInteraction.Unfocus -> focused--
                    is PressInteraction.Press -> presses++
                    is PressInteraction.Release, is PressInteraction.Cancel -> presses--
                }
                pressed = presses > 0
                invalidateDraw()
                launch { focus.animateTo(if (focused > 0) 1f else 0f, tween(120)) }
            }
        }
    }

    override fun ContentDrawScope.draw() {
        val progress = focus.value
        if (progress == 0f) {
            drawContent()
            if (pressed) drawRect(Color.White.copy(alpha = 0.12f))
            return
        }
        val radius = CornerRadius(12.dp.toPx())
        if (fillOnly || size.width > size.height * ROW_RATIO) {
            // A list row: a fill behind it, with no ring for the list to clip. Rows that can turn their text dark
            // paint a solid fill over it ([TvRowFocus]).
            drawRoundRect(
                Color.White.copy(alpha = (if (pressed) 0.26f else 0.18f) * progress),
                cornerRadius = radius,
            )
            drawContent()
            return
        }
        // A fixed few dp of growth: 5 % on a cover, less on a wide card.
        val grow = (12.dp.toPx() / maxOf(size.width, size.height)).coerceAtMost(0.05f)
        scale(1f + grow * progress) {
            this@draw.drawContent()
            if (pressed) drawRoundRect(Color.White.copy(alpha = 0.2f * progress), cornerRadius = radius)
        }
        // Unscaled, inside the bounds: most cards and buttons clip to their shape before `clickable`, which cut the
        // grown ring's sides off. The dark hairline keeps the ring visible on light cards.
        val stroke = 3.dp.toPx()
        drawRoundRect(
            color = Color.White.copy(alpha = progress),
            topLeft = Offset(stroke / 2, stroke / 2),
            size = Size(size.width - stroke, size.height - stroke),
            cornerRadius = radius,
            style = Stroke(stroke),
        )
        val hairline = 1.dp.toPx()
        drawRoundRect(
            color = Color.Black.copy(alpha = 0.5f * progress),
            topLeft = Offset(stroke + hairline / 2, stroke + hairline / 2),
            size = Size(size.width - 2 * stroke - hairline, size.height - 2 * stroke - hairline),
            cornerRadius = radius,
            style = Stroke(hairline),
        )
    }

    private companion object {
        /** Wider than this many heights is a list row (filled highlight); anything squarer is a card (ring). */
        const val ROW_RATIO = 3.2f
    }
}

/** The TV pages' focused list row: a near-white fill under dark text, as their side panels and menu. */
object TvFocusedRow {
    val Fill = Color(0xFFF2F2F5)
    val Content = Color(0xFF121216)
    val ContentVariant = Color(0xFF4A4A55)
}

/**
 * A TV list row that turns [TvFocusedRow] when focused: [observe] goes before the row's clickable (it may come in
 * the caller's modifier), [fill] after the row's own background; the content goes in [TvFocusedRowColors].
 */
class TvRowFocus {
    var focused by mutableStateOf(false)
        private set

    fun observe(isTv: Boolean): Modifier = if (isTv) Modifier.onFocusChanged { focused = it.hasFocus } else Modifier

    fun fill(): Modifier = Modifier.drawBehind {
        if (focused) drawRoundRect(TvFocusedRow.Fill, cornerRadius = CornerRadius(12.dp.toPx()))
    }
}

/** Dark text and icons for a focused [TvRowFocus] row; the same composition either way, so row state survives. */
@Composable
fun TvFocusedRowColors(focused: Boolean, content: @Composable () -> Unit) {
    if (!LocalIsTv.current) {
        content()
        return
    }
    val colors = MaterialTheme.colorScheme
    // MaterialTheme brings back its ripple; the TV focus indication must stay.
    val indication = LocalIndication.current
    MaterialTheme(
        colorScheme = if (focused) {
            colors.copy(
                onSurface = TvFocusedRow.Content,
                onSurfaceVariant = TvFocusedRow.ContentVariant,
                onBackground = TvFocusedRow.Content,
            )
        } else {
            colors
        },
    ) {
        CompositionLocalProvider(
            LocalIndication provides indication,
            LocalContentColor provides if (focused) TvFocusedRow.Content else LocalContentColor.current,
            content = content,
        )
    }
}
