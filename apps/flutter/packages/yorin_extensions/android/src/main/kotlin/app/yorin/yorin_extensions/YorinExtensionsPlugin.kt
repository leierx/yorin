package app.yorin.yorin_extensions

import android.app.Application
import android.os.Handler
import android.os.Looper
import app.yorin.yorin_extensions.cloudstream.CloudStreamChannel
import app.yorin.yorin_extensions.host.ApkExtensionRegistry
import app.yorin.yorin_extensions.host.ExtensionHost
import app.yorin.yorin_extensions.host.HostJson
import app.yorin.yorin_extensions.host.HostServices
import app.yorin.yorin_extensions.host.ImageFiles
import app.yorin.yorin_extensions.host.HostHttp
import app.yorin.yorin_extensions.host.PreferencesJson
import app.yorin.yorin_extensions.host.SourcePreferenceFiles
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.serialization.json.JsonObject
import java.io.File
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.RejectedExecutionException

/**
 * The Mihon extension host behind two channels: `yorin/extensions` (method `call`, arguments `{method, json}`,
 * answering the host's JSON string, [ExtensionHost]) and `yorin/extensions/events` (JSON strings: install progress
 * and log lines). Calls run on a small pool: extensions block on the network.
 *
 * The host is one per process, whatever the number of Flutter engines: extensions are loaded once, into one class
 * loader each, and Injekt is process-wide.
 */
class YorinExtensionsPlugin : FlutterPlugin, MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private lateinit var channel: MethodChannel
    private lateinit var eventChannel: EventChannel
    private lateinit var executor: ExecutorService
    private lateinit var networkExecutor: ExecutorService
    private val main = Handler(Looper.getMainLooper())
    private var sink: EventChannel.EventSink? = null
    private lateinit var application: Application
    private var cloudStream: CloudStreamChannel? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        application = binding.applicationContext as Application
        app.yorin.yorin_extensions.host.ExtensionCrashGuard.install()
        executor = Executors.newFixedThreadPool(4)
        // Calls that wait on the network (requests, covers, an extension's own calls, installs): a challenged site holds
        // its thread for the 20 s the WebView solver takes, which must not keep the listing calls above from running.
        networkExecutor = Executors.newCachedThreadPool { runnable -> Thread(runnable, "yorin-extensions-net").apply { isDaemon = true } }
        channel = MethodChannel(binding.binaryMessenger, "yorin/extensions").also { it.setMethodCallHandler(this) }
        eventChannel = EventChannel(binding.binaryMessenger, "yorin/extensions/events").also { it.setStreamHandler(this) }
        // The CloudStream add-on (docs/cloudstream-companion.md): its own channel, apart from the extension host.
        cloudStream = CloudStreamChannel(application, binding.binaryMessenger, networkExecutor)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
        cloudStream?.detach()
        cloudStream = null
        detach(emitter)
        sink = null
        executor.shutdown()
        networkExecutor.shutdown()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "call") return result.notImplemented()
        val method = call.argument<String>("method") ?: return result.error("badRequest", "missing method", null)
        val json = call.argument<String>("json").orEmpty()
        try {
            (if (method in LISTING_CALLS) executor else networkExecutor).execute {
                // ExtensionHost.call never throws, but starting the host can: the call must still be answered.
                val answer = try {
                    host(application, emitter).call(method, json)
                } catch (e: Throwable) {
                    HostJson.error("failed", "the extension host did not start: ${e.javaClass.simpleName}: ${e.message}")
                }
                main.post { result.success(answer) }
            }
        } catch (_: RejectedExecutionException) {
            result.success(HostJson.error("failed", "the extension host is shutting down"))
        }
    }

    private val emitter: (JsonObject) -> Unit = ::emit

    private fun emit(event: JsonObject) {
        val text = event.toString()
        main.post { sink?.success(text) }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        sink = events
    }

    override fun onCancel(arguments: Any?) {
        sink = null
    }

    private companion object {
        /** Calls that only read or change what is installed; the others may wait on the network. */
        private val LISTING_CALLS = setOf(
            "configure", "installed", "sources", "trust", "uninstall", "appInfo", "sourceSettings", "restoreSourcePreferences",
        )

        private var host: ExtensionHost? = null
        private val listeners = mutableListOf<(JsonObject) -> Unit>()

        /** The process's host, started by the first call; [emit] receives its events while its engine is attached. */
        @Synchronized
        fun host(application: Application, emit: (JsonObject) -> Unit): ExtensionHost {
            if (emit !in listeners) listeners += emit
            return host ?: run {
                val network = HostServices.install(application)
                val images = ImageFiles(File(application.cacheDir, "yorin_extensions/images"))
                images.trim(IMAGE_CACHE_BYTES)
                ExtensionHost(
                    registry = ApkExtensionRegistry(application, network, events = { event -> broadcast(event) }),
                    images = images,
                    settings = PreferencesJson(application),
                    sourceFiles = SourcePreferenceFiles(application),
                    http = HostHttp(network),
                ).also { host = it }
            }
        }

        @Synchronized
        fun detach(emit: (JsonObject) -> Unit) {
            listeners.remove(emit)
        }

        private fun broadcast(event: JsonObject) {
            val targets = synchronized(this) { listeners.toList() }
            targets.forEach { it(event) }
        }

        /** Page and cover files kept between launches; older ones are removed when the host starts. */
        const val IMAGE_CACHE_BYTES = 256L * 1024 * 1024
    }
}
