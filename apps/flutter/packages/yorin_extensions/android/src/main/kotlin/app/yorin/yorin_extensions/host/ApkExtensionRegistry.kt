package app.yorin.yorin_extensions.host

import android.content.Context
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.os.Build
import eu.kanade.tachiyomi.network.NetworkHelper
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import kotlinx.serialization.protobuf.ProtoBuf
import mihon.data.extension.host.ExtensionFamily
import mihon.data.extension.host.ExtensionIndex
import mihon.data.extension.host.ExtensionSupport
import mihon.data.extension.host.RepoRedirects
import mihon.domain.extension.model.ContentWarning
import okhttp3.OkHttpClient
import okhttp3.Request
import java.io.File
import java.io.IOException
import java.security.MessageDigest

/**
 * Mihon extension APKs installed privately, loaded in ART the way Mihon's `ExtensionLoader` does: the APK is checked
 * ([ExtensionSupport]: lib version, signature, trust, content warning), copied read-only to `filesDir/exts/<pkg>.ext`
 * (Mihon's own folder, so extensions installed by the native app carry over; Android 14 refuses writable dex files)
 * and its source classes are created in their own class loader ([extensionClassLoader]).
 *
 * Trust is decided when an APK is installed (the caller passes the repository's signing keys or a trusted
 * `pkg:versionCode:signature`); APKs already in the private folder are loaded when signed and of a supported lib.
 */
class ApkExtensionRegistry(
    private val context: Context,
    private val network: NetworkHelper,
    private val events: (JsonObject) -> Unit,
) : ExtensionRegistry {

    private val extsDir = File(context.filesDir, "exts")
    private val loaded = LinkedHashMap<String, LoadedExtension>()
    private var started = false

    @Synchronized
    override fun installed(): List<LoadedExtension> {
        if (!started) {
            started = true
            extsDir.listFiles { f -> f.isFile && f.extension == EXT }?.sortedBy { it.name }?.forEach { file ->
                try {
                    if (file.canWrite()) file.setReadOnly()
                    val ext = load(file, packageInfo(file), allowedContentWarnings = null, trust = { true })
                    loaded[ext.pkgName] = ext
                } catch (e: Throwable) {
                    log("warn", "${file.name} was not loaded: ${describe(e)}")
                }
            }
        }
        return loaded.values.toList()
    }

    /**
     * The download runs outside the registry's lock, so the sources of installed extensions keep answering while an
     * APK downloads; the checks, the copy and the load hold it.
     */
    override fun install(args: JsonObject): LoadedExtension {
        val signingKeys = args.strings("signingKeys")
        val trusted = args.strings("trustedExtensions").toSet()
        val allowed = (args["allowedContentWarnings"] as? JsonArray)?.map { e ->
            val name = (e as? JsonPrimitive)?.content
            ContentWarning.entries.firstOrNull { it.name == name } ?: throw HostException("badRequest", "unknown content warning")
        }?.toSet()

        val tmp = File.createTempFile("extension", ".apk", context.cacheDir)
        try {
            val path = args.stringOrNull("path")
            event("downloading", args.stringOrNull("pkgName"))
            if (path != null) File(path).copyTo(tmp, overwrite = true) else tmp.writeBytes(fetch(args.string("apkUrl")))
            return synchronized(this) { installDownloaded(tmp, args, signingKeys, trusted, allowed) }
        } finally {
            tmp.delete()
        }
    }

    private fun installDownloaded(
        tmp: File,
        args: JsonObject,
        signingKeys: List<String>,
        trusted: Set<String>,
        allowed: Set<ContentWarning>?,
    ): LoadedExtension {
        installed()
        val info = packageInfo(tmp)
        args.stringOrNull("pkgName")?.let {
            if (it != info.packageName) throw HostException("malformed", "the APK is ${info.packageName}, not $it")
        }
        val signatures = signatures(info)
        loaded[info.packageName]?.let { current ->
            if (!signatures.containsAll(current.signatures)) {
                throw HostException("untrusted", "the update is not signed like the installed ${info.packageName}")
            }
            if (versionCode(info) < current.versionCode) {
                throw HostException("downgrade", "the installed version of ${info.packageName} is newer")
            }
        }
        // Checked before the copy, so a refused APK never reaches the private folder. Its classes are loaded only
        // from there: Android 14 refuses dex files that are writable.
        check(info, allowed) {
            ExtensionSupport.isTrusted(info.packageName, versionCode(info), signatures, signingKeys, trusted)
        }

        extsDir.mkdirs()
        val target = File(extsDir, "${info.packageName}.$EXT")
        val staged = File(extsDir, "${target.name}.part")
        try {
            tmp.copyTo(staged, overwrite = true)
            staged.setReadOnly()
            if (!staged.renameTo(target)) throw IOException("cannot replace ${target.name}")
        } finally {
            staged.delete()
        }
        val ext = load(target, packageInfo(target), allowed) { true }
        loaded[ext.pkgName] = ext
        event("installed", ext.pkgName)
        return ext
    }

    @Synchronized
    override fun uninstall(pkgName: String) {
        installed()
        loaded.remove(pkgName) ?: throw HostException("notInstalled", "$pkgName is not installed")
        File(extsDir, "$pkgName.$EXT").delete()
    }

    override fun repo(url: String): JsonElement {
        val (store, extensions) = try {
            runBlocking { ExtensionIndex.resolve(HostServices.json, ProtoBuf, url, ::get) }
        } catch (e: RepoRedirects.FetchException) {
            throw HostException(e.code, e.message ?: e.code)
        } catch (e: IllegalArgumentException) {
            throw HostException("badRepository", e.message ?: "not an extension repository")
        }
        return RepoJson.repository(store, extensions)
    }

    private class Checked(
        val family: ExtensionFamily,
        val name: String,
        val sourceClass: String,
        val libVersion: Double,
        val contentWarning: String,
    )

    private fun load(
        file: File,
        info: PackageInfo,
        allowedContentWarnings: Set<ContentWarning>?,
        trust: () -> Boolean,
    ): LoadedExtension {
        val checked = check(info, allowedContentWarnings, trust)
        val loader = extensionClassLoader(file.absolutePath, javaClass.classLoader!!)
        val anime = checked.family == ExtensionFamily.ANIME
        // Throwable: a source built against API this app lacks fails with a LinkageError.
        val sources = try {
            if (anime) emptyList() else SourceClasses.instantiate(info.packageName, checked.sourceClass, loader)
        } catch (e: Throwable) {
            throw HostException("failed", "cannot load ${info.packageName}: ${describe(e)}")
        }
        val animeSources = try {
            if (anime) SourceClasses.instantiateAnime(info.packageName, checked.sourceClass, loader) else emptyList()
        } catch (e: Throwable) {
            throw HostException("failed", "cannot load ${info.packageName}: ${describe(e)}")
        }
        return LoadedExtension(
            pkgName = info.packageName,
            name = checked.name,
            versionName = info.versionName.orEmpty(),
            versionCode = versionCode(info),
            libVersion = checked.libVersion,
            contentWarning = checked.contentWarning,
            signatures = signatures(info),
            sources = sources,
            family = checked.family.code,
            animeSources = animeSources,
        )
    }

    /** Mihon's checks before any class is loaded ([ExtensionSupport.check]); throws the refusal's reason code. */
    private fun check(info: PackageInfo, allowedContentWarnings: Set<ContentWarning>?, trust: () -> Boolean): Checked {
        val appInfo = info.applicationInfo ?: throw HostException("malformed", "${info.packageName} has no application")
        val features = info.reqFeatures.orEmpty().mapNotNull { it.name }
        val family = ExtensionFamily.ofFeatures(features)
            ?: throw HostException("malformed", "${info.packageName} is not a Mihon or Aniyomi extension")
        val keys = family.keys
        val meta = appInfo.metaData
        val metadata = meta?.let {
            ExtensionSupport.Metadata(
                // Aniyomi reads its lib as an int.
                extensionLib = if (family == ExtensionFamily.ANIME) {
                    it.getInt(keys.extensionLib).toFloat()
                } else {
                    it.getFloat(keys.extensionLib)
                },
                sourceClass = it.getString(keys.sourceClass),
                nsfw = it.getInt(keys.nsfw),
                contentWarning = it.takeIf { m -> m.containsKey(keys.contentWarning) }?.getInt(keys.contentWarning),
            )
        }
        val signatures = signatures(info)
        val verdict = ExtensionSupport.check(metadata, info.versionName, signatures, trust, allowedContentWarnings, family)
        if (!verdict.supported) {
            val detail = when (verdict.reason) {
                ExtensionSupport.Reason.UnsupportedLibVersion ->
                    "extension lib ${verdict.libVersion}; supported: ${ExtensionSupport.supportedLibVersions(family).joinToString()}"
                ExtensionSupport.Reason.Untrusted -> "signer ${signatures.last()} is not trusted"
                else -> verdict.reason.code
            }
            throw HostException(verdict.reason.code, detail)
        }
        val name = meta?.getString(keys.name)
            ?: context.packageManager.getApplicationLabel(appInfo).toString().removePrefix(keys.labelPrefix)
        return Checked(family, name, metadata!!.sourceClass!!, verdict.libVersion ?: 0.0, verdict.contentWarning.name)
    }

    private fun packageInfo(file: File): PackageInfo {
        val info = context.packageManager.getPackageArchiveInfo(file.absolutePath, PACKAGE_FLAGS)
            ?: throw HostException("malformed", "${file.name} is not an APK")
        // getPackageArchiveInfo leaves the paths unset on Android 13+.
        info.applicationInfo?.apply {
            if (sourceDir == null) sourceDir = file.absolutePath
            if (publicSourceDir == null) publicSourceDir = file.absolutePath
        }
        return info
    }

    /** One request without redirects; [RepoRedirects] follows them (at most 5, never https to http). */
    private val noRedirects: OkHttpClient by lazy {
        network.client.newBuilder().followRedirects(false).followSslRedirects(false).build()
    }

    private suspend fun get(url: String): RepoRedirects.Answer {
        val request = Request.Builder().url(url).header("User-Agent", network.defaultUserAgentProvider()).build()
        return noRedirects.newCall(request).execute().use {
            RepoRedirects.Answer(it.code, it.header("Location"), it.body.bytes())
        }
    }

    private fun fetch(url: String): ByteArray = try {
        runBlocking { RepoRedirects.fetch(url, ::get) }
    } catch (e: RepoRedirects.FetchException) {
        throw HostException(e.code, e.message ?: e.code)
    }

    private fun event(stage: String, pkgName: String?) = events(
        buildJsonObject {
            put("type", "install")
            put("stage", stage)
            put("pkgName", pkgName)
        },
    )

    private fun log(level: String, message: String) = events(
        buildJsonObject {
            put("type", "log")
            put("level", level)
            put("message", message)
        },
    )

    private fun describe(e: Throwable): String {
        var t = e
        while ((t is java.lang.reflect.InvocationTargetException || t is ExceptionInInitializerError) && t.cause != null) {
            t = t.cause!!
        }
        if (t is HostException) return t.message.orEmpty()
        val at = t.stackTrace.firstOrNull()?.let { " at ${it.className}.${it.methodName}" }.orEmpty()
        return "${t.javaClass.simpleName}: ${t.message}$at"
    }

    private companion object {
        const val EXT = "ext"

        @Suppress("DEPRECATION")
        val PACKAGE_FLAGS = PackageManager.GET_CONFIGURATIONS or
            PackageManager.GET_META_DATA or
            PackageManager.GET_SIGNATURES or
            (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) PackageManager.GET_SIGNING_CERTIFICATES else 0)

        fun versionCode(info: PackageInfo): Long =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) info.longVersionCode else @Suppress("DEPRECATION") info.versionCode.toLong()

        /** SHA-256 of each signing certificate, as Mihon's `ExtensionLoader.getSignatures`. */
        fun signatures(info: PackageInfo): List<String> {
            val certificates = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                val signing = info.signingInfo
                when {
                    signing == null -> null
                    signing.hasMultipleSigners() -> signing.apkContentsSigners
                    else -> signing.signingCertificateHistory
                }
            } else {
                @Suppress("DEPRECATION")
                info.signatures
            }
            return certificates.orEmpty().map { sig ->
                MessageDigest.getInstance("SHA-256").digest(sig.toByteArray()).joinToString("") { "%02x".format(it) }
            }
        }
    }
}
