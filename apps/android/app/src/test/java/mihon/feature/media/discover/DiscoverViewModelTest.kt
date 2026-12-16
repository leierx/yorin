package mihon.feature.media.discover

import android.content.Context
import io.mockk.coEvery
import io.mockk.coVerify
import io.mockk.every
import io.mockk.mockk
import io.mockk.mockkStatic
import io.mockk.unmockkStatic
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.setMain
import mihon.feature.media.runtime.MediaSourceManager
import org.junit.jupiter.api.AfterEach
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test
import shiori.domain.media.repository.MediaEpisodeRepository
import shiori.domain.media.repository.MediaRepository
import tachiyomi.core.common.preference.InMemoryPreferenceStore
import tachiyomi.presentation.core.util.isTelevision

@OptIn(ExperimentalCoroutinesApi::class)
class DiscoverViewModelTest {

    private val dispatcher = StandardTestDispatcher()
    private val scope = TestScope(dispatcher)
    private val client = mockk<AniListCatalogClient>()
    private val library = mockk<CatalogLibrary>()
    private val manager = mockk<MediaSourceManager>()
    private val mediaRepository = mockk<MediaRepository>()
    private val episodeRepository = mockk<MediaEpisodeRepository>()

    @BeforeEach
    fun setUp() {
        Dispatchers.setMain(dispatcher)
        mockkStatic(Context::isTelevision)
        coEvery { client.browse(any(), any(), any()) } returns CatalogPage(emptyList(), hasNextPage = false)
        coEvery { client.schedule(any(), any()) } returns emptyList()
        coEvery { library.links() } returns LibraryLinks()
        coEvery { library.seeds() } returns emptyList()
        coEvery { manager.start() } returns Unit
        every { manager.installed } returns MutableStateFlow(emptyMap())
        coEvery { mediaRepository.getFavorites() } returns emptyList()
        coEvery { episodeRepository.getByMediaIds(any()) } returns emptyMap()
        coEvery { episodeRepository.getHistoryByMediaIds(any()) } returns emptyMap()
    }

    @AfterEach
    fun tearDown() {
        unmockkStatic(Context::isTelevision)
        Dispatchers.resetMain()
    }

    private fun viewModel(tv: Boolean): DiscoverViewModel {
        val context = mockk<Context>()
        every { context.isTelevision() } returns tv
        return DiscoverViewModel(
            client = client,
            library = library,
            manager = manager,
            mediaRepository = mediaRepository,
            episodeRepository = episodeRepository,
            preferences = DiscoverPreferences(InMemoryPreferenceStore()),
            context = context,
        ).also { scope.runCurrent() }
    }

    @Test
    fun `phone loads every row, airing today, the library and the sources`() {
        viewModel(tv = false)

        coVerify(exactly = 4) { client.browse(any(), any(), any()) }
        coVerify(exactly = 1) { client.schedule(any(), any()) }
        coVerify(exactly = 1) { library.links() }
        coVerify(exactly = 1) { library.seeds() }
        coVerify(exactly = 1) { manager.start() }
    }

    @Test
    fun `tv loads only the catalog rows`() {
        val viewModel = viewModel(tv = true)

        coVerify(exactly = 4) { client.browse(any(), any(), any()) }
        coVerify(exactly = 0) { client.schedule(any(), any()) }
        coVerify(exactly = 0) { library.links() }
        coVerify(exactly = 0) { library.seeds() }
        coVerify(exactly = 0) { manager.start() }
        assertEquals(
            setOf(DiscoverRow.TRENDING, DiscoverRow.SEASON, DiscoverRow.POPULAR, DiscoverRow.TOP_RATED),
            viewModel.state.value.rows.filterValues { it is Loadable.Ready }.keys,
        )
    }
}
