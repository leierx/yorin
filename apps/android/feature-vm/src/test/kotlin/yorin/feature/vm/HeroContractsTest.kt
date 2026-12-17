package yorin.feature.vm

import io.kotest.matchers.shouldBe
import org.junit.jupiter.api.Test
import yorin.navigation.Route

class HeroContractsTest {
    @Test
    fun `loading sections retain cards and their navigation targets`() {
        val route = Route.MangaDetail(42)
        val card = DiscoverCardItem("42", "Title", route = route)
        val section = DiscoverSection("new", "New", listOf(card))

        section.isLoading shouldBe false
        section.copy(isLoading = true).items.single().route shouldBe route
        TitleAction.Navigate(route, "details", "Details").route shouldBe card.route
    }

    @Test
    fun `disabled title actions retain their identity and toggle state`() {
        val action = TitleAction.Toggle("save", "Save", active = true)
        val disabled = action.copy(enabled = false)

        disabled.id shouldBe action.id
        disabled.active shouldBe true
        listOf(TitleAction.Primary("read", "Read"), TitleAction.Secondary("share", "Share"), disabled)
            .filter { it.enabled }.map { it.id } shouldBe listOf("read", "share")
    }

    @Test
    fun `HUD actions distinguish triggering toggling and selecting`() {
        val actions = listOf(HudAction.Trigger("play"), HudAction.Toggle("mute", true), HudAction.Select("speed", "2"))
        actions.map { it.id } shouldBe listOf("play", "mute", "speed")
        actions.last() shouldBe HudAction.Select("speed", "2")
    }

    @Test
    fun `unset filters differ from explicit negative choices`() {
        val filter = FilterSchema.TriState("read", "Read")
        filter.checked shouldBe null
        filter.copy(checked = false).checked shouldBe false
        FilterSchema.Select("sort", "Sort", listOf("Title")).selectedIndex shouldBe -1
    }

    @Test
    fun `visible preferences preserve order and keys`() {
        val specs = listOf(
            PreferenceSpec.Action("open", "Open"),
            PreferenceSpec.Toggle("auto", "Auto", checked = false, visible = false),
            PreferenceSpec.Select("mode", "Mode", listOf("Dark"), 0),
            PreferenceSpec.Text("name", "Name", "Alex"),
        )

        specs.filter { it.visible }.map { it.key } shouldBe listOf("open", "mode", "name")
    }
}
