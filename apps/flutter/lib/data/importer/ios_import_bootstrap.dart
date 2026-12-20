/// The app-start hook for the one-time iOS import ([IosLegacyImporter]) and its platform pieces: the Runner's
/// `app.yorin/legacy_state` channel (`ios/Runner/LegacyStateChannel.swift`), `shared_preferences` and
/// `flutter_secure_storage`.
///
/// Bootstrap calls [runIosImportIfNeeded] on iOS after the settings store opened and before anything reads settings
/// or syncs; on other platforms it returns null at once.
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ios_importer.dart';

/// The Runner channel. Every call answers empty when the Runner lacks it (tests, other platforms).
class MethodChannelIosLegacySource implements IosLegacySource {
  const MethodChannelIosLegacySource([this._channel = const MethodChannel('app.yorin/legacy_state')]);

  final MethodChannel _channel;

  @override
  Future<Map<String, Object?>> defaults({String? suite}) async {
    final map = await _channel.invokeMapMethod<String, Object?>('defaults', {'suite': ?suite});
    return map ?? const {};
  }

  @override
  Future<List<LegacyKeychainItem>> keychainItems({String? service}) async {
    final list = await _channel.invokeListMethod<Object?>('keychainItems', {'service': ?service}) ?? const [];
    return [
      for (final item in list)
        if (item case {'account': final String account, 'value': final String value})
          LegacyKeychainItem(account, value),
    ];
  }

  @override
  Future<String?> resolveBookmark(Uint8List bookmark) =>
      _channel.invokeMethod<String>('resolveBookmark', {'data': bookmark});

  @override
  Future<List<Map<String, Object?>>> cookies() async {
    final list = await _channel.invokeListMethod<Object?>('cookies') ?? const [];
    return [
      for (final c in list)
        if (c is Map) c.cast<String, Object?>(),
    ];
  }

  /// Removes the native app's pending and delivered notifications with these identifiers (the Discover episode
  /// reminders `episode-reminder-<key>`, which the Flutter notification plugin cannot address by string id).
  Future<void> removeNotifications(List<String> identifiers) =>
      _channel.invokeMethod<void>('removeNotifications', {'identifiers': identifiers});
}

class SharedPreferencesImportPreferences implements ImportPreferences {
  SharedPreferencesImportPreferences(this._prefs);

  final SharedPreferences _prefs;

  @override
  bool has(String key) => _prefs.containsKey(key);

  @override
  Future<void> write(String key, Object value) async {
    final ok = switch (value) {
      final bool v => await _prefs.setBool(key, v),
      final int v => await _prefs.setInt(key, v),
      final double v => await _prefs.setDouble(key, v),
      final String v => await _prefs.setString(key, v),
      final List<String> v => await _prefs.setStringList(key, v),
      _ => throw ArgumentError.value(value, 'value', 'not a preference type'),
    };
    if (!ok) throw StateError('Could not save $key');
  }
}

/// `flutter_secure_storage` with the default service, as every Flutter owner of these keys reads it; the owners
/// that keep their items "this device only" get that accessibility (reads find either level).
class SecureStorageImportSecrets implements ImportSecrets {
  const SecureStorageImportSecrets();

  static const _default = FlutterSecureStorage();
  static const _thisDevice = FlutterSecureStorage(
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device, synchronizable: false),
  );

  @override
  Future<bool> has(String key) async => await _default.read(key: key) != null;

  @override
  Future<void> write(String key, String value, {bool thisDeviceOnly = false}) =>
      (thisDeviceOnly ? _thisDevice : _default).write(key: key, value: value);
}

/// Runs the import when it hasn't run on this install. Returns its outcome, or null when nothing ran (not iOS,
/// already done).
Future<IosImportOutcome?> runIosImportIfNeeded() async {
  if (!Platform.isIOS) return null;
  final prefs = await SharedPreferences.getInstance();
  final support = await getApplicationSupportDirectory();
  final importer = IosLegacyImporter(
    source: const MethodChannelIosLegacySource(),
    prefs: SharedPreferencesImportPreferences(prefs),
    secrets: const SecureStorageImportSecrets(),
    supportDir: support.path,
  );
  if (importer.isDone) return null;
  return importer.run();
}

/// Whether this is iOS and the import has not run yet (the native app was just updated and not opened since).
/// Background work waits for the first foreground launch.
Future<bool> iosImportPending() async {
  if (!Platform.isIOS) return false;
  try {
    final prefs = await SharedPreferences.getInstance();
    return !prefs.containsKey('yorin.${IosImportKeys.completedAt.name}');
  } catch (_) {
    return false;
  }
}
