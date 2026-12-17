package yorin.feature.vm

import yorin.navigation.Route

data class DiscoverSection(
    val id: String,
    val title: String,
    val items: List<DiscoverCardItem>,
    val isLoading: Boolean = false,
)

data class DiscoverCardItem(
    val id: String,
    val title: String,
    val subtitle: String? = null,
    val posterUrl: String? = null,
    val badge: String? = null,
    val route: Route,
)

sealed interface TitleAction {
    val id: String
    val label: String
    val enabled: Boolean

    data class Primary(
        override val id: String,
        override val label: String,
        override val enabled: Boolean = true,
    ) : TitleAction

    data class Secondary(
        override val id: String,
        override val label: String,
        override val enabled: Boolean = true,
    ) : TitleAction

    data class Toggle(
        override val id: String,
        override val label: String,
        val active: Boolean,
        override val enabled: Boolean = true,
    ) : TitleAction

    data class Navigate(
        val route: Route,
        override val id: String,
        override val label: String,
        override val enabled: Boolean = true,
    ) : TitleAction
}

sealed interface HudAction {
    val id: String

    data class Trigger(override val id: String) : HudAction

    data class Toggle(override val id: String, val active: Boolean) : HudAction

    data class Select(override val id: String, val value: String) : HudAction
}

sealed interface FilterSchema {
    val key: String
    val label: String

    data class Toggle(
        override val key: String,
        override val label: String,
        val checked: Boolean = false,
    ) : FilterSchema

    data class Select(
        override val key: String,
        override val label: String,
        val options: List<String>,
        val selectedIndex: Int = -1,
    ) : FilterSchema

    data class TriState(
        override val key: String,
        override val label: String,
        val checked: Boolean? = null,
    ) : FilterSchema

    data class Text(
        override val key: String,
        override val label: String,
        val value: String = "",
    ) : FilterSchema
}

sealed interface PreferenceSpec {
    val key: String
    val title: String
    val subtitle: String?
    val visible: Boolean

    data class Action(
        override val key: String,
        override val title: String,
        override val subtitle: String? = null,
        override val visible: Boolean = true,
    ) : PreferenceSpec

    data class Toggle(
        override val key: String,
        override val title: String,
        val checked: Boolean,
        override val subtitle: String? = null,
        override val visible: Boolean = true,
    ) : PreferenceSpec

    data class Select(
        override val key: String,
        override val title: String,
        val options: List<String>,
        val selectedIndex: Int,
        override val subtitle: String? = null,
        override val visible: Boolean = true,
    ) : PreferenceSpec

    data class Text(
        override val key: String,
        override val title: String,
        val value: String,
        override val subtitle: String? = null,
        override val visible: Boolean = true,
    ) : PreferenceSpec
}
