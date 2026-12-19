# yorin_extensions

Mihon extensions for the Flutter app, through the extension host protocol `call(method, json) -> json` that Yorin
Server and the iOS on-device runtime already speak (`docs/flutter-rewrite.md` section 5).

- Dart: `ExtensionHost` (`call`, `events`), `MethodChannelExtensionHost` over the channels `yorin/extensions`
  (method `call`, arguments `{method, json}`, answering a JSON string) and `yorin/extensions/events`.
- Android (`android/`): loads extension APKs in ART as Mihon does (private copies in `filesDir/exts`, read-only,
  one `DelegateLastClassLoader` each). Mihon's source API, network helpers and host rules are compiled from
  `apps/android` in place (`syncMihonMain` in `android/build.gradle.kts`), not copied. `image` and `cover` download
  through the source's client into the cache and answer `{imageUrl, contentType, path}`; that folder is trimmed to
  256 MB (least recently used first) when the host starts. One host per process, whatever the number of engines.
- iOS (`ios/`): a stub answering every call with `unsupported` until the on-device runtime moves in.

Tests: `flutter test` here (the channel client) and `./gradlew :yorin_extensions:testDebugUnitTest` from
`apps/flutter/android` (the host's JSON layer, a test extension, and Mihon's `extension-host` fixtures test).
