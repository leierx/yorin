package app.yorin.yorin_extensions.host

import eu.kanade.tachiyomi.animesource.AnimeSource
import eu.kanade.tachiyomi.animesource.ConfigurableAnimeSource
import eu.kanade.tachiyomi.network.GET
import eu.kanade.tachiyomi.network.HttpException
import eu.kanade.tachiyomi.network.awaitSuccess
import eu.kanade.tachiyomi.source.CatalogueSource
import eu.kanade.tachiyomi.source.ConfigurableSource
import eu.kanade.tachiyomi.source.Source
import eu.kanade.tachiyomi.source.model.MangasPage
import eu.kanade.tachiyomi.source.online.HttpSource
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.SerializationException
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import mihon.data.extension.host.FilterJson
import java.io.IOException

/** An installed extension whose sources are loaded. */
class LoadedExtension(
    val pkgName: String,
    val name: String,
    val versionName: String,
    val versionCode: Long,
    val libVersion: Double,
    val contentWarning: String,
    val signatures: List<String>,
    val sources: List<Source>,
    /** `manga` (Mihon) or `anime` (Aniyomi); an anime extension's sources are [animeSources] and [sources] is empty. */
    val family: String = "manga",
    val animeSources: List<AnimeSource> = emptyList(),
)

/** Where extensions come from and go: on Android, [ApkExtensionRegistry]; tests use a fake. */
interface ExtensionRegistry {
    fun installed(): List<LoadedExtension>

    /** `install` `{apkUrl | path, signingKeys?, trustedExtensions?, allowedContentWarnings?, pkgName?}`. */
    fun install(args: JsonObject): LoadedExtension

    fun uninstall(pkgName: String)

    /** `repo` `{url}`: `{store, extensions}`. */
    fun repo(url: String): JsonElement
}

/** A configurable source's settings screen as JSON (`preferences`); Android's needs androidx.preference. */
fun interface SourceSettings {
    fun preferences(source: ConfigurableSource, set: JsonObject?): JsonElement

    /** The same for an Aniyomi source's settings screen. */
    fun animePreferences(source: ConfigurableAnimeSource, set: JsonObject?): JsonElement =
        throw HostException("unsupported", "anime settings are not available here")
}

/**
 * Runs Mihon extensions behind one call, `call(method, json) -> json`, the protocol of Yorin Server's host and the
 * iOS runtime (docs/flutter-rewrite.md section 5). Every answer is `{"result": ...}` or
 * `{"error": {"code", "message"}}`. Methods:
 * - `repo` `{url}`, `install` (see [ExtensionRegistry.install]), `installed` `{}`, `uninstall` `{pkgName}`,
 *   `sources` `{}`.
 * - `popular`, `latest` `{source, page}`; `search` `{source, page, query, filters?}`: `{mangas, hasNextPage}`.
 * - `filters` `{source}`: [FilterJson]; `search` takes them back.
 * - `details` `{source, manga}`, `chapters` `{source, manga}`, `pages` `{source, chapter}`.
 * - `image` `{source, page}` and `cover` `{source, url}`: unlike the other hosts the bytes stay out of the channel;
 *   the image is downloaded through the source's client to [images] and the answer is `{imageUrl, contentType, path}`.
 * - `preferences` `{source, set?}`: `{preferences, rejected}`.
 * - Aniyomi (anime) extensions install and list like the others (`family: "anime"`); their sources answer the
 *   `anime.*` methods of [AnimeHost].
 */
class ExtensionHost(
    private val registry: ExtensionRegistry,
    private val images: ImageFiles,
    private val settings: SourceSettings? = null,
) {
    private val anime = AnimeHost(registry, settings)

    private val json = Json {
        ignoreUnknownKeys = true
        explicitNulls = false
    }

    /** Runs [method] with the JSON object [args]; never throws. */
    fun call(method: String, args: String): String = try {
        val obj = if (args.isBlank()) {
            JsonObject(emptyMap())
        } else {
            json.parseToJsonElement(args) as? JsonObject ?: throw HostException("badRequest", "arguments must be a JSON object")
        }
        HostJson.result(dispatch(method, obj))
    } catch (e: HostException) {
        HostJson.error(e.code, e.message)
    } catch (e: HttpException) {
        HostJson.error("http", "HTTP ${e.code}")
    } catch (e: IOException) {
        HostJson.error("network", e.message ?: e.javaClass.simpleName)
    } catch (e: SerializationException) {
        HostJson.error("badRequest", e.message)
    } catch (e: Throwable) {
        HostJson.error("failed", "${e.javaClass.simpleName}: ${e.message}")
    }

    private fun dispatch(method: String, args: JsonObject): JsonElement = when (method) {
        "repo" -> registry.repo(args.string("url"))
        "install" -> HostJson.extension(registry.install(args))
        "installed" -> JsonArray(registry.installed().map(HostJson::extension))
        "uninstall" -> {
            registry.uninstall(args.string("pkgName"))
            JsonPrimitive(true)
        }
        "sources" -> JsonArray(
            registry.installed().flatMap { e ->
                e.sources.map { HostJson.source(it, e.pkgName) } + e.animeSources.map { HostJson.animeSource(it, e.pkgName) }
            },
        )
        "popular" -> mangasPage(args) { source, page -> source.getPopularManga(page) }
        "latest" -> mangasPage(args) { source, page ->
            if (!source.supportsLatest) throw HostException("unsupported", "${source.name} has no latest updates")
            source.getLatestUpdates(page)
        }
        "search" -> mangasPage(args) { source, page ->
            val filters = source.getFilterList()
            (args["filters"] as? JsonArray)?.let { FilterJson.apply(filters, it) }
            source.getSearchManga(page, args.stringOrNull("query").orEmpty(), filters)
        }
        "filters" -> FilterJson.encode(catalogue(args).getFilterList())
        "details" -> {
            val source = source(args)
            val manga = HostJson.mangaFrom(args.obj("manga"))
            val update = runBlocking {
                source.getMangaUpdate(manga, emptyList(), fetchDetails = true, fetchChapters = false)
            }
            HostJson.manga(update.manga, manga)
        }
        "chapters" -> {
            val source = source(args)
            val manga = HostJson.mangaFrom(args.obj("manga"))
            val update = runBlocking {
                source.getMangaUpdate(manga, emptyList(), fetchDetails = false, fetchChapters = true)
            }
            JsonArray(
                update.chapters.map { chapter ->
                    if (source is HttpSource) source.prepareNewChapter(chapter, manga)
                    HostJson.chapter(chapter)
                },
            )
        }
        "pages" -> {
            val source = source(args)
            val pages = runBlocking { source.getPageList(HostJson.chapterFrom(args.obj("chapter"))) }
            JsonArray(pages.mapIndexed { i, page -> HostJson.page(i, page) })
        }
        "image" -> image(args)
        "cover" -> cover(args)
        "preferences" -> {
            val source = source(args) as? ConfigurableSource
                ?: throw HostException("unsupported", "the source has no settings")
            val settings = settings ?: throw HostException("unsupported", "settings are not available here")
            settings.preferences(source, args["set"] as? JsonObject)
        }
        else -> if (method.startsWith("anime.")) anime.dispatch(method.removePrefix("anime."), args)
        else throw HostException("unknownMethod", "unknown method $method")
    }

    private fun source(args: JsonObject): Source {
        val id = (args["source"] as? JsonPrimitive)?.content ?: throw HostException("badRequest", "missing source")
        return registry.installed().firstNotNullOfOrNull { e -> e.sources.firstOrNull { it.id.toString() == id } }
            ?: throw HostException("unknownSource", "no source $id")
    }

    private fun catalogue(args: JsonObject): CatalogueSource =
        source(args) as? CatalogueSource ?: throw HostException("unsupported", "not a catalogue source")

    private fun httpSource(args: JsonObject): HttpSource =
        source(args) as? HttpSource ?: throw HostException("unsupported", "not an HTTP source")

    private fun mangasPage(args: JsonObject, load: suspend (CatalogueSource, Int) -> MangasPage): JsonElement {
        val source = catalogue(args)
        val result = runBlocking { load(source, args.int("page") ?: 1) }
        return buildJsonObject {
            put("mangas", JsonArray(result.mangas.map { HostJson.manga(it) }))
            put("hasNextPage", result.hasNextPage)
        }
    }

    private fun image(args: JsonObject): JsonElement {
        val source = httpSource(args)
        val page = HostJson.pageFrom(args.obj("page"))
        return runBlocking {
            val imageUrl = page.imageUrl ?: source.getImageUrl(page).also { page.imageUrl = it }
            images.cached(source.id, imageUrl)?.let { return@runBlocking it.json() }
            source.getImage(page).use { response -> images.save(source.id, imageUrl, response).json() }
        }
    }

    /** A cover as Mihon loads it: `GET url` with the source's headers through its client. */
    private fun cover(args: JsonObject): JsonElement {
        val source = httpSource(args)
        val url = args.string("url")
        return runBlocking {
            images.cached(source.id, url)?.let { return@runBlocking it.json() }
            source.client.newCall(GET(url, source.headers)).awaitSuccess().use { response ->
                images.save(source.id, url, response).json()
            }
        }
    }
}
