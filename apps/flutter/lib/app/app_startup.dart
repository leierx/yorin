/// What the app starts once and repeats on resume (iOS `TachiyomiApp` `.task` and `scenePhase` handlers): the account,
/// notifications and their taps, Yorin servers, onboarding, automatic backups, background
/// scheduling, download cleanup and the Up next queue, and the Friends build's lifecycle.
library;

import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/downloads/download_automation.dart';
import '../data/downloads/download_providers.dart';
import '../data/downloads/download_settings.dart';
import '../data/downloads/downloaded_library.dart' show DownloadedManga;
import '../data/db/providers.dart' show novelRepositoryProvider;
import '../data/db/repositories/novel_book_place_store.dart';
import '../data/settings/setting_keys.dart';
import '../data/settings/setting_value.dart' show SettingKind;
import '../data/settings/settings_providers.dart';
import '../features/account/account_controller.dart';
import '../features/account/sync/folder_sync_controller.dart';
import '../features/backup/automatic_backups.dart';
import '../features/downloads/downloads_model.dart';
import '../features/notifications/notification_providers.dart';
import '../features/media_providers/providers.dart' show torrentStreamingProvider;
import '../features/onboarding/onboarding_state.dart';
import '../features/recents/media_update_service.dart';
import '../features/settings/background_schedule.dart';
import '../features/cloudstream_companion/companion_hub.dart' show cloudStreamCompanionProvider;
import '../features/servers/yorin_server_hub.dart';
import '../sources/js/js_sources_provider.dart';
import '../sources/manga_source.dart' show serverSourcesProvider;
import '../sources/mihon/mihon_sources.dart' show mihonSourceInfosProvider, mihonSourcesProvider;
import 'android_import_notice.dart';
import 'background.dart' show scheduleQueueDownloads;
import 'services/quick_actions.dart';
import 'social_features.dart';

/// iOS `novels.bookPlace.v1`: the one-time book place pass ran on this device.
const bookPlaceDoneKey = BoolKey('novels.bookPlace.v1', SettingKind.bool, false, synced: false);

/// One step of the launch: [run] reads providers from the app's [ProviderContainer], never from a widget's `ref`, so
/// a host that is rebuilt or unmounted mid-launch can't cut it short. [after] names the steps it waits for; every
/// other step starts at once, so a long one (the account's launch sync) holds up nothing else.
class LaunchTask {
  const LaunchTask(this.name, this.run, {this.after = const []});

  final String name;
  final Future<void> Function(ProviderContainer container) run;
  final List<String> after;
}

Future<void> _guard(String what, Future<void> Function() work) async {
  try {
    await work();
  } catch (error) {
    debugPrint('startup: $what failed: $error');
  }
}

/// What runs at launch. A step that fails is logged and its dependents still run, as they did one after another.
final List<LaunchTask> defaultLaunchTasks = [
  // Android: the host is told the repositories and starts loading the installed extensions at once, so Browse has
  // every source (and reloads when the host says its list changed) without a visit to Sources first.
  LaunchTask('extensions', (c) => c.read(mihonSourceInfosProvider.future)),
  LaunchTask('account', (c) => c.read(accountControllerProvider.notifier).start()),
  LaunchTask('folder sync', (c) async => c.read(folderSyncControllerProvider.notifier).start()),
  // One-time: books downloaded before a book took its files-only entry's place (iOS `placeDownloadedBooksOnce`).
  const LaunchTask('book place', _placeDownloadedBooksOnce),
  // The media library's episode refresh (iOS `runLaunchChores`).
  LaunchTask('media update', (c) => c.read(mediaUpdateServiceProvider).refreshIfDue(MediaUpdateTrigger.launch)),
  LaunchTask('servers', (c) => c.read(yorinServerHubProvider.notifier).refreshAll()),
  // Android: the CloudStream add-on is looked for, reconciled and bound (native `App` `cloudStreamCompanion.onForeground`).
  LaunchTask('cloudstream add-on', (c) => c.read(cloudStreamCompanionProvider.notifier).onForeground()),
  LaunchTask('social', (c) async {
    final social = c.read(socialFeaturesProvider);
    if (social == null) return;
    social.registerQuickActions(c.read(quickActionsControllerProvider));
    await social.appBecameActive();
  }),
  const LaunchTask('android import', showAndroidImportNotice),
  // The import's notice comes first, and the servers' sources count as installed.
  const LaunchTask('onboarding', _evaluateOnboarding, after: ['android import', 'servers']),
  const LaunchTask('schedule', _schedule),
  LaunchTask('backup', (c) => c.read(automaticBackupsProvider.notifier).backUpIfDue()),
  const LaunchTask('download cleanup', _cleanupDownloads),
  LaunchTask(
    'queue downloads',
    (c) async => c.read(downloadAutomationProvider).runQueueDownloads(),
    after: const ['download cleanup'],
  ),
  // Empties the torrent cache a killed run left and applies the upload and cache caps (iOS `TorrentStreaming`).
  LaunchTask('torrent engine', (c) => c.read(torrentStreamingProvider).launch()),
];

/// The launch steps; tests replace them.
final launchTasksProvider = Provider<List<LaunchTask>>((ref) => defaultLaunchTasks);

/// Starts every task, each once its [LaunchTask.after] steps have finished (or failed).
Future<void> runLaunchTasks(ProviderContainer container, List<LaunchTask> tasks) {
  final byName = {for (final task in tasks) task.name: task};
  final started = <String, Future<void>>{};
  Future<void> start(LaunchTask task) => started[task.name] ??= () async {
    for (final name in task.after) {
      if (byName[name] case final dependency?) await start(dependency);
    }
    await _guard(task.name, () => task.run(container));
  }();
  return Future.wait([for (final task in tasks) start(task)]);
}

/// The app's launch and its resume and pause chores, on the [ProviderContainer] itself (kept alive), so they outlive
/// the [AppStartupHost] that starts them: the host is rebuilt and remounted as the app's shell settles, and a widget's
/// `ref` used after an await then throws ("Using ref when a widget is about to or has been unmounted is unsafe").
/// The launch runs once per container, however often a host mounts.
class AppLaunch {
  AppLaunch(this._container);

  final ProviderContainer _container;
  Future<void>? _launch;

  Future<void> launch() => _launch ??= runLaunchTasks(_container, _container.read(launchTasksProvider));

  void resumed() {
    final c = _container;
    unawaited(_guard('backup', () => c.read(automaticBackupsProvider.notifier).backUpIfDue()));
    unawaited(_guard('queue downloads', () async => c.read(downloadAutomationProvider).runQueueDownloads()));
    unawaited(
      _guard('media update', () => c.read(mediaUpdateServiceProvider).refreshIfDue(MediaUpdateTrigger.foreground)),
    );
    unawaited(_guard('cloudstream add-on', () => c.read(cloudStreamCompanionProvider.notifier).onForeground()));
    final social = c.read(socialFeaturesProvider);
    if (social != null) unawaited(_guard('social', social.appBecameActive));
  }

  void paused() {
    _container.read(cloudStreamCompanionProvider.notifier).onBackground();
    unawaited(_guard('backup', () => _container.read(automaticBackupsProvider.notifier).backUpIfDue()));
  }
}

final appLaunchProvider = Provider<AppLaunch>((ref) => AppLaunch(ref.container));

class AppStartupHost extends ConsumerStatefulWidget {
  const AppStartupHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppStartupHost> createState() => _AppStartupHostState();
}

class _AppStartupHostState extends ConsumerState<AppStartupHost> {
  AppLifecycleListener? _lifecycle;

  @override
  void initState() {
    super.initState();
    // Read now, while mounted: the launch and the lifecycle chores hold the container, not this widget's `ref`.
    final launch = ref.read(appLaunchProvider);
    _lifecycle = AppLifecycleListener(onResume: launch.resumed, onPause: launch.paused);
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(launch.launch()));
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Notification taps (and the tap that launched the app). Tracker logins coming back from the browser go through
    // `LinkHandler`, which also takes Trakt's.
    ref.watch(notificationTapsProvider);
    return widget.child;
  }
}

/// Once per device: files-only entries in the library give their place to the books downloaded from them
/// (iOS `AppModel.placeDownloadedBooksOnce`). The flag is set only after the pass worked; a failure tries again at
/// the next start.
Future<void> _placeDownloadedBooksOnce(ProviderContainer c) async {
  final store = await c.read(settingsStoreProvider.future);
  if (store.get(bookPlaceDoneKey)) return;
  c.read(novelRepositoryProvider).placeDownloadedBooks();
  await store.set(bookPlaceDoneKey, true);
}

/// Onboarding shows when nothing is installed and the library is empty (iOS `OnboardingModel.evaluate`), once the
/// extensions have loaded.
Future<void> _evaluateOnboarding(ProviderContainer c) async {
  var failed = false;
  try {
    await c.read(jsExtensionManagerProvider.future);
  } catch (_) {
    failed = true;
  }
  final installed =
      c.read(jsSourcesProvider).length + c.read(mihonSourcesProvider).length + c.read(serverSourcesProvider).length;
  await c.read(onboardingProvider.notifier).evaluate(installedSourceCount: installed, startupFailed: failed);
}

/// The background refresh at the shortest of the update, backup, health and Friends intervals, and on iOS the
/// overnight Up next downloads.
Future<void> _schedule(ProviderContainer c) async {
  await c.read(backgroundScheduleProvider).reschedule();
  final downloads = c.read(downloadSettingsProvider);
  await scheduleQueueDownloads(enabled: downloads.queueEnabled, onlyWhileCharging: downloads.queueOnlyWhileCharging);
}

/// Deletes read chapters' downloads when the cleanup is due (iOS `DownloadCleanup`).
Future<void> _cleanupDownloads(ProviderContainer c) async {
  final store = await c.read(settingsStoreProvider.future);
  // The provider is autoDispose: a listener keeps it alive while the scan awaits, or its `ref` is disposed after
  // the first await and the scan throws.
  final keepAlive = c.listen(downloadedLibraryProvider, (_, _) {});
  final List<DownloadedManga> library;
  try {
    library = await c.read(downloadedLibraryProvider.future);
  } finally {
    keepAlive.close();
  }
  final refs = <DownloadedChapterRef>[
    for (final manga in library)
      if (manga.manga case final record?)
        for (final chapter in manga.chapters)
          if (chapter.record case final chapterRecord?)
            DownloadedChapterRef(
              chapter: chapterRecord,
              manga: record,
              sourceName: manga.sourceName ?? manga.sourceFolder,
            ),
  ];
  await c.read(downloadAutomationProvider).cleanupIfDue(refs, lastRunSeconds: store.get(DownloadKeys.cleanupLastRun));
}
