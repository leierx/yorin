package eu.kanade.presentation.theme

import android.content.Context
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.ColorScheme
import androidx.compose.material3.MaterialExpressiveTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.sp
import eu.kanade.domain.ui.model.AppTheme
import eu.kanade.presentation.theme.colorscheme.BaseColorScheme
import eu.kanade.presentation.theme.colorscheme.CatppuccinColorScheme
import eu.kanade.presentation.theme.colorscheme.GreenAppleColorScheme
import eu.kanade.presentation.theme.colorscheme.LavenderColorScheme
import eu.kanade.presentation.theme.colorscheme.MidnightDuskColorScheme
import eu.kanade.presentation.theme.colorscheme.MonetColorScheme
import eu.kanade.presentation.theme.colorscheme.MonochromeColorScheme
import eu.kanade.presentation.theme.colorscheme.NordColorScheme
import eu.kanade.presentation.theme.colorscheme.StrawberryColorScheme
import eu.kanade.presentation.theme.colorscheme.TachiyomiColorScheme
import eu.kanade.presentation.theme.colorscheme.TakoColorScheme
import eu.kanade.presentation.theme.colorscheme.TealTurqoiseColorScheme
import eu.kanade.presentation.theme.colorscheme.TidalWaveColorScheme
import eu.kanade.presentation.theme.colorscheme.TokyoNightColorScheme
import eu.kanade.presentation.theme.colorscheme.YinYangColorScheme
import eu.kanade.presentation.theme.colorscheme.YotsubaColorScheme
import mihon.app.di.appGraph
import mihon.feature.tv.TvBackgroundColor
import tachiyomi.presentation.core.theme.IosShapes
import tachiyomi.presentation.core.theme.iosGrouped
import tachiyomi.presentation.core.theme.iosTypography
import tachiyomi.presentation.core.util.isTelevision
import kotlin.math.roundToInt

@Composable
fun TachiyomiTheme(
    appTheme: AppTheme? = null,
    amoled: Boolean? = null,
    content: @Composable () -> Unit,
) {
    val context = LocalContext.current
    val uiPreferences = remember { context.appGraph.uiPreferences }
    BaseTachiyomiTheme(
        appTheme = appTheme ?: uiPreferences.appTheme.get(),
        isAmoled = amoled ?: uiPreferences.themeDarkAmoled.get(),
        content = content,
    )
}

@Composable
fun TachiyomiPreviewTheme(
    appTheme: AppTheme = AppTheme.DEFAULT,
    isAmoled: Boolean = false,
    content: @Composable () -> Unit,
) = BaseTachiyomiTheme(appTheme, isAmoled, content)

@Composable
private fun BaseTachiyomiTheme(
    appTheme: AppTheme,
    isAmoled: Boolean,
    content: @Composable () -> Unit,
) {
    val context = LocalContext.current
    // A TV is always dark: a light page glares across the room.
    val isTv = remember(context) { context.isTelevision() }
    val isDark = isSystemInDarkTheme() || isTv
    MaterialExpressiveTheme(
        colorScheme = remember(appTheme, isDark, isAmoled, isTv) {
            getThemeColorScheme(
                context = context,
                appTheme = appTheme,
                isDark = isDark,
                isAmoled = isAmoled,
            ).let { scheme ->
                // The TV pages' background behind every screen, so settings and sources don't look like another app
                if (isTv && !isAmoled) {
                    scheme.copy(background = TvBackgroundColor, surface = TvBackgroundColor).iosGrouped(isDark = true)
                } else {
                    scheme
                }
            }
        },
        typography = if (isTv) TvIosTypography else IosTypography,
        shapes = IosShapes,
        content = content,
    )
}

private fun getThemeColorScheme(
    context: Context,
    appTheme: AppTheme,
    isDark: Boolean,
    isAmoled: Boolean,
): ColorScheme {
    val colorScheme = if (appTheme == AppTheme.MONET) {
        MonetColorScheme(context)
    } else {
        colorSchemes.getOrDefault(appTheme, TachiyomiColorScheme)
    }
    return colorScheme.getColorScheme(
        isDark = isDark,
        isAmoled = isAmoled,
        overrideDarkSurfaceContainers = appTheme != AppTheme.MONET,
    )
}

private val colorSchemes: Map<AppTheme, BaseColorScheme> = mapOf(
    AppTheme.DEFAULT to TachiyomiColorScheme,
    AppTheme.CATPPUCCIN to CatppuccinColorScheme,
    AppTheme.TOKYONIGHT to TokyoNightColorScheme,
    AppTheme.GREEN_APPLE to GreenAppleColorScheme,
    AppTheme.LAVENDER to LavenderColorScheme,
    AppTheme.MIDNIGHT_DUSK to MidnightDuskColorScheme,
    AppTheme.MONOCHROME to MonochromeColorScheme,
    AppTheme.NORD to NordColorScheme,
    AppTheme.STRAWBERRY_DAIQUIRI to StrawberryColorScheme,
    AppTheme.TAKO to TakoColorScheme,
    AppTheme.TEALTURQUOISE to TealTurqoiseColorScheme,
    AppTheme.TIDAL_WAVE to TidalWaveColorScheme,
    AppTheme.YINYANG to YinYangColorScheme,
    AppTheme.YOTSUBA to YotsubaColorScheme,
)

private val IosTypography = iosTypography()

// Phone screens on TV (settings, sources) are read from across the room.
private val TvIosTypography = with(IosTypography) {
    copy(
        displayLarge = displayLarge.forTv(),
        displayMedium = displayMedium.forTv(),
        displaySmall = displaySmall.forTv(),
        headlineLarge = headlineLarge.forTv(),
        headlineMedium = headlineMedium.forTv(),
        headlineSmall = headlineSmall.forTv(),
        titleLarge = titleLarge.forTv(),
        titleMedium = titleMedium.forTv(),
        titleSmall = titleSmall.forTv(),
        bodyLarge = bodyLarge.forTv(),
        bodyMedium = bodyMedium.forTv(),
        bodySmall = bodySmall.forTv(),
        labelLarge = labelLarge.forTv(),
        labelMedium = labelMedium.forTv(),
        labelSmall = labelSmall.forTv(),
    )
}

/** 15% larger and at least 14 sp, the smallest text a TV reads at a distance. */
private fun TextStyle.forTv(): TextStyle {
    val size = maxOf((fontSize.value * 1.15f).roundToInt(), 14)
    return copy(fontSize = size.sp, lineHeight = (lineHeight.value * size / fontSize.value).roundToInt().sp)
}
