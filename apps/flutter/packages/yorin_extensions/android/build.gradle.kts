// The Android side of yorin_extensions: runs Mihon extension APKs in ART the way Mihon does
// (docs/flutter-rewrite.md section 5).
//
// The runtime classes extensions link against are Mihon's own Kotlin in apps/android (Apache-2.0), referenced in
// place: `syncMihonSources` copies the listed files into build/ at build time and they compile with this plugin, so
// there is one copy of the source API in the repository. Files that pull in the app's DI (Metro), i18n or
// preferences have small stand-ins under src/main/kotlin/eu/kanade (NetworkHelper, JavaScriptEngine, AppInfo).

import org.jetbrains.kotlin.gradle.dsl.JvmTarget
import org.jetbrains.kotlin.gradle.tasks.KotlinCompile

group = "app.yorin.yorin_extensions"
version = "1.0-SNAPSHOT"

buildscript {
    val kotlinVersion = "2.4.20"
    repositories {
        google()
        mavenCentral()
    }

    dependencies {
        classpath("com.android.tools.build:gradle:9.3.1")
        classpath("org.jetbrains.kotlin:kotlin-gradle-plugin:$kotlinVersion")
        classpath("org.jetbrains.kotlin:kotlin-serialization:$kotlinVersion")
    }
}

// The app resolves this plugin's runtime dependencies with its own repositories, so JitPack (QuickJS, as Mihon's app
// uses it) is added to every project of the build, for that group only.
rootProject.allprojects {
    repositories {
        google()
        mavenCentral()
        maven(url = "https://www.jitpack.io") {
            content { includeGroup("com.github.zhanghai.quickjs-java") }
        }
    }
}

plugins {
    id("com.android.library")
}

apply(plugin = "org.jetbrains.kotlin.plugin.serialization")

/** apps/android, Mihon's sources this plugin compiles in place. */
val mihonRoot: File = projectDir.resolve("../../../../android").canonicalFile

/** The Mihon files the extension runtime needs: the manga source API, its network helpers and the host's rules. */
val mihonMain = listOf(
    "source-api/src/main/kotlin" to listOf(
        "eu/kanade/tachiyomi/source/*.kt",
        "eu/kanade/tachiyomi/source/model/*.kt",
        "eu/kanade/tachiyomi/source/online/*.kt",
        "eu/kanade/tachiyomi/util/JsoupExtensions.kt",
        "eu/kanade/tachiyomi/util/JsonExtensions.kt",
        "eu/kanade/tachiyomi/util/RxExtension.kt",
        // Aniyomi's anime source API and TorrentUtils, which anime extensions link against (the Aniyomi host).
        "eu/kanade/tachiyomi/animesource/**/*.kt",
        "eu/kanade/tachiyomi/torrentutils/**/*.kt",
    ),
    "core/common/src/main/kotlin" to listOf(
        "eu/kanade/tachiyomi/network/AndroidCookieJar.kt",
        "eu/kanade/tachiyomi/network/HttpException.kt",
        "eu/kanade/tachiyomi/network/OkHttpExtensions.kt",
        "eu/kanade/tachiyomi/network/ProgressListener.kt",
        "eu/kanade/tachiyomi/network/ProgressResponseBody.kt",
        "eu/kanade/tachiyomi/network/Requests.kt",
        "eu/kanade/tachiyomi/network/interceptor/RateLimitInterceptor.kt",
        "eu/kanade/tachiyomi/network/interceptor/SpecificHostRateLimitInterceptor.kt",
        "eu/kanade/tachiyomi/network/interceptor/UncaughtExceptionInterceptor.kt",
        "eu/kanade/tachiyomi/network/interceptor/UserAgentInterceptor.kt",
        // The WebView that solves a Cloudflare challenge (CloudflareInterceptor, a stand-in in src/main/kotlin).
        "eu/kanade/tachiyomi/util/system/DeviceUtil.kt",
        "eu/kanade/tachiyomi/util/system/WebViewUtil.kt",
        "mihon/core/common/extensions/JsonObject.kt",
        "tachiyomi/core/common/util/lang/RxCoroutineBridge.kt",
        "tachiyomi/core/common/util/system/LogcatExtensions.kt",
    ),
    "domain/src/main/java" to listOf(
        "eu/kanade/tachiyomi/extension/model/Extension.kt",
        "mihon/domain/extension/model/ContentWarning.kt",
        "mihon/domain/extension/model/ExtensionStore.kt",
        "tachiyomi/domain/source/model/StubSource.kt",
    ),
    "data/src/main/java" to listOf(
        "mihon/data/extension/host/ExtensionFamily.kt",
        "mihon/data/extension/host/ExtensionIndex.kt",
        "mihon/data/extension/host/ExtensionSupport.kt",
        "mihon/data/extension/host/FilterJson.kt",
        "mihon/data/extension/host/RepoRedirects.kt",
        "mihon/data/extension/model/*.kt",
    ),
)

/** Mihon's own test of the shared host rules, run against contracts/fixtures/extension-host. */
val mihonTest = listOf(
    "data/src/test/java" to listOf("mihon/data/extension/host/ExtensionHostFixturesTest.kt"),
)

abstract class SyncMihonSources : DefaultTask() {
    @get:Inject abstract val files: FileSystemOperations

    @get:InputFiles
    @get:PathSensitive(PathSensitivity.RELATIVE)
    abstract val sources: ConfigurableFileCollection

    @get:OutputDirectory abstract val outputDir: DirectoryProperty

    @TaskAction
    fun sync() {
        files.sync {
            from(sources)
            into(outputDir)
        }
    }
}

fun registerMihonSync(name: String, roots: List<Pair<String, List<String>>>) =
    tasks.register<SyncMihonSources>(name) {
        check(mihonRoot.resolve("source-api").isDirectory) { "Mihon's sources are not at $mihonRoot (apps/android)" }
        for ((dir, patterns) in roots) {
            sources.from(fileTree(mihonRoot.resolve(dir)) { include(patterns) })
        }
        outputDir.set(layout.buildDirectory.dir("generated/mihon/$name"))
    }

val syncMihonMain = registerMihonSync("syncMihonMain", mihonMain)
val syncMihonTest = registerMihonSync("syncMihonTest", mihonTest)

android {
    namespace = "app.yorin.yorin_extensions"

    compileSdk = 36

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    sourceSets {
        getByName("main") {
            java.srcDirs("src/main/kotlin")
        }
        getByName("test") {
            java.srcDirs("src/test/kotlin")
        }
    }

    defaultConfig {
        minSdk = 24
        consumerProguardFiles("consumer-rules.pro")
    }

    testOptions {
        unitTests {
            isReturnDefaultValues = true
            all {
                it.useJUnitPlatform()
                val fixtures = mihonRoot.resolve("../../contracts/fixtures/extension-host").canonicalPath
                it.systemProperty("yorin.extensionHost.fixtures", fixtures)
                it.inputs.dir(fixtures).withPropertyName("extensionHostFixtures")
                it.testLogging {
                    events("passed", "skipped", "failed")
                    exceptionFormat = org.gradle.api.tasks.testing.logging.TestExceptionFormat.FULL
                }
            }
        }
    }
}

androidComponents {
    onVariants { variant ->
        variant.sources.java?.addGeneratedSourceDirectory(syncMihonMain, SyncMihonSources::outputDir)
        (variant as? com.android.build.api.variant.HasUnitTest)?.unitTest?.sources?.java?.addGeneratedSourceDirectory(syncMihonTest, SyncMihonSources::outputDir)
    }
}

tasks.withType<KotlinCompile>().configureEach {
    compilerOptions {
        jvmTarget.set(JvmTarget.JVM_17)
        freeCompilerArgs.addAll(
            "-opt-in=kotlinx.coroutines.ExperimentalCoroutinesApi",
            "-opt-in=kotlinx.serialization.ExperimentalSerializationApi",
        )
    }
}

// Versions as apps/android/gradle/libs.versions.toml. These are `api`: extensions link against them through the
// app's class loader, so they must be in the APK whether or not Yorin's own code uses them.
dependencies {
    api("org.jetbrains.kotlinx:kotlinx-coroutines-core:1.11.0")
    api("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.11.0")
    api("org.jetbrains.kotlinx:kotlinx-serialization-json:1.12.0")
    api("org.jetbrains.kotlinx:kotlinx-serialization-json-okio:1.12.0")
    api("org.jetbrains.kotlinx:kotlinx-serialization-protobuf:1.12.0")
    // Mihon has 5.5.1, whose AAR metadata asks for compile SDK 37; Flutter apps compile against 36 for now.
    api("com.squareup.okhttp3:okhttp:5.3.2")
    // The rest of what native's core/common exposes to extensions (core/common/build.gradle.kts `api`): Keiyoushi's
    // client builder links okhttp3.brotli.BrotliInterceptor, others use DNS over HTTPS and the logging interceptor.
    api("com.squareup.okhttp3:okhttp-brotli:5.3.2")
    api("com.squareup.okhttp3:okhttp-dnsoverhttps:5.3.2")
    api("com.squareup.okhttp3:logging-interceptor:5.3.2")
    api("com.squareup.okhttp3:okhttp-zstd:5.3.2")
    api("com.squareup.okio:okio:3.18.2")
    api("org.jsoup:jsoup:1.24.1")
    api("io.reactivex:rxjava:1.3.8")
    api("uy.kohesive.injekt:injekt-core:1.16.1")
    api("androidx.preference:preference-ktx:1.2.1")
    // CloudflareInterceptor's WebView (isolated-world message listener, user agent metadata).
    api("androidx.webkit:webkit:1.18.0")
    api("androidx.core:core-ktx:1.17.0")
    // Aniyomi's HttpServer (anime extensions subclass it) and the logging its source API uses.
    api("org.nanohttpd:nanohttpd:2.3.1")
    api("com.squareup.logcat:logcat:0.4")
    api("com.github.zhanghai.quickjs-java:quickjs-android:547f5b1597")
    // FilterList's @Stable, without the Compose runtime.
    implementation("androidx.compose.runtime:runtime-annotation:1.13.0-rc01")

    testImplementation("org.junit.jupiter:junit-jupiter:6.1.3")
    testImplementation("io.kotest:kotest-assertions-core:6.2.6")
    testImplementation("org.jetbrains.kotlin:kotlin-test")
    testRuntimeOnly("org.junit.platform:junit-platform-launcher")
}
