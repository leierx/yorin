/// Providers of the notification layer and the overrides that switch the real implementations on.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../app/services/external_link_center.dart';
import '../recents/library_update/update_notifications.dart';
import 'app_notifications.dart';
import 'cover_loader.dart';
import 'local_update_notifier.dart';
import 'media_update_notifier.dart';
import 'notification_backend.dart';
import 'notification_payload.dart';

/// The platform backend; the app overrides it with `LocalNotificationsBackend` (plugins/).
final notificationBackendProvider = Provider<NotificationBackend>((ref) => const NoopNotificationBackend());

/// Library update notifications on the backend; the app overrides `updateNotifierProvider` with it.
final localUpdateNotifierProvider = Provider<UpdateNotifier>(
  (ref) => LocalUpdateNotifier(backend: ref.watch(notificationBackendProvider), loadCover: ref.watch(coverLoaderProvider)),
);

final mediaUpdateNotifierProvider = Provider<MediaUpdateNotifier>(
  (ref) => MediaUpdateNotifier(backend: ref.watch(notificationBackendProvider)),
);

final sourceHealthNotifierProvider = Provider<SourceHealthNotifier>(
  (ref) => SourceHealthNotifier(ref.watch(notificationBackendProvider)),
);

final episodeRemindersProvider = Provider<EpisodeReminders>(
  (ref) => EpisodeReminders(ref.watch(notificationBackendProvider)),
);

final downloadNotifierProvider = Provider<DownloadNotifier>(
  (ref) => DownloadNotifier(ref.watch(notificationBackendProvider)),
);

/// Starts the backend and routes taps (and the launching tap) to the deep link center. Watch it once at startup.
final notificationTapsProvider = FutureProvider<void>((ref) async {
  final backend = ref.watch(notificationBackendProvider);
  void open(String? payload) => openNotificationPayload(ref, NotificationPayload.linkText(payload));
  final launch = await backend.initialize(onTap: open);
  if (launch != null) open(launch);
});

/// What the app adds to its root `ProviderScope.overrides` to turn notifications on: the plugin backend and the
/// notifier the library updater uses.
List<Override> notificationOverrides(NotificationBackend backend) => [
      notificationBackendProvider.overrideWithValue(backend),
      updateNotifierProvider.overrideWith((ref) => ref.watch(localUpdateNotifierProvider)),
    ];
