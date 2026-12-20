# Flutter app: plan to reach 1:1 with the native iPhone app

The goal is that the Flutter app (`apps/flutter`) looks, behaves and works exactly like the native iPhone app
(`apps/ios`, latest `main`), on every screen. The only things allowed to differ are Flutter's smoother transitions and
animations. The native code is the specification. Where the code is unclear, the app running on the simulator decides.

## What the maintainer reported (16 Dec 2026)

| # | Area | Problem | Expected |
|---|------|---------|----------|
| 1 | Shell | Tapping the current tab again does nothing | It pops to the tab's root (for example from Settings › Sources back to Settings), and a second tap scrolls to the top, as `TabView` does |
| 2 | Library | The glass header is two separate pieces (the top bar and the category row) | One glass piece, as on iOS |
| 3 | Library (Manga) | The top bar gets a background when you scroll | No background, as on iOS |
| 4 | Browse › Customize | WebView is missing, and the page is not quite the same | The same options, including WebView |
| 5 | Reader | Options and behaviour differ | Every option, gesture and behaviour exactly as on iOS |
| 6 | Sources | Sources and repositories can't be added the way iOS adds them | The Add sheet, Mihon, Aniyomi, CloudStream and Stremio repositories and add-ons, and extensions on the device (new on `main`) |
| 7 | Streaming | Torrentio says it can't find streams, and movies don't play | Stream lists and playback work as on iOS: Stremio add-ons, debrid and torrents |
| 8 | Settings | No spacing between some elements (the search bar and the Yorin account card) | Spacing exactly as on iOS |
| 9 | Account | Signing in to the Yorin account fails | It works: same backend and config as iOS, with the config supplied at build time and never committed |

## Known from the simulator comparison

- Settings › Sources: the extension runtime toggle and the Runtime row.
- Not compared yet:
  - The video player (controls, tracks, speed, episodes).
  - Native onboarding.
  - Books.
- New on `main` since the rewrite started:
  - Discord Rich Presence (Settings › Discord).
  - The Contributors page (Settings › About).
  - Aniyomi sources that behave like Mihon sources.
  - Mihon extensions running on the iPhone.

## How the work runs

Each round runs these steps:
1. **Audit by area.** Read the native Swift for an area screen by screen and compare it with the Flutter code. List every
   missing option, behaviour, gesture, flow or visual difference, with the native file and line it comes from.
2. **Fix by area.** Port each difference faithfully and add a test for it. Run `flutter analyze` only.
3. **Check on the simulator with real data.** Add the real repositories and add-ons, then open sources, chapters,
   streams and playback in both apps, and add whatever this finds to the next round.

When a round finds nothing new, run the full `flutter test` and a release build, then install the build on the
iPhone.

## Areas

| Area | Contents |
|------|----------|
| shell | Tabs, re-tap, scroll to top, swipe back, bars, sheets, menus and haptics |
| library | Header, categories, filter, sort and display options, selection, updates |
| browse | Sources, Customize Browse, WebView, Latest and Popular, global search |
| extensions | Adding sources and repositories: Mihon, Aniyomi, CloudStream, Stremio, Suwayomi and Jellyfin, plus extensions on the device |
| details | Manga and anime details, chapters and episodes, tracking, share |
| reader | Every reader setting, tap zones, paged, webtoon and continuous modes, zoom, page menu, chapter transitions |
| player | Streams list, Torrentio and debrid, playback, tracks, subtitles, speed, PiP |
| settings | Every page, spacing, Discord, Contributors |
| account | Yorin account sign-in, sync, backup |
| search and recents | Search, Recents, History, Updates |
| media and novels | Movies and TV, Books, Novels |

## Reference for extensions

The native work in release 0.22.23 (main, merged as `a809e11af`) is tested and works. Copy it exactly, don't redesign it: Yorin Server's extension host for Mihon, CloudStream and Aniyomi repositories, Stremio import, and the new Keiyoushi `index.json` format. Public builds hide the iPhone extensions switch and Discord when their runtimes are missing.

## Out of scope (maintainer's decision)

- SubtitleCat online subtitles: do not port them for now. They will be added later.

## Added by the maintainer (17 Dec)

- The Anime and Movies & TV libraries get the same Library options sheet as Manga: display (grid/list, columns, badges), filter and sort, with categories. Where native iOS already has them, copy native. Where native lacks any, mirror the Manga sheet's behaviour and look exactly.
- Anime would not play in the maintainer's test (Android emulator, 16 Dec 08:50 build). Find out why and make anime play reliably on iOS and Android: AniList and Aniyomi sources, add-on streams, torrents and hosters.
- Bottom sheets with buttons have too little top padding. Match native iOS sheet insets everywhere.
- Account QR sign-in stays on its loading state even after it completes in the background. Make the screen follow the sign-in state the way native does.

## iPhone feedback, 17 Dec (build 24aa4017a)

Screenshots are in `design-reference/feedback/`: 10 is Recents, 12 is the Flutter reader, 13 is the native reader.

- **Performance:** the whole app feels slow, stutters and runs at low fps on the iPhone, and Recents is extremely slow. This is the top priority.
- **Recents › Pick up again:** the row's title and subtitle are drawn on top of each other, garbled (10.png).
- **Title page:**
  - Pull-to-refresh lacks the native loader that fills up as you pull down.
  - "Usually updates every x" overlaps the row above it.
  - The action strip and the button must be liquid glass, as on native.
- **Reader (webtoon):**
  - The page is squashed, so its aspect ratio is wrong (12.png is Flutter, 13.png is native).
  - A tap that stops a scroll must not open the interface, as on native.
- **Settings › Reader › minimal interface buttons:** the back button overlaps the buttons' text.
- **Anime subtitles:** they don't show, or work badly.

## From main, 18 Dec (release 0.22.24)

- Ported: the book reader redesign (manga-reader chrome, Paged/Scroll/Continuous, quick settings, read-aloud panel with sleep timer, auto-scroll, Highlight and Read aloud from here in the iOS text menu, Open in web view), the book library's Update library, Update category and Surprise me, and iOS CloudStream on this iPhone in Browse and Sources.
- Later, Android only: the Novel Updates and NovelList novel trackers (main `698862b12`) and the LazyList "Key … was already used" fixes (`91889cf31`) are Android-native and not on iOS; port them when the Flutter app replaces the Android app.

## From main, 19 Dec (released 0.22.24 build 84, merged as `5ec761285`)

- Ported:
  - Add-on titles that are anime show and save as anime (`StremioAnimeKind`, with tests). The signals are a CloudStream extension with only anime types, a `kitsu:`/`mal:`/`anilist:`/`anidb:` id, or the Anime genre.
  - A title an add-on fails to open names the add-on and the reason.
  - The 0.22.24 What's new entry, and the 0.22.23 "Your library, your way" highlight.
  - Settings › Watching › Start in full screen, with the "Opening an episode" section.
  - Downloaded pages are named by their place in the chapter, with more digits past 999.
  - The extension VM heap follows the device's memory (256, 512 or 768 MB).
- Already right: the CloudStream repository page reads numeric versions (`YorinServerClient._version`). A title whose source repeats a video keeps the first (`uniqueEpisodesByUrl`).
- Later: the native app needs extension runtime 5 (`LocalRuntimeDownload.minimumVersion`, `ios-runtime-5/runtime.json`). The Flutter plugin's `LocalRuntimeDownload.swift` has no minimum version, and `ios/Flutter/YorinRuntime.xcconfig` sets no release manifest URL, so only dev builds download a runtime. When a Flutter release build gets the runtime download, add `minimumVersion = 5` and the `ios-runtime-5` manifest URL, as native has them.

## In-place update

The Flutter app ships as the next version of the native apps (docs/flutter-rewrite.md section 8). What is done and
what is still open, by platform.

### Android

Done (takeover:android-gaps, 19 Dec):
- `-Pyorin.inPlace=true` is the switch build: the frozen ids without `.fdev`, the native signing (CI env, then
  `apps/android/keystore.properties`, then `~/.android/debug.keystore`, as `apps/android` signs), and the build fails
  unless the versionCode is above 84 (pubspec `+85` or more). Without the flag nothing changes for dev builds.
- A `nightly` flavor (`app.yorin.nightly`, label Yorin Nightly, `yorinnightly` scheme). Build it with
  `--dart-define=YORIN_URL_SCHEME=yorinnightly` so Dart uses the same scheme (`buildUrlScheme`).
- The primary launcher alias is named `eu.kanade.tachiyomi.ui.main.MainActivity`, the native launcher component,
  so home screen icons and the TV launcher entry survive the update.
- "Open backup files": the native `.tachibk` VIEW filter. `MainActivity` copies the `content://` file into
  `cache/opened/` and Dart restores it (`RestoreBackupLink`). Opened CBZ/ZIP files now go to the local import
  sheet, as on iOS, not to the backup restore.
- `allowBackup="false"`, as native, so an Android cloud restore can't bring back secure storage without its key.
- Notification channels reuse the native ids where the purpose is the same (`new_chapters_channel`,
  `source_health_channel`, `friends_arena_channel`), so mute and sound choices carry over. The native-only
  channels and groups are deleted at start.
- Importer step `LegacyAndroidStoresImport` (`lib/data/importer/legacy_android_stores.dart`) moves:
  - The Keystore-encrypted reading-lock PIN, Stremio account key, add-on secret URLs, TorBox key, Nuvio TMDB key and
    media-source secrets.
  - Media-source plain settings and JS source preferences.
  - Installed media sources (`media-sources/sources/<id>` to `MediaSources/<id>`).

Still open (large):
- **Downloads in the user-picked folder (not closed, 19 Dec: no emulator to test a SAF change on).**
  - Native: `StoragePreferences.baseStorageDirectory` (`__APP_STATE_storage_dir`, default
    `AndroidStorageFolderProvider.path()`, `<external storage>/Yorin`) is usually a `content://` tree URI picked
    in onboarding. `StorageManager` keeps `downloads/`, `local/` and `autobackup/` under it, and chapters as
    `downloads/<Source (LANG)>/<manga>/<chapter>/` or `<chapter>.cbz` (the layout `DownloadPaths` already
    reads on iOS). Novel downloads are under `filesDir` (`NovelFiles`), so they are not affected.
  - Flutter: `DownloadPaths.rootIn(<support>)` is `<support>/Downloads`, read and written with `dart:io`, and
    the local source reads `<support>/local`. Only the importer reads `storage_dir`, and only for
    `autobackup/*.tachibk` (`android_importer.dart`).
  - Result today: every downloaded chapter shows as not downloaded, and the local source is empty. The files
    are not lost: the persisted URI grant survives the update (same package and signature), so a later build
    can still reach them.
  - Fix, either:
    - a one-time move into `<support>/Downloads` and `<support>/local` over a Kotlin channel (`DocumentFile`
      walk, stream copy, `StatFs` check for free space, progress in the import notice, originals deleted only
      after a verified copy); or
    - a SAF-backed `DownloadStore` and local source (list, open, write through the channel), keeping the
      user's folder.
  - Test: an Android emulator with a native install that downloaded to a picked folder, then the update.
- **Server lists and their secrets (release-time).** Jellyfin, Suwayomi, Yorin server, OPDS and shares are not
  imported. Their
  Keystore secrets wait for the lists, because the secret keys depend on the server ids. The secret files are
  `jellyfin_tokens`, `suwayomi_passwords` (`suwayomi.password.<id>`), `yorin_server_tokens`
  (`yorinServer.token.<id>`), `opds_passwords` (`opds.password.<id>`) and `share_passwords`.
- **Tracker logins.** Only AniList moves. The others are marked expired and ask for a new login. Hardcover
  (`hardcover_account`, Keystore) and the novel site logins (`WebLoginAccount`) aren't read.
- **Intents the native `DeepLinkActivity` handles (done).** `DeepLinkActivity` takes `SEARCH`, the gms
  `SEARCH_ACTION`, `eu.kanade.tachiyomi.SEARCH`, `SEND text/plain` and `APPLICATION_PREFERENCES`, forwards them
  to `MainActivity`, which turns them into `<scheme>://search?q=` or `<scheme>://settings` (`DeepLinks.kt`).
  Dart parses them as `SearchLink` (opens `/search?q=`) and `AppSettingsLink` (Settings). Checked on the Xiaomi
  only as far as the activity chain (no crash, `MainActivity` resumed); the phone was locked, so the search
  screen itself was not seen.
- **Static app shortcuts** (`apps/android/app/src/main/res/xml/shortcuts.xml`). Pinned shortcuts made from them
  are disabled once their ids disappear. Either ship a static `shortcuts.xml` with the same ids aimed at the
  primary alias, or accept the loss.
- **CloudStream companion (ported, `lib/features/cloudstream_companion/`, Kotlin `yorin_extensions/.../cloudstream/`).**
  Manifest permission and `<queries>`; handshake discovery (`denied` on a SecurityException); download, signing
  check and install of the add-on; bind lease released 30 s after background; saved repositories reconciled into
  the add-on (extensions reinstalled when it lost them); extensions become managed Stremio add-ons with stable
  `cloudstream-addon://<name>` rows that stay listed, paused, while the add-on is away. The companion is shown as a
  virtual Yorin Server (`YorinServerRecord.companionId`) so the repo page, Add sheet, Sources and add-ons screens
  share one path. Entry points: Add sheet, Nuvio plugins page, Sources and add-ons banner, repo page (settings gear,
  Update all). Backup field 7705 round-trips the saved list. Still open: the Nightly flavor id pairing is code only
  (no Nightly build to try it on), and the add-on's own settings screen needs the add-on's activity.
- **Package-installed Mihon/Aniyomi extensions.** These use `REQUEST_INSTALL_PACKAGES`, `QUERY_ALL_PACKAGES` and
  Shizuku. Check whether `yorin_extensions` sees them. Only private `filesDir/exts` extensions are known to work in
  place.
- **Old storage on Android 9 and 10.** `file://` storage dirs need `WRITE_EXTERNAL_STORAGE` and
  `requestLegacyExternalStorage`.
- **Real-install fixtures.** The importer tests build databases from the `.sq` schema. Add databases and
  `shared_prefs` exported from a real native install under `contracts/fixtures/migration/android`.
- The `.foss`, `.debug` and `.benchmark` build-type suffixes aren't mirrored (developer builds only).

### iOS

Done (takeover:ios-importer, 19 Dec):
- One-time importer `lib/data/importer/ios_importer.dart`, run by bootstrap before the first frame. Background
  tasks wait until it has run (`iosImportPending`). It reads through the Runner channel `app.yorin/legacy_state`
  (`ios/Runner/LegacyStateChannel.swift`), never overwrites a value the Flutter side already has, and records
  `ios_import_completed_at`. It moves:
  - Every `UserDefaults` value into `yorin.<name>`, converted to the kind the Dart code declares. The kinds come from
    `ios_import_keys.g.dart`, generated by `tool/ios_import_keys.dart`; a test fails when it is stale or when an
    `AppPreferences` key has no Flutter setting.
  - Keys that features read straight from `shared_preferences` (server lists, Stremio, Trakt/Simkl state, score
    sync) go into their raw names.
  - `Data` (Swift `Codable`) values become their JSON text and dates become milliseconds, so the sync cursor
    (`yorin_account_sync_state`) carries over.
  - Service-less Keychain items (tracker tokens, Jellyfin, Suwayomi, Yorin server and book server secrets, Discord,
    the reading-lock PIN, Stremio, Nuvio) under the same keys. The `media.settings` secrets and the Friends League
    session are converted too (Swift `Date` to milliseconds). The originals stay.
  - `source_<id>_*` into `js-preferences/<id>.json`, the `novel.plugin-storage` suite, `webview_user_agents`,
    `browser_routed_hosts`, `media.settings.<id>`, the Mihon/Aniyomi repository list and the novel reader font.
  - `HTTPCookieStorage` cookies into `source-runtime/cookies.json`.
  - `backup_folder_bookmark` and `sync_folder_bookmark` into the folder channel's bookmarks and the path settings.
  - These folders move to the names Flutter uses: `Extensions` to `js-extensions`, `novels/downloads` to
    `novel-downloads`, and `covers/custom/<id>` to `custom_covers/<id>.jpg`.
- Turning off an episode reminder also removes the native `episode-reminder-<key>` request.
- The CBZ document type and its UTI, as native. Open-in-place stays off, so files arrive as Inbox copies, which the
  Dart side already imports.
- Runner identity: `ios/Flutter/YorinIdentity.xcconfig` sets the bundle id, display name and URL scheme. The
  default is the dev id, `app.yorin.ios.fdev`. `tool/ios_identity.sh plain|friends|nightly` writes the frozen ids for
  a release build. Nightly registers only `yorin-nightly`. `tool/check_ipa_identity.sh` fails an IPA that does not
  carry a frozen id and a build number above 84.

Still open:
- **Release wiring:** see "Before the switch" below.
- **Real-install fixtures** under `contracts/fixtures/migration/ios`: a UserDefaults plist, Keychain manifest,
  `Codable` samples and an Application Support tree exported by an `AppTests` target, with a Dart test that runs
  the importer on them.
  - Until then, the Swift-encoded shapes of these are checked only by reading the code: the server lists
    (`media.servers`, `yorin.servers`, `manga.suwayomi.servers`), Trakt/Simkl synced state,
    `MediaDownloads/index.json`, the FriendsLeague read-upload queue, and the `.sync.json` of custom covers.
- **Mapped since the end-to-end check (takeover:final2, 19 Dec):**
  - Tracker logins. Native keeps the tokens under `tracker.anilist.token`, `tracker.myanimelist.oauth` and
    `tracker.mangaupdates.session`; Flutter reads `tracker.<TrackerId.name>.<field>` (`tracker.aniList.token`,
    ...). The importer copied them under the native names, so AniList, MyAnimeList and MangaUpdates came out
    logged out. They now go to the Flutter names (`nativeTrackerSecrets`). The user ids, names and AniList's
    score format (`anilist_user_id`, `kitsu_user_id`, `kitsu_user_name`, `myanimelist_user_name`,
    `mangaupdates_user_name`, `hardcover_user_id`, `hardcover_user_name`, `anilist_score_type`) go into the same
    secure keys (`nativeTrackerDefaults`). AniList and Kitsu need the user id to count as logged in. Kitsu,
    Hardcover, Trakt and Simkl already used the same token names.
  - `novels.hiddenSources` and `novels.sourceChecks` into `novels_hidden_sources` and `novels_source_checks`.
  - `source_health_records` and `source_health_last_check` into `source-health.json` (Swift dates and the
    `SourceErrorKind` enum converted). `source_health_checks` was already a plain setting.
  - `anime.seasons.sourceMap`. Flutter kept the map in memory only; it is now saved under the same key in the
    same JSON shape (hits only; misses last a day), so the native value is read as it is.
- **Not mapped** (no Flutter reader):
  - `manga.localExtensions.installed` and `.unsupported`. The Flutter plugin rebuilds its list from the VM, which
    reads the files still in `LocalExtensions/`.
  - `novel_browser_hosts` and `novel_browser_used_hosts`: Flutter has no per-host browser mode for novel
    plugins yet (`novelBrowserTransportProvider` is null).
  - `source_health_turns` (which sources the daily check visits next): Flutter's check has no turns.
  - `sync_settings_ledger`. Flutter's settings sync has no equivalent, so there is nothing to read it. Flutter's
    folder sync (`lib/data/account/folder/folder_sync.dart`) writes only contract rows to
    `Yorin Sync/rows/<installId>.json.gz`; it has no synced settings or covers (iOS `SyncExtras`), and the
    account sync carries no settings either. The ledger only stamps the `SyncedSettings` values for that merge;
    without one it would be dead data. Import it together with a settings merge, if one is ported.
- **Folder sync format (blocker for folder-sync users).** iOS, Android and desktop share the `Shiori Sync`
  folder, format 3 (`devices/<installID>.json`, `covers/`, `media/`, `novels/`; `docs/ANDROID_FOLDER_SYNC.md`,
  `apps/desktop/crates/yorin-sync`). Flutter reads and writes `Yorin Sync/rows/` instead. After the update the
  bookmark carries over (`sync_folder_path`), but the Flutter app neither reads the other devices' files nor
  writes one they read, so folder sync between a switched device and native or desktop devices stops. Before
  the switch, Flutter needs to read and write format 3 (with the settings and covers extras, then the ledger).
- **Stremio defaults on the first Flutter start.** The end-to-end check saw 2 `stremio_addon` rows added over a
  native install with none. That is native behaviour, not a migration error: native seeds Cinemeta and
  OpenSubtitles the first time `StremioHub.start()` runs (Browse, Sources, Discover, downloads, setup), not on the
  first app run, and only marks `stremio_defaults_seeded` then. The flag is imported, so a native user who had
  opened any of those screens (or removed the defaults) gets nothing new; one who never had gets the two rows,
  as the native app would give on its next visit to Browse. Flutter starts the hub at launch (`app.dart`), so it
  only happens earlier. Left as it is.
- **Download path detail.** Swift's `CharacterSet.controlCharacters` also strips Unicode format characters (Cf).
  The Dart name cleaning strips only C0 and C1, so a title with zero-width characters resolves to another folder.
- **Native pre-switch backup.** The last native release writes `pre-flutter-<date>.tachibk`. This is
  takeover:native-backup.
- YorinTV (tvOS, `app.yorin.tv`) stays native.

### Before the switch (release time)

Items for the release that replaces the native apps. None of them can be done in a dev build.
- **Build number.** pubspec `version: x.y.z+N` with N above 84, the last native build (CFBundleVersion and
  versionCode 84). Android `-Pyorin.inPlace=true` fails the build otherwise; on iOS `tool/check_ipa_identity.sh`
  does.
- **iOS identity.** The release workflow runs `tool/ios_identity.sh plain|friends|nightly` before the build, then
  `tool/check_ipa_identity.sh` on each IPA (frozen bundle id, build number above 84). Not wired into
  `.github/workflows/release-ios.yml` yet.
- **Nightly URL scheme.** Nightly builds pass `--dart-define=YORIN_URL_SCHEME=yorin-nightly` (iOS) or
  `yorinnightly` (Android, the `nightly` flavor), so auth callbacks come back to the nightly app.
- **Inter in the Friends build.** Done: Flutter draws its own text, so it needs no `UIAppFonts`. Inter Regular and
  Medium are pubspec `fonts` assets in every flavour (the same `Inter-Medium.ttf` as `App/Friends/Cards/Fonts`).
  The card back's series and number lines now use Inter Medium with tabular figures, as iOS
  `CardMetadataFont`.
- **Extension runtime for release builds.** `ios/Flutter/YorinRuntime.xcconfig` needs the release runtime
  manifest URL and public key, and `LocalRuntimeDownload` needs `minimumVersion = 5`, as native has them.
  Without them, only dev builds download the runtime.
- **Folder sync format 3** (see iOS above): folder-sync users lose sync with their native and desktop devices
  until Flutter reads and writes the `Shiori Sync` folder.
- **Android downloads in a picked folder** (SAF): see Android above. Downloaded chapters and the local source
  show as empty until this is done.
- **Android server lists**: Jellyfin, Suwayomi, Yorin server, OPDS and shares, with their Keystore secrets. See
  Android above.
- **Real-install fixtures.** iOS has `contracts/fixtures/migration/ios` (a simulator install of build 84 with seeded
  data). Still to add:
  - Android: `contracts/fixtures/migration/android`, with the databases and `shared_prefs` of a native install.
  - A real install for each platform, with tracker logins, server lists, a sync folder and source health, rather
    than seeds. The seeds don't cover these, so the importer's handling of them is checked only by unit tests.

### End-to-end check (takeover:e2e, 19 Dec)

iOS, on the Yorin Test simulator, with the test bundle id `app.yorin.ios.takeovertest` for both builds (build-time
override only): the native Yorin Debug build (84) was seeded (`-uitest-libnav-seed`, `-uitest-libtrack-seed`,
`-uitest-habits-seed lock`, settings changed with `defaults write`, two chapter downloads in `DownloadPaths`' layout),
then the Flutter debug build was installed over it (`simctl install`, data kept). The first launch imported 45
settings and 1 secret with no warnings, and the debug dump (`lib/app/migration_dump.dart`, a
`Documents/yorin-migration-dump.request` file or `YORIN_MIGRATION_DUMP=1`) showed:
- Database opened in place, 16 migrations, no new one; every table count equal (47 manga in the library, 4
  categories, 34 category links, 75 chapters, 16 read, 5 history, 1 track, 11 chapter finishes, 114 sync changes).
- 45 of 46 UserDefaults keys, values equal (dates as milliseconds); `sync_settings_ledger` is not imported (Flutter
  has no settings merge to use it; see "Not mapped" above). Since then `source_health_last_check` goes into
  `source-health.json`, and the fixture test checks it there.
- The Keychain reading-lock PIN in secure storage (the native item's access group `<team>.<bundle id>` is the same,
  so it reads).
- Both downloaded chapters found by the downloads scan.
- The library screen shows 47 series, the unread filter, the dark theme and the reading streak.
Differences seen: Flutter seeds 2 `stremio_addon` rows on first start (native had none), and the seeded covers are
`file://` URLs into the old container path, which changes on every simulator install (seed artefact; real covers
are http URLs).

The data is saved as `contracts/fixtures/migration/ios` and replayed by
`test/data/importer/ios_migration_fixture_test.dart`.

Android: not run yet (no emulator was running and there was not enough free memory to boot one beside the Gradle
builds). To do: native debug build and the Flutter build with one test applicationId and the debug key, seed,
install over, dump (the debug build also reads `files/yorin-migration-dump.request`), and save
`contracts/fixtures/migration/android`.

## Native work on main since the split (18 Dec, merge-base 5df88b817 .. 89b3310fa, releases 0.22.25–0.22.28)

Not in Flutter yet; port in three batches:
1. Anime/CloudStream sources: CloudStream extensions by type in Anime and Movies & TV, Watching from and Play
   following the chosen extension (fixture `cloudstream-anime`, moves in one transaction), episodes grouped into
   seasons with the seasons picker (fixture `episode-seasons`), source icon + kind badge in Watching from, Where to
   watch, the Play sheet, Playing from and the player's sources.
2. Novels: Novel Updates and NovelList trackers (7710, 7711, web login), lettered tracker logos; Android novel reader
   follows the app theme.
3. Robustness: CloudStream add-on mandatory updates, install failure reasons, Remove repository without the add-on,
   Update all; 25 s per-source search timeout with per-add-on results; iOS runtime 6 self-update at launch and Install
   on this iPhone waiting for the engine; downloads with a numeric id in brackets; check the iOS sync-after-remove and
   background update/download crash fixes.
