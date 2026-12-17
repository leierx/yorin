package yorin.navigation

interface RouteRegistry<S : Any> {
    fun resolve(route: Route): S
}

interface AppNavigator {
    fun push(route: Route)
    fun replace(route: Route)
    fun replaceAll(route: Route)
    fun pop(): Boolean
    fun popUntilRoot()
    fun openSection(section: AppSection)
}
