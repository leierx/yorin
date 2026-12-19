/// Wires the CloudStream add-on (Android) into the app: the platform channel, and the add-on as a connection the
/// repository page, Browse and Settings › Sources list.
library;

import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:yorin_extensions/yorin_extensions.dart';

import '../../data/backup/backup_providers.dart' show cloudStreamRepoStoreProvider;
import 'companion_hub.dart';

List<Override> cloudStreamCompanionOverrides() => [
      cloudStreamPlatformProvider.overrideWith(
        (ref) => !kIsWeb && Platform.isAndroid ? MethodChannelCloudStreamPlatform() : const NoCloudStreamPlatform(),
      ),
      // Backups carry the repositories added for the add-on (top-level 7705); iOS has none and skips the field.
      cloudStreamRepoStoreProvider.overrideWith(
        (ref) => !kIsWeb && Platform.isAndroid ? CompanionBackupStore(ref.read(cloudStreamCompanionProvider.notifier)) : null,
      ),
    ];
