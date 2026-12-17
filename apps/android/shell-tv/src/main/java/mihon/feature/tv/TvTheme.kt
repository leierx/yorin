package mihon.feature.tv

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.tv.material3.LocalContentColor
import androidx.tv.material3.MaterialTheme
import mihon.feature.media.ui.MediaMode
import mihon.feature.media.ui.detail.ShowKind
import mihon.feature.media.ui.tint
import tachiyomi.presentation.core.util.TvSafeHorizontal
import tachiyomi.presentation.core.util.TvSafeVertical
import tachiyomi.presentation.core.util.TvSidePanelWidth

/** Sizes in dp on the 1120 × 630 dp reference screen set by prepareTvContext. */
object TvDimens {
    val SafeHorizontal = TvSafeHorizontal
    val SafeVertical = TvSafeVertical
    val PosterWidth = 150.dp
    val StillWidth = 232.dp
    val EpisodeWidth = 216.dp
    val CardGap = 20.dp
    val HeroHeight = 318.dp

    /** How much a focused poster or picture card grows. */
    val CardFocusScale = 1.1f

    /** How much a focused wide card or list row grows: less, or it would run into its neighbours (ListItem's own). */
    val RowFocusScale = 1.05f

    /** The widest a hero's or title page's text column gets, so it never runs under the artwork's subject. */
    val HeroTextWidth = 540.dp
    val TitleTextWidth = 600.dp
    val TitleLogoWidth = 460.dp
    val TitleLogoHeight = 130.dp

    /** A side panel of choices (sources, servers). */
    val SidePanelWidth = TvSidePanelWidth

    /** Space above an empty page's hint. */
    val EmptyTop = 160.dp
    val EmptyTopInline = 48.dp
}

/** Moves focus to the TV shell's side menu, for pages whose own controls swallow Left (the hero carousel). */
val LocalTvToMenu = compositionLocalOf<(() -> Unit)?> { null }

/** Where content starts: the overscan margin, or just right of the side menu inside the TV shell. */
val LocalTvContentStart = compositionLocalOf<Dp> { TvDimens.SafeHorizontal }

@Composable
fun TvTheme(content: @Composable () -> Unit) {
    CompositionLocalProvider(LocalContentColor provides MaterialTheme.colorScheme.onSurface, content = content)
}

val TvBackground: Color
    @Composable get() = MaterialTheme.colorScheme.background

/** The per-mode accents of the phone and desktop apps. */
object TvAccents {
    val Anime = ShowKind.ANIME.accent
    val Shows = ShowKind.TV.accent
    val Movies = ShowKind.MOVIE.accent
    val Manga = MediaMode.MANGA.tint
}

/** The tracked caps line above a hero title ("Continue watching"). */
val TvEyebrow = TextStyle(fontSize = 14.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.6.sp)
