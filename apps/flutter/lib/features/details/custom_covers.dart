/// Custom covers (iOS `CustomCovers`): a cover the user picked for a series, kept as a file in the app's support
/// folder and shown instead of the source's. Local and library series can have one.
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class CustomCovers {
  CustomCovers({Future<Directory> Function()? directory}) : _directory = directory ?? _defaultDirectory;

  final Future<Directory> Function() _directory;

  static Future<Directory> _defaultDirectory() async =>
      Directory(p.join((await getApplicationSupportDirectory()).path, 'custom_covers'));

  Future<File> _file(int mangaId) async => File(p.join((await _directory()).path, '$mangaId.jpg'));

  /// The cover's `file://` URL when the series has one.
  Future<String?> urlOf(int mangaId) async {
    try {
      final file = await _file(mangaId);
      return await file.exists() ? file.uri.toString() : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> set(Uint8List bytes, int mangaId) async {
    final file = await _file(mangaId);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
  }

  Future<void> reset(int mangaId) async {
    try {
      final file = await _file(mangaId);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Nothing to reset.
    }
  }

  /// Library and local series may have a custom cover (iOS `CustomCovers.canChange`).
  static bool canChange({required bool favorite, required bool local}) => favorite || local;
}

final customCoversProvider = Provider<CustomCovers>((ref) => CustomCovers());
