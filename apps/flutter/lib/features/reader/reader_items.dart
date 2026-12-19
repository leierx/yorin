/// What the viewers show (iOS `ReaderItem`, J2K's `ChapterTransition`): the pages of every chapter loaded so far,
/// in reading order, each chapter followed by its transition to the next. The next chapter's pages are appended
/// after the transition, so swiping or scrolling past it goes straight into the next chapter.
library;

import '../../domain/manga.dart';

sealed class ReaderItem {
  const ReaderItem();

  /// A stable key per item, for the viewers' widgets.
  String get id;
}

/// A page of the chapter at [chapter] (its index in `ReaderArgs.chapters`), [index] counted from 0 in its chapter.
final class PageItem extends ReaderItem {
  const PageItem({required this.chapter, required this.index, required this.page});
  final int chapter;
  final int index;
  final ReaderPage page;

  @override
  String get id => '$chapter-$index';
}

/// The end of the chapter at [from]; [to] is the next chapter to read, or null at the newest one.
final class TransitionItem extends ReaderItem {
  const TransitionItem({required this.from, this.to});
  final int from;
  final int? to;

  @override
  String get id => 'transition-$from';
}

abstract final class ReaderItems {
  /// The pages of [chapter] among [items], in order.
  static List<ReaderPage> pagesOf(List<ReaderItem> items, int chapter) => [
        for (final item in items)
          if (item is PageItem && item.chapter == chapter) item.page,
      ];

  /// The position of page [index] of [chapter], or null when it is not loaded.
  static int? positionOf(List<ReaderItem> items, int chapter, int index) {
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      if (item is PageItem && item.chapter == chapter && item.index == index) return i;
    }
    return null;
  }

  /// The pages after [position] (the next [count] of them, across chapters), for preloading.
  static List<ReaderPage> ahead(List<ReaderItem> items, int position, int count) => [
        for (var i = position + 1; i < items.length; i++)
          if (items[i] case PageItem(:final page)) page,
      ].take(count).toList();
}

/// A chapter's page on its source's site (iOS `ReaderModel.webURL(chapterURL:baseURL:)`): an absolute http(s) URL
/// as it is, a relative one completed with the site's address, as J2K's `getChapterUrl`. Null without a site.
Uri? chapterWebUrl(String chapterUrl, String? baseUrl) {
  if (chapterUrl.startsWith('http://') || chapterUrl.startsWith('https://')) return Uri.tryParse(chapterUrl);
  final base = baseUrl?.trim();
  if (base == null || base.isEmpty) return null;
  final root = base.endsWith('/') ? base.substring(0, base.length - 1) : base;
  final path = chapterUrl.startsWith('/') ? chapterUrl : '/$chapterUrl';
  return Uri.tryParse(root + path);
}
