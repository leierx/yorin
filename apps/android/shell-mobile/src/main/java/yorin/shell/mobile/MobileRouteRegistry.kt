package yorin.shell.mobile

import cafe.adriel.voyager.core.screen.Screen
import cafe.adriel.voyager.navigator.Navigator
import yorin.navigation.AppNavigator
import yorin.navigation.AppSection
import yorin.navigation.Route
import yorin.navigation.RouteRegistry

class MobileRouteRegistry(private val factory: (Route) -> Screen) : RouteRegistry<Screen> {
    override fun resolve(route: Route): Screen = factory(route)
}

class MobileAppNavigator(
    private val navigator: Navigator,
    private val registry: MobileRouteRegistry,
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
