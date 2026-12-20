// Adapted from https://github.com/mihonapp/mihon
// Copyright The Mihon Open Source Project, Apache-2.0
package eu.kanade.tachiyomi.network

import android.content.Context
import eu.kanade.tachiyomi.network.interceptor.CloudflareInterceptor
import eu.kanade.tachiyomi.network.interceptor.UncaughtExceptionInterceptor
import eu.kanade.tachiyomi.network.interceptor.UserAgentInterceptor
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import okhttp3.Cache
import okhttp3.OkHttpClient
import java.io.File
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Duration.Companion.seconds

/**
 * The network every extension's `HttpSource.client` starts from: the same public shape as Mihon's
 * (apps/android/core/common/.../NetworkHelper.kt), which extensions link against, without the app's Metro graph and
 * preferences. `client` is native's: the same interceptors in the same order, ending with [CloudflareInterceptor],
 * which solves a Cloudflare challenge in a WebView (extensions built on Keiyoushi's lib refuse to start without it).
 */
class NetworkHelper(
    private val context: Context,
    private val userAgent: () -> String = { DEFAULT_USER_AGENT },
) {

    val cookieJar = AndroidCookieJar()

    /** Native's `@AppCoroutineScope`: where the interceptor shows its toasts. */
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

    val client: OkHttpClient by lazy {
        OkHttpClient.Builder()
            .cookieJar(cookieJar)
            .connectTimeout(30.seconds)
            .readTimeout(30.seconds)
            .callTimeout(2.minutes)
            .cache(Cache(directory = File(context.cacheDir, "network_cache"), maxSize = 5L * 1024 * 1024))
            .addInterceptor(UncaughtExceptionInterceptor())
            .addInterceptor(UserAgentInterceptor(::defaultUserAgentProvider))
            .addInterceptor(CloudflareInterceptor(context, cookieJar, scope, ::defaultUserAgentProvider))
            .build()
    }

    /**
     * @deprecated Since extension-lib 1.5
     */
    @Deprecated("The regular client handles Cloudflare by default")
    @Suppress("UNUSED")
    val cloudflareClient: OkHttpClient get() = client

    fun defaultUserAgentProvider() = userAgent().trim()

    companion object {
        /** Mihon's default (NetworkPreferences.defaultUserAgent). */
        const val DEFAULT_USER_AGENT =
            "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/149.0.0.0 Mobile Safari/537.36"
    }
}
