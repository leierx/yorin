package yorin.shell.tv

import cafe.adriel.voyager.core.screen.Screen
import cafe.adriel.voyager.navigator.Navigator
import yorin.navigation.AppNavigator
import yorin.navigation.AppSection
import yorin.navigation.Route
import yorin.navigation.RouteRegistry

class TvRouteRegistry(private val factory: (Route) -> Screen) : RouteRegistry<Screen> {
    override fun resolve(route: Route): Screen {
        val screen = factory(route)
        return if (route.isUtilityRoute) TvUtilityHostScreen(screen, showSideMenuOffset = false) else screen
    }
}

class TvAppNavigator(
    private val navigator: Navigator,
    private val registry: TvRouteRegistry,
    private val onOpenSection: (AppSection) -> Unit,
) : AppNavigator {
    override fun push(route: Route) {
        navigator.push(registry.resolve(route))
    }

    override fun replace(route: Route) {
        navigator.replace(registry.resolve(route))
    }

    override fun replaceAll(route: Route) {
        navigator.replaceAll(registry.resolve(route))
    }

    override fun pop(): Boolean = navigator.pop()

    override fun popUntilRoot() {
        navigator.popUntilRoot()
    }

    override fun openSection(section: AppSection) {
        onOpenSection(section)
    }
}
