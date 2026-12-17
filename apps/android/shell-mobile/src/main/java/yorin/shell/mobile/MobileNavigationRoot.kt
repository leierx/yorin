package yorin.shell.mobile

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import cafe.adriel.voyager.core.screen.Screen
import cafe.adriel.voyager.navigator.Navigator
import cafe.adriel.voyager.navigator.NavigatorDisposeBehavior
import yorin.feature.sharedui.LocalAppNavigator
import yorin.navigation.AppNavigator
import yorin.navigation.AppSection

@Composable
fun MobileNavigationRoot(
    rootScreen: Screen,
    registry: MobileRouteRegistry,
    onOpenSection: (AppSection) -> Unit = {},
    onNavigatorReady: @Composable (Navigator, AppNavigator) -> Unit = { _, _ -> },
    transition: @Composable (Navigator) -> Unit,
) {
    Navigator(
        rootScreen,
        disposeBehavior = NavigatorDisposeBehavior(disposeNestedNavigators = false, disposeSteps = true),
    ) { navigator ->
        val appNavigator = remember(navigator, registry, onOpenSection) {
            MobileAppNavigator(navigator, registry, onOpenSection)
        }
        CompositionLocalProvider(LocalAppNavigator provides appNavigator) {
            onNavigatorReady(navigator, appNavigator)
            transition(navigator)
        }
    }
}
