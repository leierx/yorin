/// The native Android app's secrets moved into `flutter_secure_storage` (docs/flutter-rewrite.md section 3,
/// "Secrets"): the Yorin account session and the tracker logins.
///
/// The account session is AES-GCM encrypted with a key that never leaves the Android Keystore
/// (`AndroidKeystoreSecretCipher`, alias `shiori_media_source_settings`), so only native code can decrypt it: the
/// [LegacySecretDecryptor] runs over a method channel the Android embedding answers. Tracker logins are plain
/// private preferences (`__PRIVATE_pref_mangasync_*`, `__PRIVATE_track_token_*`); the ones whose stored form maps
/// cleanly move, the rest are marked expired so Settings asks for a new login instead of failing quietly.
library;

import 'dart:convert';

import 'package:flutter/services.dart';

import '../account/account_session.dart';
import '../settings/settings_store.dart';
import '../tracking/tracker_credentials.dart';
import '../tracking/tracker_id.dart';
import '../tracking/tracking_options.dart' show TrackingKeys;
import 'legacy_settings.dart';
import '../../l10n/l10n.dart';

/// Decrypts a value the old app encrypted with an Android Keystore key.
abstract interface class LegacySecretDecryptor {
  /// The plain text of [base64] (IV + ciphertext + tag) under the Keystore key [alias]; null when the key or the
  /// value is gone (a restored phone has a new Keystore), never a throw.
  Future<String?> decrypt({required String alias, required String base64});
}

/// [LegacySecretDecryptor] over the `app.yorin/legacy_import` channel (Android only; the Kotlin side is in the
/// integrator's wiring: method `decryptKeystore`, args `{alias, data}`, AES/GCM/NoPadding with a 12-byte IV and a
/// 128-bit tag, never generating a key).
class MethodChannelSecretDecryptor implements LegacySecretDecryptor {
  const MethodChannelSecretDecryptor([this.channel = const MethodChannel('app.yorin/legacy_import')]);

  final MethodChannel channel;

  @override
  Future<String?> decrypt({required String alias, required String base64}) async {
    try {
      return await channel.invokeMethod<String>('decryptKeystore', {'alias': alias, 'data': base64});
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}

/// What the secrets step did.
class SecretsImportResult {
  SecretsImportResult({required this.moved, required this.warnings, this.expiredTrackers = const {}});

  /// Secrets written to secure storage.
  final int moved;
  final List<String> warnings;

  /// Trackers that were logged in on Android and need a new login.
  final Set<TrackerId> expiredTrackers;
}

/// Moves the session and the tracker logins.
class LegacySecretsImporter {
  LegacySecretsImporter({
    required this.decryptor,
    required this.tokens,
    required this.credentials,
    required this.settings,
  });

  final LegacySecretDecryptor decryptor;
  final TokenStore tokens;
  final CredentialStore credentials;
  final SettingsStore settings;

  /// The Keystore alias of `AndroidKeystoreSecretCipher`.
  static const keystoreAlias = 'shiori_media_source_settings';

  Future<SecretsImportResult> apply(LegacyPreferences prefs) async {
    var moved = 0;
    final warnings = <String>[];

    // The Yorin account.
    final encrypted = prefs.account.string('session');
    if (encrypted != null && encrypted.isNotEmpty && await tokens.load() == null) {
      final plain = await decryptor.decrypt(alias: keystoreAlias, base64: encrypted);
      final session = plain == null ? null : androidSessionToFlutter(plain);
      if (session != null) {
        await tokens.save(session);
        moved++;
      } else {
        warnings.add(currentL10n().coreImportAccountFailed);
      }
    }

    // Trackers.
    final expired = <TrackerId>{};
    final p = prefs.main;
    for (final tracker in TrackerId.values) {
      final username = p.string('${androidPrivatePrefix}pref_mangasync_username_${tracker.id}') ?? '';
      final password = p.string('${androidPrivatePrefix}pref_mangasync_password_${tracker.id}') ?? '';
      final token = p.string('${androidPrivatePrefix}track_token_${tracker.id}') ?? '';
      if (username.isEmpty && password.isEmpty && token.isEmpty) continue;
      final key = 'tracker.${tracker.name}';
      if (await credentials.read('$key.token') != null || await credentials.read('$key.oauth') != null) continue;
      switch (tracker) {
        case TrackerId.aniList when password.isNotEmpty && int.tryParse(username) != null:
          // `Anilist.login` saves (user id, access token); the token is a year-long implicit grant.
          await credentials.write('$key.token', password);
          await credentials.write('$key.user_id', username);
          final format = p.string('anilist_score_type');
          if (format != null && format.isNotEmpty) await credentials.write('$key.score_type', format);
          moved++;
        default:
          expired.add(tracker);
      }
    }
    if (expired.isNotEmpty) {
      final stored = settings.get(TrackingKeys.expiredLogins);
      final ids = {...stored, for (final t in expired) '${t.id}'}.toList()..sort();
      await settings.set(TrackingKeys.expiredLogins, ids);
      warnings.add(currentL10n().coreImportLogInAgain([for (final t in expired) t.title].join(', ')));
    }
    return SecretsImportResult(moved: moved, warnings: warnings, expiredTrackers: expired);
  }
}

/// Android's `Session` JSON (`accessToken`, `refreshToken`, `expiresAt` in ms, `userId`, `email`, `name`,
/// `avatarUrl`) as the Flutter [AccountSession]; null when it isn't one.
AccountSession? androidSessionToFlutter(String json) {
  final Object? decoded;
  try {
    decoded = jsonDecode(json);
  } on FormatException {
    return null;
  }
  if (decoded is! Map) return null;
  final access = decoded['accessToken'], refresh = decoded['refreshToken'], user = decoded['userId'];
  final expires = decoded['expiresAt'];
  if (access is! String || refresh is! String || user is! String || expires is! num) return null;
  return AccountSession(
    accessToken: access,
    refreshToken: refresh,
    expiresAt: DateTime.fromMillisecondsSinceEpoch(expires.toInt()),
    userId: user,
    email: decoded['email'] as String?,
    providerName: decoded['name'] as String?,
    providerAvatar: decoded['avatarUrl'] as String?,
  );
}
