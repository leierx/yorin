/// The state behind Search's results split by type (iOS `UnifiedSearchView`): "In your library" first, then Movies,
/// TV shows, Anime (AniList's catalog, then your anime sources), Manga (every enabled manga source) and Books.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/providers.dart';
import 'global_search_model.dart';
import 'media_search_service.dart';
import 'search_hit.dart';
import 'search_logic.dart';
import 'search_preferences.dart';

/// Debounce before typing starts a search (iOS `UnifiedSearchView.debounce`).
const searchDebounce = Duration(milliseconds: 600);

/// Which global-search instance the unified view uses for its manga row.
const unifiedMangaScope = 'unified';

/// One unified search: its scope, and which page owns it (the Search tab, or a section's own search pushed from
/// Modern Browse, which must not share the tab's results).
class UnifiedSearchKey {
  const UnifiedSearchKey(this.scope, [this.instance = tab]);

  static const tab = 'tab';

  final SearchScope scope;
  final String instance;

  /// The global-search instance of its manga row.
  String get mangaScope => instance == tab ? unifiedMangaScope : '$unifiedMangaScope-$instance';

  @override
  bool operator ==(Object other) => other is UnifiedSearchKey && other.scope == scope && other.instance == instance;

  @override
  int get hashCode => Object.hash(scope, instance);
}

class UnifiedSearchState {
  const UnifiedSearchState({
    this.searched = '',
    this.library = const [],
    this.movies,
    this.shows,
    this.anime,
    this.animeSources,
    this.books,
  });

  /// The query the results are for; empty before a search.
  final String searched;
  final List<SearchHit> library;

  /// Null while that section is still asking.
  final List<SearchHit>? movies;
  final List<SearchHit>? shows;
  final List<SearchHit>? anime;
  final List<SearchHit>? animeSources;
  final List<SearchHit>? books;

  UnifiedSearchState copyWith({
    String? searched,
    List<SearchHit>? library,
    List<SearchHit>? Function()? movies,
    List<SearchHit>? Function()? shows,
    List<SearchHit>? Function()? anime,
    List<SearchHit>? Function()? animeSources,
    List<SearchHit>? Function()? books,
  }) =>
      UnifiedSearchState(
        searched: searched ?? this.searched,
        library: library ?? this.library,
        movies: movies != null ? movies() : this.movies,
        shows: shows != null ? shows() : this.shows,
        anime: anime != null ? anime() : this.anime,
        animeSources: animeSources != null ? animeSources() : this.animeSources,
        books: books != null ? books() : this.books,
      );

  /// The result rows for [sections], with [mangaHits] under Manga.
  List<SearchRow<SearchHit>> rows(Set<SearchSection> sections, List<SearchHit> mangaHits) {
    final hits = <SearchSection, List<SearchHit>>{
      SearchSection.library: library,
      SearchSection.movies: movies ?? const [],
      SearchSection.shows: shows ?? const [],
      SearchSection.anime: [...?anime, ...?animeSources],
      SearchSection.manga: mangaHits,
      SearchSection.books: books ?? const [],
    };
    return UnifiedSearch.group(UnifiedSearch.scoped(hits, sections, (h) => h.kind), key: (h) => h.key);
  }

  /// The sections still asking.
  Set<SearchSection> loading(Set<SearchSection> sections, {required bool mangaLoading}) => {
        if (movies == null) SearchSection.movies,
        if (shows == null) SearchSection.shows,
        if (anime == null || animeSources == null) SearchSection.anime,
        if (mangaLoading) SearchSection.manga,
        if (books == null) SearchSection.books,
      }.intersection(sections);
}

abstract final class UnifiedSearchLogic {
  /// Takes [moved] out of Movies and TV shows (by id) and, when the scope shows Anime, adds those not there yet under
  /// Anime (iOS `moveDetectedAnime`).
  static UnifiedSearchState moveDetectedAnime(UnifiedSearchState state, List<SearchHit> moved, {required bool toAnime}) {
    final ids = {for (final hit in moved) hit.id};
    final known = {for (final hit in state.anime ?? const <SearchHit>[]) hit.id};
    return state.copyWith(
      movies: () => state.movies?.where((h) => !ids.contains(h.id)).toList(),
      shows: () => state.shows?.where((h) => !ids.contains(h.id)).toList(),
      anime: () => toAnime ? [...?state.anime, ...moved.where((h) => !known.contains(h.id))] : state.anime,
    );
  }
}

/// Every manga source's results, first page each, in source order.
List<SearchHit> mangaHitsOf(GlobalSearchState global) => [
      for (final row in global.rows)
        if (row.state case SourceSearchResults(:final items))
          for (final item in items) SearchHit.manga(item, row.source.id),
    ];

class UnifiedSearchNotifier extends Notifier<UnifiedSearchState> {
  UnifiedSearchNotifier(this.key);
  final UnifiedSearchKey key;

  SearchScope get scope => key.scope;

  int _generation = 0;

  @override
  UnifiedSearchState build() => const UnifiedSearchState();

  /// The rows the scope shows: its sections less those of the modes that are off.
  Set<SearchSection> get sections =>
      scope.sections.difference(SearchScope.hiddenSections(ref.read(searchModesProvider)));

  /// Clears the results (the field was emptied).
  void clear() {
    _generation++;
    state = const UnifiedSearchState();
  }

  /// Starts searching [raw]; [record] adds it to the history (submit, a tap on a recent search).
  Future<void> start(String raw, {bool record = true}) async {
    final text = raw.trim();
    if (text.isEmpty) return;
    if (record) await ref.read(searchPreferencesProvider.notifier).recordSearch(text);
    if (!ref.mounted) return;
    final generation = ++_generation;
    final sections = this.sections;
    final video = sections.any(const {SearchSection.movies, SearchSection.shows, SearchSection.anime}.contains);
    final wantsAnime = sections.contains(SearchSection.anime);
    final wantsBooks = sections.contains(SearchSection.books);
    state = UnifiedSearchState(
      searched: text,
      movies: video ? null : const [],
      shows: video ? null : const [],
      anime: wantsAnime ? null : const [],
      animeSources: wantsAnime ? null : const [],
      books: wantsBooks ? null : const [],
    );
    bool current() => ref.mounted && generation == _generation;
    final media = ref.read(mediaSearchServiceProvider);

    if (sections.contains(SearchSection.manga)) {
      ref.read(globalSearchProvider(key.mangaScope).notifier).search(text);
    }
    Future<void> run(Future<void> Function() job) async {
      try {
        await job();
      } catch (_) {
        // A section that fails shows nothing; the others carry on.
      }
    }

    await Future.wait([
      run(() async {
        final found = await _searchLibrary(text, media);
        if (current()) state = state.copyWith(library: found);
      }),
      if (video)
        run(() async {
          final found = await media.catalogs(text);
          if (!current()) return;
          final extra = found[SearchSection.anime] ?? const [];
          state = state.copyWith(
            movies: () => found[SearchSection.movies] ?? const [],
            shows: () => found[SearchSection.shows] ?? const [],
            anime: () => wantsAnime && extra.isNotEmpty ? [...?state.anime, ...extra] : state.anime,
          );
          // The cards found to be anime in the background move under Anime later (iOS `moveDetectedAnime`).
          final moved = await media.detectedAnime(text);
          if (!current() || moved.isEmpty) return;
          state = UnifiedSearchLogic.moveDetectedAnime(state, moved, toAnime: wantsAnime);
        }),
      if (wantsAnime) ...[
        run(() async {
          final found = await media.anime(text);
          if (current()) state = state.copyWith(anime: () => [...found, ...?state.anime]);
        }),
        run(() async {
          final found = await media.animeSources(text);
          if (current()) state = state.copyWith(animeSources: () => found);
        }),
      ],
      if (wantsBooks)
        run(() async {
          final found = await media.books(text);
          if (current()) state = state.copyWith(books: () => found);
        }),
    ]);
    // A section whose service threw stays "loading"; settle it so no placeholder is left behind.
    if (current()) {
      state = state.copyWith(
        movies: () => state.movies ?? const [],
        shows: () => state.shows ?? const [],
        anime: () => state.anime ?? const [],
        animeSources: () => state.animeSources ?? const [],
        books: () => state.books ?? const [],
      );
    }
  }

  Future<List<SearchHit>> _searchLibrary(String text, MediaSearchService media) async {
    final titles = ref.read(mangaRepositoryProvider).library();
    final mangaHits = [
      for (final item in titles)
        if (UnifiedSearch.libraryMatches(title: item.manga.title, query: text)) SearchHit.libraryManga(item.manga),
    ];
    final mediaHits = await media.libraryMedia(text).catchError((_) => const <SearchHit>[]);
    return [...mediaHits.where((h) => UnifiedSearch.libraryMatches(title: h.title, query: text)), ...mangaHits];
  }
}

final unifiedSearchProvider = NotifierProvider.autoDispose.family<UnifiedSearchNotifier, UnifiedSearchState, UnifiedSearchKey>(
  UnifiedSearchNotifier.new,
);
