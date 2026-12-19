/// The JSON forms of the extension host protocol (docs/flutter-rewrite.md section 5), as Yorin Server, the iOS
/// runtime (`LocalExtensionModels.swift`) and the Android plugin write them. No Flutter imports.
library;

import '../../domain/manga.dart';

/// Extension families, as the host says them (`family`); absent means manga.
abstract final class MihonFamily {
  static const manga = 'manga';
  static const anime = 'anime';
}

/// A source of an installed extension (`sources`, `install`). Its id is a string in JSON: it exceeds 2^53.
class MihonSourceInfo {
  const MihonSourceInfo({
    required this.id,
    required this.name,
    required this.lang,
    this.supportsLatest = false,
    this.pkgName,
    this.baseUrl,
    this.configurable = false,
    this.family,
    this.headers = const {},
  });

  factory MihonSourceInfo.fromJson(Map<String, Object?> json) => MihonSourceInfo(
        id: _id(json['id']),
        name: (json['name'] as String?) ?? '',
        lang: (json['lang'] as String?) ?? '',
        supportsLatest: (json['supportsLatest'] as bool?) ?? false,
        pkgName: json['pkgName'] as String?,
        baseUrl: json['baseUrl'] as String?,
        configurable: (json['configurable'] as bool?) ?? false,
        family: json['family'] as String?,
        headers: {
          for (final MapEntry(:key, :value) in ((json['headers'] as Map?) ?? const {}).entries)
            if (value is String) key as String: value,
        },
      );

  /// Mihon's 63-bit source id, the same on every platform and in backups.
  final int id;
  final String name;
  final String lang;
  final bool supportsLatest;
  final String? pkgName;
  final String? baseUrl;
  final bool configurable;
  final String? family;

  /// The source's request headers (Android's host only), sent with cover images.
  final Map<String, String> headers;

  bool get isAnime => family == MihonFamily.anime;

  /// The id as the host takes it back.
  String get hostId => id.toString();

  static int _id(Object? value) => switch (value) {
        final String text => int.parse(text),
        final int number => number,
        _ => throw FormatException('a source id must be a string, not $value'),
      };
}

/// An installed extension (`install`, `installed`).
class MihonInstalledExtension {
  const MihonInstalledExtension({
    required this.pkgName,
    required this.name,
    required this.versionName,
    required this.versionCode,
    required this.libVersion,
    required this.lang,
    required this.sources,
    this.family,
  });

  factory MihonInstalledExtension.fromJson(Map<String, Object?> json) => MihonInstalledExtension(
        pkgName: json['pkgName']! as String,
        name: (json['name'] as String?) ?? '',
        versionName: (json['versionName'] as String?) ?? '',
        versionCode: (json['versionCode'] as num?)?.toInt() ?? 0,
        libVersion: (json['libVersion'] as num?)?.toDouble() ?? 0,
        lang: (json['lang'] as String?) ?? '',
        sources: _list(json['sources']).map(MihonSourceInfo.fromJson).toList(),
        family: json['family'] as String?,
      );

  final String pkgName;
  final String name;
  final String versionName;
  final int versionCode;
  final double libVersion;
  final String lang;
  final List<MihonSourceInfo> sources;
  final String? family;

  /// The name without the "Tachiyomi: " or "Aniyomi: " prefix.
  String get displayName => stripFamilyPrefix(name);
}

/// An extension a repository offers (`repo` → `extensions`).
class MihonAvailableExtension {
  const MihonAvailableExtension({
    required this.name,
    required this.pkg,
    required this.apkUrl,
    required this.libVersion,
    required this.versionCode,
    required this.versionName,
    required this.lang,
    this.iconUrl,
    this.contentWarning,
    this.family,
  });

  factory MihonAvailableExtension.fromJson(Map<String, Object?> json) => MihonAvailableExtension(
        name: (json['name'] as String?) ?? '',
        pkg: json['pkg']! as String,
        apkUrl: json['apkUrl']! as String,
        iconUrl: json['iconUrl'] as String?,
        libVersion: (json['libVersion'] as num?)?.toDouble() ?? 0,
        versionCode: (json['versionCode'] as num?)?.toInt() ?? 0,
        versionName: (json['versionName'] as String?) ?? '',
        lang: (json['lang'] as String?) ?? '',
        contentWarning: json['contentWarning'] as String?,
        family: json['family'] as String?,
      );

  final String name;
  final String pkg;
  final String apkUrl;
  final String? iconUrl;
  final double libVersion;
  final int versionCode;
  final String versionName;
  final String lang;
  final String? contentWarning;
  final String? family;

  bool get isAnime => family == MihonFamily.anime;

  /// Lib versions the hosts run (contracts/fixtures/extension-host/support-check.json).
  static const supportedLibVersions = [1.4, 1.6];
  static const supportedAnimeLibVersions = [14.0, 16.0, 17.0];

  bool get isSupportedLib => (isAnime ? supportedAnimeLibVersions : supportedLibVersions).contains(libVersion);

  String get displayName => stripFamilyPrefix(name);
}

/// A repository's answer (`repo`): its store's name and signing key, and its extensions.
class MihonRepository {
  const MihonRepository({required this.indexUrl, required this.name, this.signingKey, required this.extensions});

  factory MihonRepository.fromJson(Map<String, Object?> json) {
    final store = (json['store']! as Map).cast<String, Object?>();
    return MihonRepository(
      indexUrl: store['indexUrl']! as String,
      name: (store['name'] as String?) ?? '',
      signingKey: store['signingKey'] as String?,
      extensions: _list(json['extensions']).map(MihonAvailableExtension.fromJson).toList(),
    );
  }

  final String indexUrl;
  final String name;
  final String? signingKey;
  final List<MihonAvailableExtension> extensions;
}

String stripFamilyPrefix(String name) {
  for (final prefix in const ['Tachiyomi: ', 'Aniyomi: ']) {
    if (name.startsWith(prefix)) return name.substring(prefix.length);
  }
  return name;
}

/// Manga, chapters and pages in the host's JSON (Mihon's field names in camelCase; `genre` is one string).
abstract final class MihonJson {
  static Map<String, Object?> manga(SourceManga manga, {Map<String, Object?>? memo}) => {
        'url': manga.url,
        'title': manga.title,
        'artist': ?manga.artist,
        'author': ?manga.author,
        'description': ?manga.description,
        if (manga.genres.isNotEmpty) 'genre': manga.genres.join(', '),
        'status': manga.status.code,
        'thumbnailUrl': ?manga.thumbnailUrl,
        'initialized': manga.initialized,
        'memo': ?memo,
      };

  static Map<String, Object?> chapter(SourceChapter chapter, {Map<String, Object?>? memo}) => {
        'url': chapter.url,
        'name': chapter.name,
        'dateUpload': chapter.dateUpload,
        'chapterNumber': chapter.chapterNumber,
        'scanlator': ?chapter.scanlator,
        'memo': ?memo,
      };

  static Map<String, Object?> page(ReaderPage page) => {
        'index': page.index,
        'url': page.url,
        'imageUrl': ?page.imageUrl,
      };

  static MangasPage mangasPage(Object? result) {
    final json = _map(result);
    return MangasPage(
      _list(json['mangas']).map(SourceManga.fromJson).toList(),
      hasNextPage: (json['hasNextPage'] as bool?) ?? false,
    );
  }
}

Map<String, Object?> _map(Object? value) => switch (value) {
      final Map<Object?, Object?> map => map.cast<String, Object?>(),
      _ => throw FormatException('expected a JSON object, not $value'),
    };

List<Map<String, Object?>> _list(Object? value) => switch (value) {
      final List<Object?> list => [for (final item in list) _map(item)],
      null => const [],
      _ => throw FormatException('expected a JSON array, not $value'),
    };

/// [value] as a JSON object (for results the callers decode themselves).
Map<String, Object?> mihonObject(Object? value) => _map(value);

/// [value] as a list of JSON objects.
List<Map<String, Object?>> mihonObjects(Object? value) => _list(value);
