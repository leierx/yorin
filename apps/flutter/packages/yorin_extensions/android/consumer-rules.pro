# Extensions are loaded at runtime and link against these by name: R8 must keep them in a release build of the app
# (as apps/android/app/proguard-rules.pro and apps/android/source-api/consumer-proguard.pro do for Mihon).
-keepattributes Signature, *Annotation*, InnerClasses
-keep,allowshrinking class * extends uy.kohesive.injekt.api.FullTypeReference

-keep class eu.kanade.tachiyomi.source.** { public protected *; }
-keep class eu.kanade.tachiyomi.animesource.** { public protected *; }
-keep class eu.kanade.tachiyomi.torrentutils.** { public protected *; }
-keep class eu.kanade.tachiyomi.network.** { public protected *; }
-keep class eu.kanade.tachiyomi.util.** { public protected *; }
-keep class eu.kanade.tachiyomi.AppInfo { public protected *; }
-keep class tachiyomi.core.common.util.lang.** { public protected *; }
-keep class mihon.core.common.extensions.** { public protected *; }

-keep,allowoptimization class androidx.preference.** { public protected *; }
-keep,allowoptimization class kotlin.** { public protected *; }
-keep,allowoptimization class kotlinx.coroutines.** { public protected *; }
-keep,allowoptimization class kotlinx.serialization.** { public protected *; }
-keep,allowoptimization class okhttp3.** { public protected *; }
-keep,allowoptimization class okio.** { public protected *; }
-keep,allowoptimization class org.jsoup.** { public protected *; }
-keep,allowoptimization class rx.** { public protected *; }
-keep,allowoptimization class app.cash.quickjs.** { public protected *; }
-keep,allowoptimization class fi.iki.elonen.** { public protected *; }
-keep,allowoptimization class uy.kohesive.injekt.** { public protected *; }

-keep,includedescriptorclasses class eu.kanade.**$$serializer { *; }
-keepclassmembers class eu.kanade.** { *** Companion; }
-keepclasseswithmembers class eu.kanade.** { kotlinx.serialization.KSerializer serializer(...); }
-dontwarn sun.misc.**
