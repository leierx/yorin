package yorin.arch

import com.lemonappdev.konsist.api.Konsist
import com.lemonappdev.konsist.api.declaration.KoFileDeclaration
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.TestInstance
import java.io.File

@TestInstance(TestInstance.Lifecycle.PER_CLASS)
class ArchitectureInvariantsTest {
    private val androidRoot = File(requireNotNull(System.getProperty("yorin.androidRoot")))
    private val mainFiles = androidRoot.walkTopDown()
        .onEnter { it.name != "build" && !it.name.startsWith('.') }
        .filter { it.isDirectory && it.name == "main" && it.parentFile.name == "src" }
        .flatMap { directory ->
            val path = directory.relativeTo(File(Konsist.projectRootPath)).invariantSeparatorsPath
            Konsist.scopeFromDirectory(path).files
        }
        .associateBy { File(it.path).relativeTo(androidRoot).invariantSeparatorsPath }
        .filterKeys { "/build/" !in it && it.endsWith(".kt") }

    private val tvFlag = Regex("""\b(LocalIsTv|isTelevision)\b""")
    private val comments = Regex("""//[^\n]*|/\*[\s\S]*?\*/""")

    @Test
    fun `TV detection stays in design system and app bootstrap`() {
        val bootstrap = setOf(
            "DeepLinkRouterActivity.kt",
            "DeviceCapabilitiesFactory.kt",
            "AndroidDeviceCapabilitiesFactory.kt",
        )
        val violations = mainFiles.filter { (path, file) ->
            !path.startsWith("design-system/") &&
                !(path.startsWith("app/") && path.substringAfterLast('/') in bootstrap) &&
                (file.imports.any { tvFlag.containsMatchIn(it.name) } || file.references(tvFlag))
        }
        assertViolations(violations.keys)
    }

    @Test
    fun `raw Material 3 overlays and inputs stay in design system`() {
        val banned = setOf(
            "androidx.compose.material3.AlertDialog",
            "androidx.compose.material3.ModalBottomSheet",
            "androidx.compose.material3.ExposedDropdownMenuBox",
            "androidx.compose.material3.DropdownMenu",
            "androidx.compose.material3.TextField",
            "androidx.compose.material3.OutlinedTextField",
            "androidx.compose.material3.Slider",
        )
        val violations = mainFiles.filter { (path, file) ->
            !path.startsWith("design-system/") && file.imports.any { it.name in banned }
        }
        assertViolations(violations.keys)
    }

    @Test
    fun `shells and shared UI stay isolated`() {
        val phoneScreens = setOf(
            "eu.kanade.tachiyomi.ui.browse.source.globalsearch.GlobalSearchScreen",
            "eu.kanade.tachiyomi.ui.download.DownloadQueueScreen",
            "eu.kanade.tachiyomi.ui.home.HomeScreen",
            "eu.kanade.tachiyomi.ui.manga.MangaScreen",
            "mihon.feature.media.ui.detail.MediaDetailScreen",
            "mihon.feature.media.ui.search.MediaSearchScreen",
        )
        val violations = mainFiles.filter { (path, file) ->
            file.imports.any { import ->
                val name = import.name
                when (path.substringBefore('/')) {
                    "shell-mobile" -> name.inPackage("androidx.tv") || name.inPackage("yorin.shell.tv") ||
                        name.inPackage("mihon.feature.tv")
                    "shell-tv" -> name.inPackage("yorin.shell.mobile") || name in phoneScreens
                    "feature-runtime" -> name.inPackage("androidx.tv") || name.inPackage("yorin.shell.tv") ||
                        name.inPackage("yorin.shell.mobile") || name.inPackage("mihon.feature.tv")
                    "app" -> name.inPackage("androidx.tv")
                    "feature-shared-ui" -> name.inPackage("androidx.tv") || name.inPackage("yorin.shell.mobile") ||
                        name.inPackage("yorin.shell.tv") ||
                        name.substringAfterLast('.') in setOf("LocalInputProfile", "InputProfile")
                    else -> false
                }
            }
        }.keys.toMutableSet()
        val bannedDependencies = mapOf(
            "shell-mobile/build.gradle.kts" to
                Regex("""\b(shellTv|tvMaterial|shell-tv|tv\.material)\b|androidx\.tv:tv-material"""),
            "shell-tv/build.gradle.kts" to Regex("""\b(shellMobile|shell-mobile)\b"""),
            "feature-runtime/build.gradle.kts" to
                Regex("""\b(shellTv|shellMobile|tvMaterial|shell-tv|shell-mobile)\b|androidx\.tv:tv-material"""),
            "app/build.gradle.kts" to Regex("""\btvMaterial\b|androidx\.tv:tv-material"""),
        )
        for ((path, banned) in bannedDependencies) {
            val script = androidRoot.resolve(path)
            if (script.exists() && banned.containsMatchIn(script.readText().replace(comments, ""))) {
                violations.add(path)
            }
        }
        assertViolations(violations)
    }

    @Test
    fun `ViewModels do not import UI or TV detection`() {
        val violations = mainFiles.filter { (_, file) ->
            val impure = file.imports.any {
                it.name.inPackage("androidx.compose.ui") || it.name.inPackage("android.view") ||
                    tvFlag.containsMatchIn(it.name)
            }
            impure && file.hasClass { declaration ->
                declaration.name.endsWith("ViewModel") ||
                    declaration.hasParent { it.name.substringAfterLast('.') == "ViewModel" }
            }
        }
        assertViolations(violations.keys)
    }

    @Test
    fun `TV does not wrap phone screens or pages`() {
        val wrapper = Regex("""\b(TvPhoneScreen|TvPhonePage)\b""")
        val violations = mainFiles.filterValues { it.references(wrapper) }
        assertViolations(violations.keys)
    }

    private fun String.inPackage(name: String) = this == name || startsWith("$name.")

    private fun KoFileDeclaration.references(symbol: Regex) =
        symbol.containsMatchIn(text) && symbol.containsMatchIn(text.replace(comments, " "))

    private fun assertViolations(actual: Set<String>) {
        assertTrue(actual.isEmpty()) {
            "Architecture violations found: ${actual.sorted()}"
        }
    }
}
