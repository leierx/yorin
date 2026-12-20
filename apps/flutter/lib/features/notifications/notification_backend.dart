/// What the platform notification layer does, as the app sees it. The pure parts (texts, plans, payloads) live in the
/// other files of this folder; `plugins/local_notifications_backend.dart` implements this on flutter_local_notifications
/// (UNUserNotificationCenter on iOS and macOS, NotificationManager on Android, libnotify on Linux, toasts on Windows).
library;

import 'package:flutter/foundation.dart';

import '../../app/services/deep_links.dart';
import '../../l10n/l10n.dart';

/// The notification channels (Android) / categories; iOS shows one list, so the grouping there is [thread].
///
/// Where the native Android app had a channel for the same thing, the id is its id (`Notifications.kt`), so what the
/// user set for it in the system settings (muted, sound, importance) survives the in-place update.
enum NotificationChannel {
  libraryUpdates('new_chapters_channel'),
  mediaUpdates('media_updates'),
  sourceHealth('source_health_channel'),
  reminders('episode_reminders'),
  downloads('downloads'),
  social('friends_arena_channel');

  const NotificationChannel(this.id);
  final String id;

  /// The channel's name in the system's notification settings, in [l10n]'s language.
  String titleIn(L10n l10n) => switch (this) {
    libraryUpdates => l10n.settingsNotifyChannelLibrary,
    mediaUpdates => l10n.settingsNotifyChannelEpisodes,
    sourceHealth => l10n.settingsSourceHealth,
    reminders => l10n.settingsNotifyChannelReminders,
    downloads => l10n.settingsSectionDownloads,
    social => l10n.settingsFriends,
  };

  /// The channel's description in the system's notification settings, in [l10n]'s language.
  String descriptionIn(L10n l10n) => switch (this) {
    libraryUpdates => l10n.settingsNotifyChannelLibraryInfo,
    mediaUpdates => l10n.settingsNotifyChannelEpisodesInfo,
    sourceHealth => l10n.settingsNotifyChannelHealthInfo,
    reminders => l10n.settingsNotifyChannelRemindersInfo,
    downloads => l10n.settingsNotifyChannelDownloadsInfo,
    social => l10n.settingsNotifyChannelFriendsInfo,
  };

  /// [titleIn] in the device's language, read when the channel is made.
  String get title => titleIn(currentL10n());

  /// [descriptionIn] in the device's language.
  String get description => descriptionIn(currentL10n());
}

/// The native Android app's channels and channel groups this app has no use for (`Notifications.kt`, including the
/// ids it already deleted itself); removed at start so the system settings list only this app's channels.
const legacyAndroidChannels = [
  'common_channel',
  'library_progress_channel',
  'library_errors_channel',
  'library_skipped_channel',
  'library_channel',
  'downloader_progress_channel',
  'downloader_error_channel',
  'downloader_complete_channel',
  'downloader_channel',
  'backup_restore_progress_channel',
  'backup_restore_complete_channel_v2',
  'backup_restore_complete_channel',
  'incognito_mode_channel',
  'ext_apk_update_channel',
  'app_apk_update_channel',
  'updates_ext_channel',
  'crash_logs_channel',
];
const legacyAndroidChannelGroups = ['group_backup_restore', 'group_downloader', 'group_library', 'group_apk_updates'];

/// One notification: iOS `UNMutableNotificationContent` plus its request identifier.
@immutable
class AppNotification {
  const AppNotification({
    required this.identifier,
    required this.title,
    required this.body,
    required this.channel,
    this.thread,
    this.link,
    this.attachmentPath,
    this.sound = false,
  });

  /// iOS `UNNotificationRequest.identifier`: posting the same one again replaces the notification.
  final String identifier;
  final String title;
  final String body;
  final NotificationChannel channel;

  /// iOS `threadIdentifier`: notifications with the same thread group together (Android `groupKey`).
  final String? thread;

  /// Where tapping it goes; carried under [AppLink.userInfoKey].
  final AppLink? link;

  /// A cover image file shown with the notification (iOS attachment, Android big picture).
  final String? attachmentPath;
  final bool sound;
}

enum NotificationPermission { granted, denied, notDetermined }

abstract interface class NotificationBackend {
  /// Starts listening for taps. [onTap] gets the tapped notification's payload text (see `notification_payload.dart`).
  /// Returns the payload of the notification that launched the app, when it was started by a tap.
  Future<String?> initialize({required void Function(String? payload) onTap});

  Future<NotificationPermission> permission();

  /// Asks for permission to notify (iOS `requestAuthorization([.alert, .badge, .sound])`); true when granted.
  Future<bool> requestPermission();

  Future<void> show(AppNotification notification);

  /// Shows [notification] at [at] (iOS `UNTimeIntervalNotificationTrigger`); a second call with the same identifier
  /// replaces the first.
  Future<void> schedule(AppNotification notification, {required DateTime at});

  /// Removes a pending or shown notification.
  Future<void> cancel(String identifier);
}

/// The default: posts nothing, until the platform backend overrides `notificationBackendProvider`.
class NoopNotificationBackend implements NotificationBackend {
  const NoopNotificationBackend();
  @override
  Future<String?> initialize({required void Function(String? payload) onTap}) async => null;
  @override
  Future<NotificationPermission> permission() async => NotificationPermission.denied;
  @override
  Future<bool> requestPermission() async => false;
  @override
  Future<void> show(AppNotification notification) async {}
  @override
  Future<void> schedule(AppNotification notification, {required DateTime at}) async {}
  @override
  Future<void> cancel(String identifier) async {}
}
