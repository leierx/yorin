/// The Tracking page's switches, ported from iOS `TrackingOptions`: J2K's keys where J2K has the option, so they
/// match Android. They are plain [SettingKey]s on the settings store; `SettingKeys.all` does not list them, so they
/// are not in backups until it does (see the P9 report).
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../settings/setting_keys.dart';
import '../settings/settings_providers.dart';
import '../settings/setting_value.dart';
import 'tracker_models.dart';

abstract final class TrackingKeys {
  /// J2K's `Keys.autoUpdateTrack`: send progress to trackers when a chapter is finished in the reader. Default on.
  static const autoUpdateTrack = BoolKey('pref_auto_update_manga_sync_key', SettingKind.bool, true);

  /// J2K's `Keys.trackMarkedAsRead`: send progress when chapters are marked read outside the reader. Default off.
  static const trackMarkedAsRead = BoolKey('track_marked_as_read', SettingKind.bool, false);

  /// Aidoku's "sync history from trackers" as an on/off switch; read once to carry an older choice over.
  static const syncReadFromTrackers = BoolKey('tracker_sync_read_chapters', SettingKind.bool, false);

  /// Ask, always or never mark chapters read when a tracker is further along.
  static const readSyncMode = StringKey('tracker_read_sync_mode', SettingKind.string, 'ask');

  /// Tachiyomi's `auto_update_trackers`: refresh linked entries during library updates. Default off.
  static const refreshOnLibraryUpdate = BoolKey('auto_update_trackers', SettingKind.bool, false);

  /// Tracker ids whose saved login was rejected.
  static const expiredLogins = StringsKey('tracker_expired_logins', SettingKind.strings, [], synced: false);

  /// Trackers "Track your library" was already offered for, after their login.
  static const libraryTrackingOffered = StringsKey('library_tracking_offered', SettingKind.strings, [], synced: false);

  /// manga id to the progress the user said "not now" to, as `id:progress` strings.
  static const dismissedReadPrompts = StringsKey('tracker_read_prompt_dismissed', SettingKind.strings, [], synced: false);

  static const all = <SettingKey<Object>>[
    autoUpdateTrack,
    trackMarkedAsRead,
    syncReadFromTrackers,
    readSyncMode,
    refreshOnLibraryUpdate,
  ];
}

/// The read-sync mode, following the store (the old on/off switch carries over: on meant always).
class ReadSyncModeNotifier extends Notifier<TrackerReadSyncMode> {
  @override
  TrackerReadSyncMode build() {
    final store = ref.watch(settingsStoreProvider).value;
    if (store == null) return TrackerReadSyncMode.ask;
    final subscription = store.changes.where((name) => name == TrackingKeys.readSyncMode.name).listen((_) => state = _read());
    ref.onDispose(subscription.cancel);
    return _read();
  }

  TrackerReadSyncMode _read() {
    final store = ref.read(settingsStoreProvider).value;
    if (store == null) return TrackerReadSyncMode.ask;
    final saved = TrackerReadSyncMode.fromRaw(store.get(TrackingKeys.readSyncMode));
    if (store.isSet(TrackingKeys.readSyncMode) && saved != null) return saved;
    return store.get(TrackingKeys.syncReadFromTrackers) ? TrackerReadSyncMode.always : TrackerReadSyncMode.ask;
  }

  Future<void> set(TrackerReadSyncMode mode) async {
    final store = ref.read(settingsStoreProvider).value;
    if (store == null) return;
    await store.set(TrackingKeys.readSyncMode, mode.raw);
  }
}

final readSyncModeProvider = NotifierProvider<ReadSyncModeNotifier, TrackerReadSyncMode>(ReadSyncModeNotifier.new);

final autoUpdateTrackProvider = boolSettingProvider(TrackingKeys.autoUpdateTrack);
final trackMarkedAsReadProvider = boolSettingProvider(TrackingKeys.trackMarkedAsRead);
final refreshOnLibraryUpdateProvider = boolSettingProvider(TrackingKeys.refreshOnLibraryUpdate);
