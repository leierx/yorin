/// Making and restoring `.tachibk` files: the database part ([BackupExporter], [BackupRestorer]) plus what the
/// app keeps elsewhere (settings, the Binge queue, manga repo lists, CloudStream repositories), as iOS
/// `BackupSettingsView.exportBackup` / `restore(from:)` and `NovelBackupPreferences.options` wire them.
library;

import 'dart:typed_data';

import '../db/off_main_read.dart';
import '../db/yorin_database.dart';
import '../settings/setting_keys.dart';
import '../settings/settings_store.dart';
import 'backup.dart';
import 'backup_codec.dart';
import 'backup_export.dart';
import 'backup_merge.dart';
import 'backup_restore.dart';
import 'backup_settings.dart';

/// J2K's file name for a backup made at [date] (local time): `tachiyomi_2026-11-10_22-30.tachibk`.
String backupFileName([DateTime? date]) {
  final d = date ?? DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  return 'tachiyomi_${d.year.toString().padLeft(4, '0')}-${two(d.month)}-${two(d.day)}_${two(d.hour)}-${two(d.minute)}.tachibk';
}

/// The Binge queue (top-level 7704), held by the reading-plan feature (iOS `PersonalStore`).
abstract interface class BingeQueueStore {
  /// The queue in order, for a backup.
  List<BackupQueueEntry> backupQueue();

  /// Replaces the queue with [queue] (already merged with the device's own by [mergeBingeQueue]).
  Future<void> saveQueue(List<BackupQueueEntry> queue);
}

/// The device's manga source repo lists (`ShioriExtras.mangaRepos`; iOS `MangaRepoBackup`).
abstract interface class MangaRepoLists {
  /// The kinds this app runs; repos of other kinds in a backup are skipped.
  Set<String> get runs;

  /// Every repo the device has, by kind.
  List<BackupMangaSourceRepo> current();

  /// Appends [repos] (already filtered by [mangaReposToRestore]) to the lists of their kinds.
  Future<void> add(List<BackupMangaSourceRepo> repos);
}

/// The JavaScript repositories in the settings store (`extension_repos`, iOS `AppPreferences.extensionRepositories`).
/// Aidoku source lists come in through [aidoku] ([SettingsAidokuLists]) where that runtime runs.
class SettingsMangaRepoLists implements MangaRepoLists {
  SettingsMangaRepoLists(this.store, {this.aidoku});

  final SettingsStore store;
  final MangaRepoLists? aidoku;

  @override
  Set<String> get runs => {BackupMangaSourceRepo.kindYorinJs, ...?aidoku?.runs};

  @override
  List<BackupMangaSourceRepo> current() => [
    for (final url in store.get(SettingKeys.extensionRepositories))
      BackupMangaSourceRepo(url: url, kind: BackupMangaSourceRepo.kindYorinJs),
    ...?aidoku?.current(),
  ];

  @override
  Future<void> add(List<BackupMangaSourceRepo> repos) async {
    final js = [
      for (final r in repos)
        if (r.kind == BackupMangaSourceRepo.kindYorinJs) r.url,
    ];
    if (js.isNotEmpty) {
      await store.set(SettingKeys.extensionRepositories, [
        ...store.get(SettingKeys.extensionRepositories),
        ...js,
      ]);
    }
    final others = [
      for (final r in repos)
        if (r.kind != BackupMangaSourceRepo.kindYorinJs) r,
    ];
    if (others.isNotEmpty) await aidoku?.add(others);
  }
}

/// The Aidoku source lists in the settings store ([key] is `aidokuSourceLists`; iOS `MangaRepoBackup`'s
/// `AidokuSourceLists`), for [SettingsMangaRepoLists.aidoku] where Aidoku sources run.
class SettingsAidokuLists implements MangaRepoLists {
  SettingsAidokuLists(this.store, this.key);

  final SettingsStore store;
  final StringsKey key;

  @override
  Set<String> get runs => {BackupMangaSourceRepo.kindAidoku};

  @override
  List<BackupMangaSourceRepo> current() => [
    for (final url in store.get(key)) BackupMangaSourceRepo(url: url, kind: BackupMangaSourceRepo.kindAidoku),
  ];

  @override
  Future<void> add(List<BackupMangaSourceRepo> repos) async {
    final urls = [
      for (final r in repos)
        if (r.kind == BackupMangaSourceRepo.kindAidoku) r.url,
    ];
    if (urls.isNotEmpty) await store.set(key, [...store.get(key), ...urls]);
  }
}

/// Yorin's saved CloudStream repositories (Android only; top-level 7705).
abstract interface class CloudStreamRepoStore {
  List<CloudStreamRepoState> current();

  /// Replaces the saved list with [repos] (already merged by [mergeCloudStreamRepos]); the add-on reconciles next.
  Future<void> save(List<CloudStreamRepoState> repos);
}

/// What a restore did, in the database and outside it.
class BackupRestoreOutcome {
  BackupRestoreOutcome(
    this.result, {
    this.settingsApplied = const {},
    this.mangaReposAdded = 0,
    this.queueAdded = 0,
    this.cloudStreamReposAdded = 0,
  });

  /// The database part (counts, sources, errors) and the backup's extras.
  final RestoreResult result;

  /// Setting keys applied to the settings store.
  final Set<String> settingsApplied;
  final int mangaReposAdded;

  /// Series appended to the Binge queue.
  final int queueAdded;
  final int cloudStreamReposAdded;
}

/// The backup feature's entry point. Stores the app doesn't have yet (no Binge queue, no CloudStream) are null and
/// their part of a backup is skipped on export and left in [RestoreResult] on restore.
class BackupService {
  BackupService({
    required this.db,
    required this.codec,
    this.settings,
    this.queue,
    this.mangaRepos,
    this.cloudStream,
  });

  final YorinDatabase db;
  final BackupCodec codec;
  final SettingsStore? settings;
  final BingeQueueStore? queue;
  final MangaRepoLists? mangaRepos;
  final CloudStreamRepoStore? cloudStream;

  /// The backup of this device. [extraSettings] are settings kept outside the store (the novel reader's
  /// `novels.*` keys); the source names come from the installed sources. `extensionRepos` (106) and
  /// `cloudStreamRepos` (7705) stay empty, as on iOS.
  Backup build({
    Map<int, String> sourceNames = const {},
    Map<int, String> mediaSourceNames = const {},
    Map<int, String> novelSourceNames = const {},
    bool includeNovels = true,
    bool fullChapterLists = false,
    bool fullEpisodeLists = false,
    List<BackupSetting> extraSettings = const [],
  }) => BackupExporter(db, appId: codec.appId).build(
    _options(
      sourceNames: sourceNames,
      mediaSourceNames: mediaSourceNames,
      novelSourceNames: novelSourceNames,
      includeNovels: includeNovels,
      fullChapterLists: fullChapterLists,
      fullEpisodeLists: fullEpisodeLists,
      extraSettings: extraSettings,
    ),
  );

  BackupExportOptions _options({
    required Map<int, String> sourceNames,
    required Map<int, String> mediaSourceNames,
    required Map<int, String> novelSourceNames,
    required bool includeNovels,
    required bool fullChapterLists,
    required bool fullEpisodeLists,
    required List<BackupSetting> extraSettings,
  }) {
    final store = settings;
    return BackupExportOptions(
      sourceNames: sourceNames,
      mediaSourceNames: mediaSourceNames,
      novelSourceNames: novelSourceNames,
      includeNovels: includeNovels,
      fullChapterLists: fullChapterLists,
      fullEpisodeLists: fullEpisodeLists,
      settings: store == null ? extraSettings : backupSettingsFrom(store, extra: extraSettings),
      queue: queue?.backupQueue() ?? const [],
      mangaRepos: mangaRepos?.current() ?? const [],
    );
  }

  /// [export] read and encoded on a background isolate, against its own read-only connection: a big library (tens
  /// of thousands of chapters) took seconds, and automatic backups run at launch and when the app goes to the
  /// background, where on Android a busy UI isolate is a busy main thread ("isn't responding").
  Future<Uint8List> exportOffMain({
    Map<int, String> sourceNames = const {},
    Map<int, String> mediaSourceNames = const {},
    Map<int, String> novelSourceNames = const {},
    bool includeNovels = true,
    bool fullChapterLists = false,
    bool fullEpisodeLists = false,
    List<BackupSetting> extraSettings = const [],
  }) {
    final options = _options(
      sourceNames: sourceNames,
      mediaSourceNames: mediaSourceNames,
      novelSourceNames: novelSourceNames,
      includeNovels: includeNovels,
      fullChapterLists: fullChapterLists,
      fullEpisodeLists: fullEpisodeLists,
      extraSettings: extraSettings,
    );
    return readOffMainIsolate(db, databaseFilePath(db), (options: options, codec: codec), _exportBytes);
  }

  /// The gzipped `.tachibk` bytes of [build].
  Uint8List export({
    Map<int, String> sourceNames = const {},
    Map<int, String> mediaSourceNames = const {},
    Map<int, String> novelSourceNames = const {},
    bool includeNovels = true,
    bool fullChapterLists = false,
    bool fullEpisodeLists = false,
    List<BackupSetting> extraSettings = const [],
  }) => codec.encode(
    build(
      sourceNames: sourceNames,
      mediaSourceNames: mediaSourceNames,
      novelSourceNames: novelSourceNames,
      includeNovels: includeNovels,
      fullChapterLists: fullChapterLists,
      fullEpisodeLists: fullEpisodeLists,
      extraSettings: extraSettings,
    ),
  );

  /// Reads a `.tachibk` (or bare protobuf) and restores it. Throws `BackupFormatException` when it isn't one.
  Future<BackupRestoreOutcome> restoreFile(
    List<int> file, {
    bool includeNovels = true,
    int? now,
  }) async {
    // Decoded and written on a background isolate: a big library took seconds, and on Android the UI isolate is the
    // main thread ("isn't responding", and the Restore button looked dead while it ran).
    final result = await writeOffMainIsolate(
      db,
      restoreTables,
      (file: file, codec: codec, now: now, includeNovels: includeNovels),
      _decodeAndRestore,
    );
    return _finish(result);
  }

  /// Restores [backup]: the database in one transaction, then the settings the store knows, the manga repos (a
  /// union), the Binge queue (merged after the settings, as docs/media-backup-format.md asks) and the CloudStream
  /// repositories. Nothing on the device is removed.
  Future<BackupRestoreOutcome> restore(
    Backup backup, {
    bool includeNovels = true,
    int? now,
  }) async {
    final result = await writeOffMainIsolate(
      db,
      restoreTables,
      (backup: backup, now: now, includeNovels: includeNovels),
      _restoreDecoded,
    );
    return _finish(result);
  }

  /// What a restore does after the database: settings, repos, the Binge queue and CloudStream's repos.
  Future<BackupRestoreOutcome> _finish(RestoreResult result) async {
    final store = settings;
    final applied = store == null || result.settings.isEmpty
        ? const <String>{}
        : await restoreSettingsInto(store, result.settings);

    var reposAdded = 0;
    final lists = mangaRepos;
    if (lists != null && result.mangaRepos.isNotEmpty) {
      final added = mangaReposToRestore(
        result.mangaRepos,
        local: [for (final r in lists.current()) (url: r.url, kind: r.kind)],
        runs: lists.runs,
      );
      if (added.isNotEmpty) await lists.add(added);
      reposAdded = added.length;
    }

    var queueAdded = 0;
    final queueStore = queue;
    if (queueStore != null && result.queue.isNotEmpty) {
      final local = queueStore.backupQueue();
      final merged = mergeBingeQueue(local: local, backup: result.queue);
      queueAdded = merged.length - local.length;
      await queueStore.saveQueue(merged);
    }

    var cloudStreamAdded = 0;
    final cs = cloudStream;
    if (cs != null && result.cloudStreamRepos.isNotEmpty) {
      final local = cs.current();
      final merged = mergeCloudStreamRepos(
        local: local,
        backup: result.cloudStreamRepos,
      );
      cloudStreamAdded = merged.length - local.length;
      await cs.save(merged);
    }

    return BackupRestoreOutcome(
      result,
      settingsApplied: applied,
      mangaReposAdded: reposAdded,
      queueAdded: queueAdded,
      cloudStreamReposAdded: cloudStreamAdded,
    );
  }
}

RestoreResult _decodeAndRestore(
  YorinDatabase db,
  ({List<int> file, BackupCodec codec, int? now, bool includeNovels}) args,
) => BackupRestorer(db).restore(args.codec.decode(args.file), now: args.now, includeNovels: args.includeNovels);

RestoreResult _restoreDecoded(YorinDatabase db, ({Backup backup, int? now, bool includeNovels}) args) =>
    BackupRestorer(db).restore(args.backup, now: args.now, includeNovels: args.includeNovels);

Uint8List _exportBytes(YorinDatabase db, ({BackupExportOptions options, BackupCodec codec}) args) =>
    args.codec.encode(BackupExporter(db, appId: args.codec.appId).build(args.options));
