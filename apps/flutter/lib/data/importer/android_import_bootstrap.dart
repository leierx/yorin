/// The app-start hook for the one-time Android importer, and the provider the UI reads its outcome from.
///
/// Bootstrap calls [runAndroidImportIfNeeded] on Android after the settings store opened and **before**
/// `openAppDatabase()`, so the imported file is swapped in before anything opens it. On other platforms it returns
/// null at once.
library;

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../account/plugins/secure_token_store.dart';
import '../db/migration_assets.dart';
import '../settings/settings_store.dart';
import '../tracking/tracker_credentials.dart';
import 'android_importer.dart';
import 'import_models.dart';
import 'legacy_android_stores.dart';
import 'legacy_secrets.dart';

/// Builds the importer with the app's real stores.
Future<AndroidDataImporter> createAndroidImporter({
  required SettingsStore settings,
  ImportProgressListener? onProgress,
  List<LegacyImportExtension> extensions = const [],
}) async {
  final support = await getApplicationSupportDirectory();
  await Directory(support.path).create(recursive: true);
  return AndroidDataImporter(
    paths: AndroidImportPaths.fromSupportDirectory(support.path),
    migrations: await loadMigrationsFromAssets(),
    settings: settings,
    secrets: LegacySecretsImporter(
      decryptor: const MethodChannelSecretDecryptor(),
      tokens: SecureTokenStore(),
      credentials: SecureCredentialStore(),
      settings: settings,
    ),
    // Keystore secrets in their own files, source settings and installed media sources, before the build's own.
    extensions: [
      LegacyAndroidStoresImport(
        decryptor: const MethodChannelSecretDecryptor(),
        secrets: const FlutterSecureKeyValueStore(),
      ),
      ...extensions,
    ],
    onProgress: onProgress,
  );
}

/// Runs the import when it hasn't run on this install; afterwards counts launches and removes the old files when
/// due. Returns the outcome of a run, or null when nothing ran (not Android, already done).
Future<ImportOutcome?> runAndroidImportIfNeeded({
  required SettingsStore settings,
  ImportProgressListener? onProgress,
  List<LegacyImportExtension> extensions = const [],
  bool acceptPartial = false,
}) async {
  if (!Platform.isAndroid) return null;
  final importer = await createAndroidImporter(settings: settings, onProgress: onProgress, extensions: extensions);
  if (importer.isDone) {
    await importer.noteLaunch();
    try {
      await importer.cleanUpOldFiles();
    } on FileSystemException {
      // Tried again next launch.
    }
    return null;
  }
  return importer.run(acceptPartial: acceptPartial);
}

/// The outcome of this launch's import (null when none ran), for the "Welcome to the new Yorin" notice, the
/// warnings (tracker logins to repeat) and, on failure, the retry / import anyway / restore from backup screen.
/// Bootstrap overrides it with the value [runAndroidImportIfNeeded] returned.
final androidImportOutcomeProvider = NotifierProvider<AndroidImportOutcomeNotifier, ImportOutcome?>(
  AndroidImportOutcomeNotifier.new,
);

class AndroidImportOutcomeNotifier extends Notifier<ImportOutcome?> {
  AndroidImportOutcomeNotifier([this._initial]);

  final ImportOutcome? _initial;

  @override
  ImportOutcome? build() => _initial;

  void set(ImportOutcome? outcome) => state = outcome;

  /// Clears the notice once the user dismissed it.
  void dismiss() => state = null;
}
