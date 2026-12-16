package eu.kanade.presentation.player

import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import eu.kanade.tachiyomi.ui.player.PlayerGestures
import eu.kanade.tachiyomi.ui.player.PlayerPosition
import eu.kanade.tachiyomi.ui.player.PlayerState
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import mihon.feature.titles.displayTitle
import mihon.feature.tv.TvDimens
import mihon.icons.materialsymbols.MaterialSymbols
import mihon.icons.materialsymbols.rounded.FastForward
import mihon.icons.materialsymbols.rounded.FormatListNumbered
import mihon.icons.materialsymbols.rounded.HighQuality
import mihon.icons.materialsymbols.rounded.Hub
import mihon.icons.materialsymbols.rounded.Info
import mihon.icons.materialsymbols.rounded.Replay
import mihon.icons.materialsymbols.rounded.Speed
import mihon.icons.materialsymbols.rounded.Subtitles
import mihon.icons.materialsymbols.rounded.Tune
import mihon.icons.materialsymbols.roundedfilled.Pause
import mihon.icons.materialsymbols.roundedfilled.PlayArrow
import mihon.icons.materialsymbols.roundedfilled.SkipNext
import mihon.icons.materialsymbols.roundedfilled.SkipPrevious
import tachiyomi.i18n.MR
import tachiyomi.presentation.core.i18n.stringResource

/**
 * The player's controls on TV: the title, a progress bar that seeks with Left and Right (showing where it will land),
 * and one row of pill buttons. Focused controls fill white; nothing draws a ring. [sheetFocus] goes on the button
 * of [lastSheet], so Back from a sheet can land there; Up from the bar goes to [aboveBar] (a pill over the video).
 */
@Composable
fun TvPlayerControls(
    state: PlayerState,
    position: PlayerPosition,
    seekSeconds: Int,
    playFocus: FocusRequester,
    sheetFocus: FocusRequester,
    lastSheet: PlayerSheet?,
    aboveBar: FocusRequester?,
    onTogglePlay: () -> Unit,
    onSeekTo: (Long) -> Unit,
    onPrevious: () -> Unit,
    onNext: () -> Unit,
    onSheet: (PlayerSheet) -> Unit,
    onOpenTitle: (() -> Unit)?,
    onHide: () -> Unit,
    onInteract: () -> Unit,
    onScrubbing: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
) {
    val seekMs = seekSeconds * 1000L
    val titleFocus = remember { FocusRequester() }
    // Up past the top control puts the controls away, back to just the video.
    val hideOnUp = Modifier.onPreviewKeyEvent { event ->
        if (event.type == KeyEventType.KeyDown && event.key == Key.DirectionUp) {
            onHide()
            true
        } else {
            false
        }
    }
    fun Modifier.sheetButton(sheet: PlayerSheet) = if (lastSheet == sheet) focusRequester(sheetFocus) else this
    Box(
        modifier
            .fillMaxSize()
            .background(
                Brush.verticalGradient(
                    0f to Color.Black.copy(alpha = 0.55f),
                    0.25f to Color.Transparent,
                    0.55f to Color.Transparent,
                    1f to Color.Black.copy(alpha = 0.85f),
                ),
            ),
    ) {
        if (onOpenTitle != null) {
            TvPlayerButton(
                MaterialSymbols.Rounded.Info,
                stringResource(MR.strings.tvui_title_page),
                null,
                Modifier
                    .align(Alignment.TopStart)
                    .padding(horizontal = TvPlayerSafeHorizontal, vertical = TvPlayerSafeVertical)
                    .focusRequester(titleFocus)
                    .focusProperties { down = playFocus }
                    .then(hideOnUp),
                onClick = onOpenTitle,
            )
        }
        Column(
            Modifier
                .align(Alignment.BottomStart)
                .fillMaxWidth()
                .padding(horizontal = TvPlayerSafeHorizontal, vertical = TvPlayerSafeVertical),
        ) {
            val line = if (state.single) "" else episodeLine(state.episode)
            Text(
                displayTitle(state.title, state.titleKind),
                color = Color.White,
                fontSize = 22.sp,
                fontWeight = FontWeight.Bold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            if (line.isNotEmpty()) {
                Text(
                    line,
                    color = Color.White.copy(alpha = 0.75f),
                    fontSize = 15.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(top = 2.dp),
                )
            }
            state.torrent?.let { TorrentChip(it, fontSize = 14.sp) }
            val upTarget = aboveBar ?: titleFocus.takeIf { onOpenTitle != null }
            TvSeekBar(
                position = position,
                stepMs = seekMs,
                onSeekTo = onSeekTo,
                onInteract = onInteract,
                onScrubbing = onScrubbing,
                modifier = Modifier
                    .padding(top = 12.dp)
                    // Down always lands on Play/Pause, not on whichever button sits under the bar's middle.
                    .focusProperties {
                        down = playFocus
                        if (upTarget != null) up = upTarget
                    }
                    .then(if (upTarget == null) hideOnUp else Modifier),
            )
            Row(
                Modifier
                    .padding(top = 12.dp)
                    .fillMaxWidth()
                    // With every button there, the focused one spelling out its label can be wider than the screen.
                    .horizontalScroll(rememberScrollState()),
                horizontalArrangement = Arrangement.spacedBy(10.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                TvPlayerButton(
                    icon = if (state.toggleWillPause) {
                        MaterialSymbols.RoundedFilled.Pause
                    } else {
                        MaterialSymbols.RoundedFilled.PlayArrow
                    },
                    label = null,
                    description = stringResource(
                        if (state.toggleWillPause) MR.strings.player_pause else MR.strings.player_play,
                    ),
                    onClick = onTogglePlay,
                    modifier = Modifier.focusRequester(playFocus),
                )
                TvPlayerButton(MaterialSymbols.Rounded.Replay, "$seekSeconds", null) {
                    onSeekTo((position.positionMs - seekMs).coerceAtLeast(0))
                }
                TvPlayerButton(MaterialSymbols.Rounded.FastForward, "$seekSeconds", null) {
                    onSeekTo(position.positionMs + seekMs)
                }
                if (state.hasPreviousEpisode) {
                    TvPlayerButton(
                        MaterialSymbols.RoundedFilled.SkipPrevious,
                        stringResource(MR.strings.player_previous),
                        null,
                        onClick = onPrevious,
                    )
                }
                if (state.hasNextEpisode) {
                    TvPlayerButton(
                        MaterialSymbols.RoundedFilled.SkipNext,
                        stringResource(MR.strings.player_next_short),
                        null,
                        onClick = onNext,
                    )
                }
                Spacer(Modifier.weight(1f))
                TvPlayerButton(
                    MaterialSymbols.Rounded.Speed,
                    if (state.rate == 1f) stringResource(MR.strings.player_speed) else "${formatRate(state.rate)}×",
                    null,
                    Modifier.sheetButton(PlayerSheet.SPEED),
                ) { onSheet(PlayerSheet.SPEED) }
                TvPlayerButton(
                    MaterialSymbols.Rounded.Subtitles,
                    stringResource(MR.strings.player_audio_subs),
                    null,
                    Modifier.sheetButton(PlayerSheet.AUDIO_SUBS),
                ) { onSheet(PlayerSheet.AUDIO_SUBS) }
                if (state.qualities.size > 1) {
                    TvPlayerButton(
                        MaterialSymbols.Rounded.HighQuality,
                        qualityLabel(state),
                        null,
                        Modifier.sheetButton(PlayerSheet.QUALITY),
                    ) { onSheet(PlayerSheet.QUALITY) }
                }
                TvPlayerButton(
                    MaterialSymbols.Rounded.Hub,
                    stringResource(MR.strings.player_sources),
                    null,
                    Modifier.sheetButton(PlayerSheet.SOURCES),
                ) { onSheet(PlayerSheet.SOURCES) }
                if (!state.single && state.episodes.size > 1) {
                    TvPlayerButton(
                        MaterialSymbols.Rounded.FormatListNumbered,
                        stringResource(MR.strings.player_episodes),
                        null,
                        Modifier.sheetButton(PlayerSheet.EPISODES),
                    ) { onSheet(PlayerSheet.EPISODES) }
                }
                TvPlayerButton(
                    MaterialSymbols.Rounded.Tune,
                    null,
                    stringResource(MR.strings.player_more),
                    Modifier.sheetButton(PlayerSheet.MORE),
                ) { onSheet(PlayerSheet.MORE) }
            }
        }
    }
}

/**
 * The progress bar as one focusable control: Left and Right move a preview point (faster while held), shown with
 * its time over the bar, and the player seeks there once the keys rest or on OK.
 */
@Composable
private fun TvSeekBar(
    position: PlayerPosition,
    stepMs: Long,
    onSeekTo: (Long) -> Unit,
    onInteract: () -> Unit,
    onScrubbing: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
) {
    val interaction = remember { MutableInteractionSource() }
    val focused by interaction.collectIsFocusedAsState()
    var target by remember { mutableStateOf<Long?>(null) }
    var repeats by remember { mutableStateOf(0) }
    val duration = position.durationMs
    LaunchedEffect(target) {
        val pending = target ?: return@LaunchedEffect
        delay(COMMIT_DELAY_MS)
        onSeekTo(pending)
        target = null
        repeats = 0
    }
    LaunchedEffect(target != null) { onScrubbing(target != null) }
    val shown = target ?: position.positionMs
    val fraction = if (duration > 0) (shown.toFloat() / duration).coerceIn(0f, 1f) else 0f
    val buffered = if (duration > 0) (position.bufferedMs.toFloat() / duration).coerceIn(0f, 1f) else 0f
    val seekLabel = "${PlayerGestures.formatTime(shown)} / ${
        if (duration > 0) PlayerGestures.formatTime(duration) else "--:--"
    }"

    Column(modifier.fillMaxWidth()) {
        BoxWithConstraints(
            Modifier
                .fillMaxWidth()
                .height(36.dp)
                .semantics {
                    contentDescription = seekLabel
                    progressBarRangeInfo = ProgressBarRangeInfo(fraction, 0f..1f)
                }
                .onKeyEvent { event ->
                    val step = when (event.key) {
                        Key.DirectionLeft -> -1
                        Key.DirectionRight -> 1
                        Key.DirectionCenter, Key.Enter, Key.NumPadEnter -> {
                            if (event.type == KeyEventType.KeyUp) {
                                target?.let(onSeekTo)
                                target = null
                                repeats = 0
                            }
                            return@onKeyEvent target != null
                        }
                        else -> return@onKeyEvent false
                    }
                    if (duration <= 0) return@onKeyEvent true
                    if (event.type == KeyEventType.KeyDown) {
                        onInteract()
                        repeats++
                        // The seek step a press, growing to a minute while the key is held.
                        val size = when {
                            repeats > 24 -> 60_000L
                            repeats > 8 -> 30_000L
                            else -> stepMs
                        }
                        target = ((target ?: position.positionMs) + step * size).coerceIn(0, duration)
                    }
                    true
                }
                .focusable(interactionSource = interaction),
            contentAlignment = Alignment.CenterStart,
        ) {
            val track = if (focused) 8.dp else 5.dp
            Box(
                Modifier
                    .fillMaxWidth()
                    .height(track)
                    .clip(CircleShape)
                    .background(Color.White.copy(alpha = 0.25f)),
            ) {
                Box(
                    Modifier
                        .fillMaxHeight()
                        .fillMaxWidth(buffered)
                        .background(Color.White.copy(alpha = 0.3f)),
                )
                Box(
                    Modifier
                        .fillMaxHeight()
                        .fillMaxWidth(fraction)
                        .background(Color.White),
                )
            }
            if (focused) {
                val knob = 18.dp
                Box(
                    Modifier
                        .offset(x = maxWidth * fraction - knob / 2)
                        .size(knob)
                        .background(Color.White, CircleShape),
                )
            }
        }
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text(
                PlayerGestures.formatTime(shown),
                color = if (target != null) Color.Black else Color.White,
                fontSize = 16.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier
                    .background(if (target != null) Color.White else Color.Transparent, RoundedCornerShape(6.dp))
                    .padding(horizontal = if (target != null) 8.dp else 0.dp, vertical = 2.dp),
            )
            target?.let {
                val delta = it - position.positionMs
                Text(
                    (if (delta >= 0) "+" else "−") + PlayerGestures.formatTime(kotlin.math.abs(delta)),
                    color = Color.White.copy(alpha = 0.75f),
                    fontSize = 15.sp,
                    modifier = Modifier.padding(start = 10.dp),
                )
            }
            Spacer(Modifier.weight(1f))
            Text(
                if (duration > 0) PlayerGestures.formatTime(duration) else "--:--",
                color = Color.White.copy(alpha = 0.75f),
                fontSize = 16.sp,
            )
        }
    }
}

/** A pill: translucent at rest, filled white with dark content while focused. */
@Composable
private fun TvPlayerButton(
    icon: ImageVector,
    label: String?,
    description: String?,
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    val interaction = remember { MutableInteractionSource() }
    var focused by remember { mutableStateOf(false) }
    val content = if (focused) Color.Black else Color.White
    // Icons at rest, the focused one names itself: the whole row fits the screen and still says what OK does.
    val shownLabel = label?.takeIf { focused || it.length <= 3 }
    Row(
        modifier
            .onFocusChanged { focused = it.isFocused }
            .clip(RoundedCornerShape(50))
            .background(if (focused) Color.White else Color.White.copy(alpha = 0.14f))
            // No indication: the fill is the focus, and the app's TV ring would draw over it.
            .clickable(interactionSource = interaction, indication = null, onClick = onClick)
            .animateContentSize()
            .padding(horizontal = if (shownLabel == null) 12.dp else 16.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(icon, contentDescription = description ?: label, tint = content, modifier = Modifier.size(22.dp))
        if (shownLabel != null) {
            Spacer(Modifier.width(6.dp))
            Text(shownLabel, color = content, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, maxLines = 1)
        }
    }
}

private const val COMMIT_DELAY_MS = 700L

/** How much larger the player draws on TV than the rest of the app: `PlayerActivity` scales its density by it. */
const val TV_PLAYER_SCALE = 1.25f

/** The TV's overscan-safe margins in the player's scaled dp. */
val TvPlayerSafeHorizontal = TvDimens.SafeHorizontal / TV_PLAYER_SCALE
val TvPlayerSafeVertical = TvDimens.SafeVertical / TV_PLAYER_SCALE

/** The TV's answer to OK while only the video shows: a round Play or Pause badge that grows and fades. */
@Composable
internal fun PlayPauseFlash(tick: Int, playing: Boolean, modifier: Modifier = Modifier) {
    val alpha = remember { androidx.compose.animation.core.Animatable(0f) }
    val scale = remember { androidx.compose.animation.core.Animatable(1f) }
    LaunchedEffect(tick) {
        if (tick == 0) return@LaunchedEffect
        alpha.snapTo(1f)
        scale.snapTo(0.8f)
        launch { scale.animateTo(1.25f, androidx.compose.animation.core.tween(650)) }
        delay(250)
        alpha.animateTo(0f, androidx.compose.animation.core.tween(400))
    }
    if (alpha.value == 0f) return
    Box(
        modifier
            .graphicsLayer {
                this.alpha = alpha.value
                scaleX = scale.value
                scaleY = scale.value
            }
            .size(96.dp)
            .clip(CircleShape)
            .background(Color.Black.copy(alpha = 0.55f)),
        contentAlignment = Alignment.Center,
    ) {
        Icon(
            if (playing) MaterialSymbols.RoundedFilled.PlayArrow else MaterialSymbols.RoundedFilled.Pause,
            contentDescription = null,
            tint = Color.White,
            modifier = Modifier.size(52.dp),
        )
    }
}
