import 'dart:convert' show base64Decode;
import 'dart:isolate';
import 'dart:io' show File;
import 'dart:typed_data' show Uint8List;

import 'package:yorin_extensions/yorin_extensions.dart';

import '../../domain/manga.dart';
import '../manga_source.dart';
import 'mihon_models.dart';
import '../../l10n/l10n.dart';

/// A source of an installed Mihon extension, run by the extension host ([ExtensionHost]); on Android the
/// `yorin_extensions` plugin. Mirrors the iOS app's `LocalExtensionSource`.
class MihonSource implements FilterableSource, WebsiteSource {
  MihonSource(this.info, this.host, {MihonMemos? memos}) : memos = memos ?? MihonMemos();

  final MihonSourceInfo info;
  final ExtensionHost host;

  /// Extensions keep their own state on manga and chapters (`memo`), which the app's models don't carry: kept by
  /// source and URL and sent back with the same title or chapter. Shared between the instances of one source, so it
  /// survives the source list being rebuilt (each install or uninstall rebuilds it).
  final MihonMemos memos;

  Map<String, Map<String, Object?>> get _mangaMemos => memos.manga(info.id);
  Map<String, Map<String, Object?>> get _chapterMemos => memos.chapters(info.id);

  @override
  int get id => info.id;

  @override
  String get name => info.name;

  @override
  String get lang => info.lang;

  @override
  SourceKind get kind => SourceKind.mihon;

  @override
  bool get supportsLatest => info.supportsLatest;

  /// The source's request headers (Android's host lists them). The iOS host lists none: there the source's site is
  /// the `Referer`, as native iOS sends it (`AppModel.referer(sourceID:)`), which also routes its covers through the
  /// host (`MihonCoverRouting`).
  @override
  Map<String, String> get headers {
    final base = info.baseUrl ?? '';
    if (info.headers.isNotEmpty || base.isEmpty) return info.headers;
    return {'Referer': '$base/'};
  }

  @override
  String? get baseUrl => info.baseUrl;

  /// iOS `LocalExtensionSource.loadFilterList`: the extension's FilterList as the host's JSON (`FilterJson`).
  @override
  Future<List<Object?>> filters() async {
    final result = await _call('filters', const {});
    return result is List ? [for (final f in result) f] : const [];
  }

  /// A search with the edited filters (the host sets their states on a fresh FilterList, by position).
  @override
  Future<MangasPage> searchWithFilters(String query, int page, List<Object?> filters) =>
      _mangas('search', {'page': page, 'query': query, 'filters': filters});

  /// The extension's settings screen as the host's JSON (`PreferencesJson`): `{preferences, rejected}`. [set] changes
  /// values first, by key. Throws when the source has no settings.
  Future<Map<String, Object?>> preferences({Map<String, Object?>? set}) async =>
      mihonObject(await _call('preferences', {'set': ?set}));

  @override
  Future<MangasPage> popular(int page) => _mangas('popular', {'page': page});

  @override
  Future<MangasPage> latest(int page) => _mangas('latest', {'page': page});

  @override
  Future<MangasPage> search(String query, int page) => _mangas('search', {'page': page, 'query': query});

  @override
  Future<SourceManga> details(SourceManga manga) async {
    final result = mihonObject(await _call('details', {'manga': _mangaJson(manga)}));
    _keepMemo(_mangaMemos, result);
    return manga.merge(SourceManga.fromJson({...result, 'url': manga.url}));
  }

  @override
  Future<List<SourceChapter>> chapters(SourceManga manga) async {
    final result = mihonObjects(await _call('chapters', {'manga': _mangaJson(manga)}));
    for (final json in result) {
      _keepMemo(_chapterMemos, json);
    }
    return [for (final json in result) SourceChapter.fromJson(json)];
  }

  @override
  Future<List<ReaderPage>> pages(SourceChapter chapter) async {
    final json = MihonJson.chapter(chapter, memo: _chapterMemos[chapter.url]);
    final result = mihonObjects(await _call('pages', {'chapter': json}));
    return [for (final page in result) ReaderPage.fromJson(page)];
  }

  /// The page's image downloaded through the source's client (its headers, cookies and interceptors), as native
  /// iOS `LocalExtensionSource.fetchImage` gets it. The Android host saves it and answers its `path` (a `file://`
  /// URI); the iOS runtime's host answers the bytes (`data`, base64), given as a `data:` URI the page loader decodes
  /// into its memory cache, like native's reader (no file to clean up). Only a host answering neither gives the
  /// image's address.
  @override
  Future<String> imageUrl(ReaderPage page) async {
    final result = mihonObject(await _call('image', {'page': MihonJson.page(page)}));
    final image = mihonImageUri(result);
    if (image != null) return image;
    final address = (result['imageUrl'] as String?) ?? page.imageUrl;
    if (address == null || address.isEmpty) throw ExtensionHostException('failed', currentL10n().coreSourceNoImage);
    final base = info.baseUrl;
    return Uri.parse(address).hasScheme || base == null ? address : Uri.parse(base).resolve(address).toString();
  }

  /// A cover through the source's client (Mihon's `MangaCoverFetcher`, native iOS `fetchCover`): its bytes.
  Future<Uint8List> coverBytes(String url) async {
    final bytes = await mihonImageBytes(mihonObject(await _call('cover', {'url': url})));
    if (bytes == null) throw ExtensionHostException('failed', currentL10n().coreSourceNoCover);
    return bytes;
  }

  Future<MangasPage> _mangas(String method, Map<String, Object?> args) async {
    final result = await _call(method, args);
    for (final json in mihonObjects(mihonObject(result)['mangas'])) {
      _keepMemo(_mangaMemos, json);
    }
    return MihonJson.mangasPage(result);
  }

  Future<Object?> _call(String method, Map<String, Object?> args) =>
      host.result(method, {'source': info.hostId, ...args});

  Map<String, Object?> _mangaJson(SourceManga manga) => MihonJson.manga(manga, memo: _mangaMemos[manga.url]);

  void _keepMemo(Map<String, Map<String, Object?>> memos, Map<String, Object?> json) {
    final url = json['url'] as String?;
    final memo = json['memo'];
    if (url != null && memo is Map) memos[url] = memo.cast<String, Object?>();
  }
}

/// The `memo` objects extensions attach to manga and chapters, by source id and URL.
class MihonMemos {
  final _manga = <int, Map<String, Map<String, Object?>>>{};
  final _chapters = <int, Map<String, Map<String, Object?>>>{};

  Map<String, Map<String, Object?>> manga(int sourceId) => _manga.putIfAbsent(sourceId, () => {});
  Map<String, Map<String, Object?>> chapters(int sourceId) => _chapters.putIfAbsent(sourceId, () => {});
}

/// The host's `image` or `cover` answer as a URI: its saved file (`path`, Android) or its bytes (`data`, base64, the
/// iOS runtime) as a `data:` URI; null when it has neither.
String? mihonImageUri(Map<String, Object?> answer) {
  final path = answer['path'] as String?;
  if (path != null && path.isNotEmpty) return Uri.file(path).toString();
  final data = answer['data'] as String?;
  if (data == null || data.isEmpty) return null;
  final type = (answer['contentType'] as String?)?.split(';').first.trim();
  return 'data:${type == null || !type.contains('/') ? 'application/octet-stream' : type};base64,$data';
}

/// The host's `image` or `cover` answer as bytes; null when it has neither a file nor data.
Future<Uint8List?> mihonImageBytes(Map<String, Object?> answer) async {
  final path = answer['path'] as String?;
  if (path != null && path.isNotEmpty) return File(path).readAsBytes();
  final data = answer['data'] as String?;
  if (data == null || data.isEmpty) return null;
  // Covers load by the dozen as a list scrolls: their base64 is decoded off the UI thread.
  if (data.length > 32 * 1024) return Isolate.run(() => base64Decode(data), debugName: 'cover-base64');
  return base64Decode(data);
}
