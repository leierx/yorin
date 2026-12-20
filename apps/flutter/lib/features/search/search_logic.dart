/// Pure search rules, ported from iOS `UnifiedSearch` (`MediaCore`), `SearchScope` and `SearchHistory`
/// (`App/Browse/BrowseSearchLogic.swift`). No Flutter imports.
library;

import '../../data/db/records.dart' show MangaRecord;

/// The result rows of Search, in display order (iOS `UnifiedSearch.Section`).
enum SearchSection {
  library('In your library'),
  movies('Movies'),
  shows('TV shows'),
  anime('Anime'),
  manga('Manga'),
  books('Books');

  const SearchSection(this.title);
  final String title;

  /// The section an add-on catalog item of [type] belongs to (Stremio's `movie`, `series`, `anime`, `tv` ...).
  static SearchSection? forCatalogType(String type) => switch (type.toLowerCase()) {
        'movie' || 'movies' || 'film' => SearchSection.movies,
        'series' || 'show' || 'tv' || 'tvshow' || 'channel' => SearchSection.shows,
        'anime' => SearchSection.anime,
        _ => null,
      };
}

/// What the Search tab searches (iOS `SearchScope`).
enum SearchScope {
  all('All'),
  manga('Manga'),
  anime('Anime'),
  moviesTV('Movies & TV'),
  novels('Books');

  const SearchScope(this.title);
  final String title;

  /// The result rows the scope shows; "In your library" keeps only titles of these types.
  Set<SearchSection> get sections => switch (this) {
        SearchScope.all => SearchSection.values.toSet(),
        SearchScope.manga => {SearchSection.library, SearchSection.manga},
        SearchScope.anime => {SearchSection.library, SearchSection.anime},
        SearchScope.moviesTV => {SearchSection.library, SearchSection.movies, SearchSection.shows},
        SearchScope.novels => {SearchSection.library, SearchSection.books},
      };

  bool get includesManga => this == SearchScope.all || this == SearchScope.manga;
  bool get includesAnime => this == SearchScope.all || this == SearchScope.anime;

  /// The capsules offered: All, and one per mode that is on, in the scopes' order.
  static List<SearchScope> available(Iterable<SearchScope> modes) {
    final on = modes.toSet();
    return [for (final scope in SearchScope.values) if (scope == SearchScope.all || on.contains(scope)) scope];
  }

  /// The result rows of the modes that are off, left out of every scope.
  static Set<SearchSection> hiddenSections(Iterable<SearchScope> modes) {
    final on = modes.toSet();
    return {
      for (final scope in SearchScope.values)
        if (scope != SearchScope.all && !on.contains(scope)) ...scope.sections.difference({SearchSection.library}),
    };
  }
}

/// A section's results: [items] are all of them, [preview] what the row shows before "Show all".
class SearchRow<T> {
  const SearchRow({required this.section, required this.items, this.previewLimit = 12});
  final SearchSection section;
  final List<T> items;
  final int previewLimit;

  List<T> get preview => items.length <= previewLimit ? items : items.sublist(0, previewLimit);

  /// "Show all" counts when the row hides some.
  bool get hasMore => items.length > previewLimit;
}

/// One place in the results: a section's row once it has results, else its loading placeholder.
sealed class SearchSlot<T> {
  const SearchSlot();
  SearchSection get section;
}

class RowSlot<T> extends SearchSlot<T> {
  const RowSlot(this.row);
  final SearchRow<T> row;
  @override
  SearchSection get section => row.section;
}

class LoadingSlot<T> extends SearchSlot<T> {
  const LoadingSlot(this.section);
  @override
  final SearchSection section;
}

abstract final class UnifiedSearch {
  /// The sections in display order, empty ones dropped. Items repeat across catalogs: within a section the first
  /// of each key stays; catalog sections drop what "In your library" already shows.
  static List<SearchRow<T>> group<T>(
    Map<SearchSection, List<T>> hits, {
    required String Function(T) key,
    int previewLimit = 12,
  }) {
    final libraryKeys = {for (final item in hits[SearchSection.library] ?? const []) normalizedKey(key(item))};
    final rows = <SearchRow<T>>[];
    for (final section in SearchSection.values) {
      final seen = <String>{};
      final items = <T>[];
      for (final item in hits[section] ?? const <Never>[]) {
        final k = normalizedKey(key(item));
        if (!seen.add(k)) continue;
        if (section != SearchSection.library && libraryKeys.contains(k)) continue;
        items.add(item);
      }
      if (items.isNotEmpty) rows.add(SearchRow(section: section, items: items, previewLimit: previewLimit));
    }
    return rows;
  }

  /// The results in section order: each section's row, or its placeholder while it is still loading.
  static List<SearchSlot<T>> slots<T>(List<SearchRow<T>> rows, Set<SearchSection> loading) {
    final bySection = <SearchSection, SearchRow<T>>{};
    for (final row in rows) {
      bySection.putIfAbsent(row.section, () => row);
    }
    return [
      for (final section in SearchSection.values)
        if (bySection[section] case final row?)
          RowSlot(row)
        else if (loading.contains(section))
          LoadingSlot<T>(section),
    ];
  }

  /// A search started from inside a section shows only that section's types: the sections not in [sections] are
  /// dropped and "In your library" keeps only the titles whose own type is one of them.
  static Map<SearchSection, List<T>> scoped<T>(
    Map<SearchSection, List<T>> hits,
    Set<SearchSection> sections,
    SearchSection? Function(T) librarySection,
  ) {
    final kept = {for (final e in hits.entries) if (sections.contains(e.key)) e.key: e.value};
    final library = kept[SearchSection.library];
    if (library != null) {
      kept[SearchSection.library] = [
        for (final item in library)
          if (librarySection(item) case final s? when sections.contains(s)) item,
      ];
    }
    return kept;
  }

  /// Lowercased, accents and punctuation dropped, spaces collapsed: "Spirited Away!" and "spirited away" match.
  static String normalizedKey(String text) {
    final buffer = StringBuffer();
    for (final rune in text.runes) {
      final folded = _fold(String.fromCharCode(rune)).toLowerCase();
      for (final r in folded.runes) {
        final c = String.fromCharCode(r);
        buffer.write(_isAlphanumeric(c) ? c : ' ');
      }
    }
    return buffer.toString().split(' ').where((w) => w.isNotEmpty).join(' ');
  }

  /// Whether a library title matches the query: every word of the query appears in the title (any order).
  static bool libraryMatches({required String title, required String query}) {
    final words = normalizedKey(query).split(' ').where((w) => w.isNotEmpty);
    if (words.isEmpty) return false;
    final haystack = normalizedKey(title);
    return words.every(haystack.contains);
  }

  static bool _isAlphanumeric(String c) {
    final u = c.codeUnitAt(0);
    if ((u >= 0x30 && u <= 0x39) || (u >= 0x61 && u <= 0x7A) || (u >= 0x41 && u <= 0x5A)) return true;
    // Letters of other scripts count (Japanese, Cyrillic ...): anything that changes under case folding or sits
    // outside the ASCII punctuation, symbol and space ranges and the general punctuation blocks.
    if (u < 0x80) return false;
    if (u >= 0x2000 && u <= 0x206F) return false; // general punctuation
    if (u >= 0x3000 && u <= 0x303F) return false; // CJK punctuation
    if (u >= 0xFF00 && u <= 0xFF0F) return false; // fullwidth punctuation
    if (u >= 0x00A0 && u <= 0x00BF) return false; // Latin-1 punctuation and symbols
    if (u == 0xD7 || u == 0xF7) return false;
    return true;
  }

  static const _accents = {
    'àáâãäåāăą': 'a', 'çćĉċč': 'c', 'ďđ': 'd', 'èéêëēĕėęě': 'e', 'ĝğġģ': 'g', 'ĥħ': 'h', 'ìíîïĩīĭįı': 'i',
    'ĵ': 'j', 'ķ': 'k', 'ĺļľŀł': 'l', 'ñńņňŉ': 'n', 'òóôõöøōŏő': 'o', 'ŕŗř': 'r', 'śŝşš': 's', 'ţťŧ': 't',
    'ùúûüũūŭůűų': 'u', 'ŵ': 'w', 'ýÿŷ': 'y', 'źżž': 'z', //
    'ÀÁÂÃÄÅĀĂĄ': 'A', 'ÇĆĈĊČ': 'C', 'ĎĐ': 'D', 'ÈÉÊËĒĔĖĘĚ': 'E', 'ÌÍÎÏĨĪĬĮİ': 'I', 'ÑŃŅŇ': 'N',
    'ÒÓÔÕÖØŌŎŐ': 'O', 'ÙÚÛÜŨŪŬŮŰŲ': 'U', 'ÝŸ': 'Y', 'ŚŜŞŠ': 'S', 'ŹŻŽ': 'Z',
  };

  static String _fold(String c) {
    for (final entry in _accents.entries) {
      if (entry.key.contains(c)) return entry.value;
    }
    return c;
  }
}

/// Recent browse and global searches, newest first (iOS `SearchHistory`).
abstract final class SearchHistory {
  /// How many searches are kept.
  static const limit = 20;

  /// [history] with [query] moved (or added) to the front. Case-insensitive duplicates are dropped, blank queries
  /// ignored, and the list capped at [limit].
  static List<String> adding(String query, List<String> history, {int limit = SearchHistory.limit}) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return history;
    final rest = history.where((h) => h.toLowerCase() != trimmed.toLowerCase());
    return [trimmed, ...rest].take(limit).toList();
  }

  static List<String> removing(String query, List<String> history) => [
        for (final h in history) if (h != query) h,
      ];

  /// Searches to suggest while typing: all of them for an empty field, else those containing the text (but not the
  /// exact text, which is already in the field).
  static List<String> suggestions(String text, List<String> history) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return history;
    final lower = trimmed.toLowerCase();
    return [
      for (final h in history)
        if (h.toLowerCase().contains(lower) && h.toLowerCase() != lower) h,
    ];
  }
}

/// Titles compared the way a reader would (iOS `TitleNormalizer`): case, accents, width, punctuation and spacing do
/// not matter, so "Kaguya-sama: Love Is War" and "kaguya sama love is war" are the same series.
String normalizeTitle(String title) {
  final out = StringBuffer();
  for (final rune in title.toLowerCase().runes) {
    var r = rune;
    // Full-width forms (Ａ, １) as their ASCII letters and digits.
    if (r >= 0xFF01 && r <= 0xFF5E) r -= 0xFEE0;
    final char = _foldAccent(String.fromCharCode(r));
    if (_alphanumeric.hasMatch(char)) out.write(char);
  }
  return out.toString();
}

final _alphanumeric = RegExp(r'^[\p{L}\p{N}]+$', unicode: true);

const _accents = {
  'àáâãäåāăą': 'a', 'çćĉċč': 'c', 'ďđ': 'd', 'èéêëēĕėęě': 'e', 'ĝğġģ': 'g', 'ĥħ': 'h', 'ìíîïĩīĭįı': 'i', 'ĵ': 'j',
  'ķ': 'k', 'ĺļľŀł': 'l', 'ñńņňŉ': 'n', 'òóôõöøōŏő': 'o', 'ŕŗř': 'r', 'śŝşšș': 's', 'ţťŧț': 't',
  'ùúûüũūŭůűų': 'u', 'ŵ': 'w', 'ýÿŷ': 'y', 'źżž': 'z', 'æ': 'ae', 'œ': 'oe', 'ß': 'ss',
};

String _foldAccent(String char) {
  for (final entry in _accents.entries) {
    if (entry.key.contains(char)) return entry.value;
  }
  return char;
}

/// Library entries that are probably the same series as [manga] (iOS `DuplicateFinder.duplicates`): another library
/// row whose normalised title equals [manga]'s. Entries on other sources come first.
List<MangaRecord> duplicateManga(MangaRecord manga, List<MangaRecord> library) {
  final wanted = normalizeTitle(manga.title);
  if (wanted.isEmpty) return const [];
  final matches = [
    for (final candidate in library)
      if (candidate.favorite && candidate.id != manga.id && normalizeTitle(candidate.title) == wanted) candidate,
  ];
  final others = [for (final m in matches) if (m.source != manga.source) m];
  final same = [for (final m in matches) if (m.source == manga.source) m];
  return [...others, ...same];
}
