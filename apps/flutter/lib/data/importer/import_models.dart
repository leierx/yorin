/// The one-time Android importer's state, progress and outcome (docs/flutter-rewrite.md sections 3 and 8). No
/// Flutter imports.
library;

import '../settings/setting_keys.dart';
import '../settings/setting_value.dart';

/// The importer's own settings: device-only, never in backups or sync.
abstract final class AndroidImportKeys {
  /// When the import finished (ms since epoch); 0 while it hasn't. This is the "runs once" marker.
  static const completedAt = IntKey('android_import_completed_at', SettingKind.int, 0, synced: false);

  /// What finished: `imported`, `nothing` (a fresh install) or `partial` (the user accepted the errors).
  static const completedAs = StringKey('android_import_completed_as', SettingKind.string, '', synced: false);

  /// Failed attempts so far, and the last error, for the retry screen and bug reports.
  static const attempts = IntKey('android_import_attempts', SettingKind.int, 0, synced: false);
  static const lastError = StringKey('android_import_last_error', SettingKind.string, '', synced: false);

  /// App launches since the import, for removing the old files later ([AndroidDataImporter.cleanUpOldFiles]).
  static const launchesSince = IntKey('android_import_launches_since', SettingKind.int, 0, synced: false);

  /// Whether the old files were removed.
  static const oldFilesRemoved = BoolKey('android_import_old_files_removed', SettingKind.bool, false, synced: false);

  static const all = <SettingKey<Object>>[
    completedAt,
    completedAs,
    attempts,
    lastError,
    launchesSince,
    oldFilesRemoved,
  ];
}

/// The importer's steps, in order.
enum ImportStep {
  checking('Looking for your data'),
  copying('Copying the old databases'),
  readingLibrary('Reading your manga'),
  readingMedia('Reading your shows'),
  readingNovels('Reading your novels'),
  writing('Saving your library'),
  settings('Moving your settings'),
  accounts('Moving your accounts'),
  finishing('Finishing up'),
  done('Done');

  const ImportStep(this.title);
  final String title;
}

/// Where the importer is: a step and the overall fraction (0...1).
class ImportProgress {
  const ImportProgress(this.step, this.fraction, {this.detail});

  final ImportStep step;
  final double fraction;

  /// "120 of 450 titles", when the step counts.
  final String? detail;

  @override
  String toString() => 'ImportProgress(${step.name}, ${(fraction * 100).round()}%${detail == null ? '' : ', $detail'})';
}

typedef ImportProgressListener = void Function(ImportProgress progress);

/// How a run ended.
enum ImportStatus {
  /// The marker was already set: nothing ran.
  alreadyDone,

  /// No old data was found (a fresh install, or iOS/desktop): the marker is set.
  nothingToImport,

  /// Everything was imported and the marker is set.
  imported,

  /// Imported, but some entries could not be (listed in [ImportOutcome.errors]); the user accepted it.
  importedWithErrors,

  /// Nothing was changed: the app database and settings are as before, the old files untouched, the marker unset.
  /// The app offers a retry, "import anyway" (when [ImportOutcome.errors] lists entries) or a restore from backup.
  failed,
}

/// What a run did.
class ImportOutcome {
  ImportOutcome(
    this.status, {
    this.counts = const ImportCounts(),
    this.errors = const [],
    this.error,
    this.warnings = const [],
  });

  final ImportStatus status;
  final ImportCounts counts;

  /// Entries the restore could not write ("Title: reason"). With any, a run without `acceptPartial` fails.
  final List<String> errors;

  /// Why the run failed as a whole (a damaged file, a full disk), when it did.
  final Object? error;

  /// Things that did not move and need the user (tracker logins to repeat, settings with no equivalent).
  final List<String> warnings;

  bool get succeeded =>
      status == ImportStatus.imported ||
      status == ImportStatus.importedWithErrors ||
      status == ImportStatus.nothingToImport ||
      status == ImportStatus.alreadyDone;

  /// A failure the user can get past by accepting the listed entry errors.
  bool get canAcceptPartial => status == ImportStatus.failed && error == null && errors.isNotEmpty;

  @override
  String toString() => 'ImportOutcome($status, $counts, errors: ${errors.length}, error: $error)';
}

/// What was read from the old app.
class ImportCounts {
  const ImportCounts({
    this.manga = 0,
    this.chapters = 0,
    this.categories = 0,
    this.tracks = 0,
    this.media = 0,
    this.episodes = 0,
    this.novels = 0,
    this.novelChapters = 0,
    this.settings = 0,
    this.secrets = 0,
  });

  final int manga;
  final int chapters;
  final int categories;
  final int tracks;
  final int media;
  final int episodes;
  final int novels;
  final int novelChapters;
  final int settings;
  final int secrets;

  ImportCounts copyWith({int? settings, int? secrets}) => ImportCounts(
    manga: manga,
    chapters: chapters,
    categories: categories,
    tracks: tracks,
    media: media,
    episodes: episodes,
    novels: novels,
    novelChapters: novelChapters,
    settings: settings ?? this.settings,
    secrets: secrets ?? this.secrets,
  );

  @override
  String toString() =>
      'ImportCounts(manga: $manga, chapters: $chapters, categories: $categories, tracks: $tracks, media: $media, '
      'episodes: $episodes, novels: $novels, novelChapters: $novelChapters, settings: $settings, secrets: $secrets)';
}

/// The old database could not be read as the last native release left it.
class LegacyDatabaseException implements Exception {
  LegacyDatabaseException(this.message);

  final String message;

  @override
  String toString() => 'LegacyDatabaseException: $message';
}

/// The import wrote entries with errors and the run did not accept them; everything was rolled back.
class PartialImportException implements Exception {
  PartialImportException(this.errors);

  final List<String> errors;

  @override
  String toString() => 'PartialImportException: ${errors.length} entries could not be imported';
}
