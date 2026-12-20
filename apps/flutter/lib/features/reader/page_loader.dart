/// Reader page bytes, fetched ahead of the page shown and kept in a size-bounded memory cache (Zangetsu's reader
/// prefetch idea, docs/flutter-rewrite.md section 10). Each page's pixel size is read from the file header as the
/// bytes arrive, so the reader reserves the slot before anything is decoded; decoding happens at display width in
/// the page widget, never here.
library;

import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/painting.dart' show Rect, Size;
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/manga.dart';
import '../../sources/manga_source.dart';
import 'image_header.dart';
import 'page_disk_cache.dart';

class LoadedPage {
  const LoadedPage(this.bytes, this.size);
  final Uint8List bytes;
  final ImageSize? size;
}

/// A page's pixel size: from its file header, or, for a format the header reader does not know (AVIF, HEIC), from
/// the engine's own reading of the header (no decode). Null when neither can tell, so the slot keeps its placeholder.
Future<ImageSize?> measurePage(Uint8List bytes) async {
  final quick = readImageSize(bytes);
  if (quick != null || bytes.length < 16) return quick;
  try {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    try {
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      try {
        return descriptor.width > 0 && descriptor.height > 0 ? ImageSize(descriptor.width, descriptor.height) : null;
      } finally {
        descriptor.dispose();
      }
    } finally {
      buffer.dispose();
    }
  } catch (_) {
    return null;
  }
}

/// Downloads [url] with [headers].
typedef BytesFetcher = Future<Uint8List> Function(String url, Map<String, String> headers);

/// Least recently used pages, at most [maxBytes] in total.
class PageBytesCache {
  PageBytesCache({this.maxBytes = 96 * 1024 * 1024});
  final int maxBytes;
  final _entries = <String, LoadedPage>{};
  int _total = 0;

  int get totalBytes => _total;
  int get length => _entries.length;

  LoadedPage? get(String key) {
    final page = _entries.remove(key);
    if (page != null) _entries[key] = page;
    return page;
  }

  void put(String key, LoadedPage page) {
    final old = _entries.remove(key);
    if (old != null) _total -= old.bytes.length;
    _entries[key] = page;
    _total += page.bytes.length;
    while (_total > maxBytes && _entries.length > 1) {
      final oldest = _entries.keys.first;
      _total -= _entries.remove(oldest)!.bytes.length;
    }
  }
}

class PageLoader {
  static final bool _inWidgetTest = Platform.environment.containsKey('FLUTTER_TEST');

  PageLoader({required this.source, required this.fetch, PageBytesCache? cache, this.disk})
      : cache = cache ?? PageBytesCache();

  final MangaSource source;
  final BytesFetcher fetch;
  final PageBytesCache cache;

  /// The cache directory tier; null keeps pages in memory only.
  final PageDiskCache? disk;

  /// Counts how often a page size became known, so a strip can re-measure its slots when pages above arrive.
  final sizeVersion = ValueNotifier<int>(0);
  final _inFlight = <String, Future<LoadedPage>>{};

  /// Sizes outlive evicted bytes, so slots keep their height when a page scrolled far away is dropped.
  final _sizes = <String, ImageSize>{};

  String keyOf(ReaderPage page) => '${source.id}|${page.url}|${page.imageUrl ?? ''}|${page.index}';

  /// The page's bytes when they are already here, so a cached page shows in the same frame.
  LoadedPage? peek(ReaderPage page) => cache.get(keyOf(page));

  ImageSize? sizeOf(ReaderPage page) => _sizes[keyOf(page)];

  /// The content rectangle (fractions of the page) found for "crop borders"; a page without one shows whole.
  final _crops = <String, Rect?>{};

  /// Whether the crop of [page] was looked for already (a null crop is a result too).
  bool hasCrop(ReaderPage page) => _crops.containsKey(keyOf(page));
  Rect? cropOf(ReaderPage page) => _crops[keyOf(page)];

  void setCrop(ReaderPage page, Rect? crop) {
    _crops[keyOf(page)] = crop;
    sizeVersion.value++;
  }

  /// The pixel size the page shows at: its file size cut to the crop, or null until the header is read.
  Size? displaySizeOf(ReaderPage page, {required bool crop}) {
    final size = sizeOf(page);
    if (size == null || size.width == 0 || size.height == 0) return null;
    final rect = crop ? cropOf(page) : null;
    return Size(size.width * (rect?.width ?? 1), size.height * (rect?.height ?? 1));
  }

  Future<LoadedPage> load(ReaderPage page) {
    final key = keyOf(page);
    final cached = cache.get(key);
    if (cached != null) return Future.value(cached);
    return _inFlight[key] ??= _download(page).then((loaded) {
      cache.put(key, loaded);
      if (loaded.size case final size?) {
        if (_sizes[key] != size) {
          _sizes[key] = size;
          sizeVersion.value++;
        }
      }
      return loaded;
    }).whenComplete(() {
      // A block body: returning the removed future would make this future wait for itself.
      _inFlight.remove(key);
    });
  }

  Future<LoadedPage> _download(ReaderPage page) async {
    final diskKey = keyOf(page);
    // The disk tier first: a page read before costs no request and no extension call.
    final onDisk = await disk?.read(diskKey);
    if (onDisk != null) return LoadedPage(onDisk, await measurePage(onDisk));
    final url = await source.imageUrl(page);
    if (url.startsWith('data:')) {
      // A Mihon extension's page arrives as base64 (megabytes): decoded on a background isolate, not in a page turn.
      // Widget tests run on fake time, where an isolate's answer never arrives: there it is decoded inline.
      final bytes = url.length > 64 * 1024 && !_inWidgetTest
          ? await Isolate.run(() => UriData.parse(url).contentAsBytes(), debugName: 'page-data-uri')
          : UriData.parse(url).contentAsBytes();
      return LoadedPage(bytes, await measurePage(bytes));
    }
    if (url.startsWith('file:')) {
      final bytes = await File.fromUri(Uri.parse(url)).readAsBytes();
      return LoadedPage(bytes, await measurePage(bytes));
    }
    final bytes = await fetch(url, source.headers);
    unawaited(disk?.write(diskKey, bytes));
    return LoadedPage(bytes, await measurePage(bytes));
  }

  /// Starts loading up to [count] pages from [from]; failures are left for the page to show when it is reached.
  void prefetch(List<ReaderPage> pages, int from, {int count = 3}) {
    for (var i = from; i < from + count && i < pages.length; i++) {
      if (i < 0) continue;
      unawaited(load(pages[i]).then<void>((_) {}, onError: (Object _) {}));
    }
  }
}

/// The reader's HTTP client until the shared one with the cookie jar lands (docs/flutter-rewrite.md section 2).
final readerDioProvider = Provider<Dio>((ref) {
  final dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 20), receiveTimeout: const Duration(seconds: 60)));
  ref.onDispose(dio.close);
  return dio;
});

BytesFetcher dioFetcher(Dio dio) => (url, headers) async {
      final response = await dio.get<List<int>>(
        url,
        options: Options(responseType: ResponseType.bytes, headers: headers),
      );
      final data = response.data ?? const <int>[];
      return data is Uint8List ? data : Uint8List.fromList(data);
    };

/// One loader per source while a reader is open; its cache spans the chapters read in that session.
final pageLoaderProvider = Provider.autoDispose.family<PageLoader?, int>((ref, sourceId) {
  final source = ref.watch(sourceByIdProvider(sourceId));
  if (source == null) return null;
  final loader = PageLoader(
    source: source,
    fetch: dioFetcher(ref.watch(readerDioProvider)),
    disk: ref.watch(pageDiskCacheProvider),
  );
  ref.onDispose(loader.sizeVersion.dispose);
  return loader;
});

/// The disk tier shared by every reader; tests override it with null or a temp directory.
final pageDiskCacheProvider = Provider<PageDiskCache?>((ref) => PageDiskCache());
