package app.yorin.flutter

import android.annotation.TargetApi
import android.app.PictureInPictureParams
import android.app.UiModeManager
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.OpenableColumns
import android.os.StatFs
import android.util.Base64
import android.util.Rational
import android.view.WindowManager
import androidx.core.view.WindowCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** A FragmentActivity so local_auth can show the biometric prompt. */
class MainActivity : FlutterFragmentActivity() {
    private var pipChannel: MethodChannel? = null
    private var autoPip = false
    private var pipAspect = 16.0 / 9.0

    override fun onCreate(savedInstanceState: Bundle?) {
        // Before super: app_links reads the launch intent when the engine attaches.
        intent?.let { intent = deepLinked(openedFileAsPath(it)) }
        super.onCreate(savedInstanceState)
        drawEdgeToEdge()
    }

    /**
     * The app draws behind both system bars, as on iOS: transparent bars, no contrast scrim. Flutter's activity
     * paints a 25 % black status bar by default, and some skins (MIUI/HyperOS) add their own scrim unless the
     * contrast enforcement is off. The icons' brightness comes from Dart (`appSystemBarStyle`).
     */
    private fun drawEdgeToEdge() {
        WindowCompat.setDecorFitsSystemWindows(window, false)
        @Suppress("DEPRECATION")
        window.statusBarColor = Color.TRANSPARENT
        @Suppress("DEPRECATION")
        window.navigationBarColor = Color.TRANSPARENT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.isStatusBarContrastEnforced = false
            window.isNavigationBarContrastEnforced = false
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            window.attributes = window.attributes.apply {
                layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(deepLinked(openedFileAsPath(intent)))
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, PLATFORM_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "isTelevision" -> result.success(isTelevision())
                else -> result.notImplemented()
            }
        }
        // Free space for the torrent cache and downloads (Dart `ChannelFreeSpace`).
        MethodChannel(messenger, STORAGE_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "freeBytes" -> result.success(StatFs(filesDir.absolutePath).availableBytes)
                else -> result.notImplemented()
            }
        }
        // The one-time import from the native Android app: values it encrypted with its Keystore key
        // (`MediaSettingsStore.AndroidKeystoreSecretCipher`). Only decrypts; never creates a key.
        MethodChannel(messenger, LEGACY_IMPORT_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "decryptKeystore" -> {
                    val alias = call.argument<String>("alias")
                    val data = call.argument<String>("data")
                    result.success(if (alias == null || data == null) null else decryptKeystore(alias, data))
                }
                else -> result.notImplemented()
            }
        }
        // The home screen icon picker (Dart `ChannelAppIconPort`): activity-aliases, see AppIconChannel.kt.
        AppIconChannel.attach(applicationContext, MethodChannel(messenger, APP_ICON_CHANNEL))
        // Picture in Picture (Dart `ChannelPictureInPicture`).
        pipChannel = MethodChannel(messenger, PIP_CHANNEL).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "isAvailable" -> result.success(pipAvailable())
                    "enter" -> {
                        pipAspect = call.argument<Double>("aspectRatio") ?: pipAspect
                        result.success(enterPip())
                    }
                    "setAutomatic" -> {
                        autoPip = call.argument<Boolean>("on") ?: false
                        pipAspect = call.argument<Double>("aspectRatio") ?: pipAspect
                        applyPipParams()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
        // Background audio with the lock-screen and notification controls (Dart `ChannelBackgroundPlayback`).
        PlaybackBridge.attach(applicationContext, MethodChannel(messenger, BACKGROUND_CHANNEL))
        // Account sign-in in a Custom Tab (Dart `channelWebAuthenticate`), see WebAuth.kt.
        WebAuth.attach(this, MethodChannel(messenger, WEB_AUTH_CHANNEL))
    }

    override fun onPause() {
        super.onPause()
        WebAuth.hostPaused()
    }

    override fun onResume() {
        super.onResume()
        WebAuth.hostResumed()
    }

    override fun onDestroy() {
        if (isFinishing) PlaybackBridge.stop(applicationContext)
        super.onDestroy()
    }

    /** A TV by its UI mode, or by the leanback feature (some boxes report a normal UI mode). */
    private fun isTelevision(): Boolean {
        val uiMode = getSystemService(UiModeManager::class.java)?.currentModeType
        return uiMode == Configuration.UI_MODE_TYPE_TELEVISION ||
            packageManager.hasSystemFeature(PackageManager.FEATURE_LEANBACK)
    }

    // MARK: Opened files

    /**
     * A backup opened from a file manager or another app ("Open backup files", as the native app's MainActivity
     * registers it) arrives as a `content://` URI Dart can't read: it is copied to `cache/opened/<name>` and the
     * intent carries that file's URI instead, which `parseExternalLink` turns into a restore. Anything else, or a
     * copy that fails, passes through unchanged.
     */
    private fun openedFileAsPath(intent: Intent): Intent {
        val uri = intent.data ?: return intent
        if (intent.action != Intent.ACTION_VIEW || uri.scheme != "content") return intent
        return try {
            val name = displayName(uri) ?: uri.lastPathSegment ?: return intent
            if (!OPENED_EXTENSIONS.any { name.lowercase().endsWith(".$it") }) return intent
            val folder = File(cacheDir, "opened").apply { mkdirs() }
            val file = File(folder, name.replace('/', '_'))
            contentResolver.openInputStream(uri)?.use { input ->
                file.outputStream().use { output -> input.copyTo(output) }
            } ?: return intent
            Intent(intent).setData(Uri.fromFile(file))
        } catch (error: Exception) {
            intent
        }
    }

    /** Search and settings intents (see [DeepLinks]) become a link Dart opens; others pass through. */
    private fun deepLinked(intent: Intent): Intent {
        val scheme = packageManager.getApplicationInfo(packageName, PackageManager.GET_META_DATA)
            .metaData?.getString("app.yorin.URL_SCHEME") ?: return intent
        return DeepLinks.translate(intent, scheme)
    }

    private fun displayName(uri: Uri): String? =
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
            if (cursor.moveToFirst()) cursor.getString(0) else null
        }

    // MARK: Legacy import

    private fun decryptKeystore(alias: String, data: String): String? = try {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        val key: SecretKey? = (store.getEntry(alias, null) as? KeyStore.SecretKeyEntry)?.secretKey
        if (key == null) {
            null
        } else {
            val bytes = Base64.decode(data, Base64.DEFAULT)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, bytes, 0, 12))
            String(cipher.doFinal(bytes, 12, bytes.size - 12), Charsets.UTF_8)
        }
    } catch (error: Exception) {
        null
    }

    // MARK: Picture in Picture

    private fun pipAvailable(): Boolean =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE) &&
            !isTelevision()

    @TargetApi(Build.VERSION_CODES.O)
    private fun pipParams(): PictureInPictureParams? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return null
        val ratio = pipAspect.coerceIn(100.0 / 239.0, 2.39)
        val builder = PictureInPictureParams.Builder().setAspectRatio(Rational((ratio * 1000).toInt(), 1000))
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) builder.setAutoEnterEnabled(autoPip)
        return builder.build()
    }

    @TargetApi(Build.VERSION_CODES.O)
    private fun applyPipParams() {
        if (!pipAvailable()) return
        val params = pipParams() ?: return
        try {
            setPictureInPictureParams(params)
        } catch (error: IllegalStateException) {
            // Not resumed; the next call sets them.
        }
    }

    @TargetApi(Build.VERSION_CODES.O)
    private fun enterPip(): Boolean {
        if (!pipAvailable()) return false
        val params = pipParams() ?: return false
        return try {
            enterPictureInPictureMode(params)
        } catch (error: IllegalStateException) {
            false
        }
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        // Android 12 and later enter by themselves (setAutoEnterEnabled).
        if (autoPip && Build.VERSION.SDK_INT < Build.VERSION_CODES.S) enterPip()
    }

    @TargetApi(Build.VERSION_CODES.O)
    override fun onPictureInPictureModeChanged(isInPictureInPictureMode: Boolean, newConfig: Configuration) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        pipChannel?.invokeMethod("changed", mapOf("active" to isInPictureInPictureMode))
    }

    private companion object {
        const val PLATFORM_CHANNEL = "yorin/platform"
        const val STORAGE_CHANNEL = "app.yorin/storage"
        const val LEGACY_IMPORT_CHANNEL = "app.yorin/legacy_import"
        /** Opened files copied for Dart (`backupExtensions` in external_links.dart). */
        private val OPENED_EXTENSIONS = listOf("tachibk")
        const val APP_ICON_CHANNEL = "app.yorin/app_icon"
        const val PIP_CHANNEL = "yorin/player_pip"
        const val BACKGROUND_CHANNEL = "yorin/player_background"
        const val WEB_AUTH_CHANNEL = "app.yorin/web_auth"
    }
}
