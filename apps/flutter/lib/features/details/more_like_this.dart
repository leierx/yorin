/// "More like this" on manga details (iOS `MoreLikeThisSection`, `Recommendations.swift`): AniList's
/// recommendations for the series as a row of covers behind a header that expands and collapses it. The choice is
/// remembered for every series; AniList is only asked once the row is expanded (by the tracked AniList entry, else
/// AniList's best match for the title). Tapping a cover searches the installed sources for its title.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/repositories/track_repository.dart';
import '../../data/settings/setting_keys.dart';
import '../../data/settings/setting_value.dart';
import '../../data/settings/settings_providers.dart';
import '../../design/haptics.dart';
import '../../design/theme.dart';
import '../../design/widgets/cover_image.dart';
import '../../design/widgets/ios_type.dart';
import '../../design/widgets/sf_symbol.dart';
import '../../domain/media/media_http.dart';
import '../../l10n/l10n.dart';
import '../settings/settings_keys.dart';
import 'details_database.dart';
import '../search/global_search_screen.dart' show openGlobalSearch;

/// Whether the row is expanded; one choice for every series (`DetailsExtras.moreLikeThisExpandedKey`).
const moreLikeThisExpandedKey = BoolKey('details.moreLikeThisExpanded', SettingKind.bool, true, synced: false);

/// One AniList recommendation.
class Recommendation {
  const Recommendation({required this.id, required this.title, this.cover, this.englishTitle});
  final int id;
  final String title;
  final String? cover;

  /// AniList's English title when it differs from [title]; shown instead with "English titles" on.
  final String? englishTitle;
}

abstract final class RecommendationMapping {
  static const limit = 15;
  static const endpoint = 'https://graphql.anilist.co';
  static const query = r'''
query ($id: Int, $search: String) {
  Media(id: $id, search: $search, type: MANGA, format_not_in: [NOVEL]) {
    id recommendations(sort: [RATING_DESC], perPage: 25) {
      nodes { rating mediaRecommendation { id title { userPreferred romaji english } coverImage { large } } }
    }
  }
}''';

  /// Best rated first (AniList's order among equals), without the series itself, repeats, untitled entries or ones
  /// voted down. Null when the answer has no `Media` (AniList has no such series).
  static List<Recommendation>? parse(String body) {
    final Object? root;
    try {
      root = jsonDecode(body);
    } on FormatException {
      throw const FormatException('AniList answered with something else');
    }
    if (root is! Map) return null;
    final media = root['data'] is Map ? (root['data'] as Map)['Media'] : null;
    if (media is! Map) return null;
    final recs = media['recommendations'];
    final nodes = [
      for (final (i, n) in ((recs is Map ? recs['nodes'] : null) as List? ?? const []).indexed)
        if (n is Map) (i, n),
    ]..sort((a, b) {
        final left = (a.$2['rating'] as num?)?.toInt() ?? 0;
        final right = (b.$2['rating'] as num?)?.toInt() ?? 0;
        return left == right ? a.$1.compareTo(b.$1) : right.compareTo(left);
      });
    final seen = <int>{if (media['id'] case final num id) id.toInt()};
    final result = <Recommendation>[];
    for (final (_, node) in nodes) {
      if (((node['rating'] as num?)?.toInt() ?? 0) < 0) continue;
      final entry = node['mediaRecommendation'];
      if (entry is! Map) continue;
      final id = (entry['id'] as num?)?.toInt();
      if (id == null || seen.contains(id)) continue;
      final title = entry['title'] is Map ? entry['title'] as Map : const {};
      final main = ((title['userPreferred'] ?? title['romaji'] ?? '') as String).trim();
      if (main.isEmpty) continue;
      seen.add(id);
      final cover = entry['coverImage'] is Map ? (entry['coverImage'] as Map)['large'] as String? : null;
      result.add(Recommendation(id: id, title: main, cover: cover, englishTitle: englishSubtitle(main, title['english'] as String?)));
      if (result.length == limit) break;
    }
    return result;
  }

  static String? englishSubtitle(String main, String? english) {
    final text = english?.trim();
    if (text == null || text.isEmpty) return null;
    return text.toLowerCase() == main.trim().toLowerCase() ? null : text;
  }
}

/// Where the row is: not asked yet, loading, the covers, nothing on AniList, or a failed request.
sealed class RecommendationsPhase {
  const RecommendationsPhase();
}

class RecommendationsLoading extends RecommendationsPhase {
  const RecommendationsLoading();
}

class RecommendationsLoaded extends RecommendationsPhase {
  const RecommendationsLoaded(this.items);
  final List<Recommendation> items;
}

class RecommendationsEmpty extends RecommendationsPhase {
  const RecommendationsEmpty();
}

class RecommendationsFailed extends RecommendationsPhase {
  const RecommendationsFailed();
}

/// The request for a series' recommendations: the AniList id when tracked, otherwise the title. Overridable in tests.
final recommendationsFetcherProvider = Provider<Future<List<Recommendation>?> Function({int? mediaId, required String title})>(
  (ref) {
    final http = DioMediaHttp();
    return ({int? mediaId, required String title}) async {
      final response = await http.send(
        MediaHttpMethod.post,
        RecommendationMapping.endpoint,
        headers: const {'Content-Type': 'application/json', 'Accept': 'application/json'},
        body: Uint8List.fromList(utf8.encode(jsonEncode({
          'query': RecommendationMapping.query,
          'variables': mediaId != null ? {'id': mediaId} : {'search': title},
        }))),
      );
      // AniList answers 404 for a series it does not know: nothing to recommend.
      if (response.status == 404) return null;
      if (response.status != 200) throw StateError('AniList answered ${response.status}');
      return RecommendationMapping.parse(response.text);
    };
  },
);

/// Where [RecommendationCache] is saved: iOS `RecommendationCache.key` in the user defaults, on this device only.
const recommendationCacheKey = StringKey('anilist_recommendations_v2', SettingKind.string, '', synced: false);

/// iOS `RecommendationCache`: recommendations per series, kept for a week so details pages do not ask AniList each
/// time, and saved in the settings store so they survive a relaunch. Expired entries are dropped on each save.
class RecommendationCache {
  RecommendationCache._(this._entries);

  static const lifetime = Duration(days: 7);

  /// The cache saved as [encoded] (empty or unreadable: nothing cached).
  factory RecommendationCache.decode(String? encoded) {
    final entries = <String, (DateTime, List<Recommendation>)>{};
    if (encoded != null && encoded.isNotEmpty) {
      try {
        final root = jsonDecode(encoded);
        if (root is Map) {
          for (final MapEntry(:key, :value) in root.entries) {
            if (key is! String || value is! Map) continue;
            final date = value['date'];
            final items = value['items'];
            if (date is! int || items is! List) continue;
            entries[key] = (
              DateTime.fromMillisecondsSinceEpoch(date),
              [
                for (final item in items)
                  if (item case {'id': final int id, 'title': final String title})
                    Recommendation(
                      id: id,
                      title: title,
                      cover: item['cover'] is String ? item['cover'] as String : null,
                      englishTitle: item['englishTitle'] is String ? item['englishTitle'] as String : null,
                    ),
              ],
            );
          }
        }
      } on FormatException {
        // A damaged save: start again.
      }
    }
    return RecommendationCache._(entries);
  }

  final Map<String, (DateTime, List<Recommendation>)> _entries;

  static bool isFresh(DateTime date, DateTime now) {
    final age = now.difference(date);
    return !age.isNegative && age < lifetime;
  }

  /// The saved recommendations, while less than a week old.
  List<Recommendation>? cached(int mangaId, {DateTime? now}) {
    final entry = _entries['$mangaId'];
    if (entry == null || !isFresh(entry.$1, now ?? DateTime.now())) return null;
    return entry.$2;
  }

  /// Saves a series' recommendations and drops expired ones; returns the cache to save.
  String store(List<Recommendation> items, int mangaId, {DateTime? now}) {
    final at = now ?? DateTime.now();
    _entries.removeWhere((_, entry) => !isFresh(entry.$1, at));
    _entries['$mangaId'] = (at, items);
    return encode();
  }

  String encode() => jsonEncode({
        for (final MapEntry(:key, :value) in _entries.entries)
          key: {
            'date': value.$1.millisecondsSinceEpoch,
            'items': [
              for (final r in value.$2)
                {'id': r.id, 'title': r.title, 'cover': ?r.cover, 'englishTitle': ?r.englishTitle},
            ],
          },
      });
}

/// The saved cache, read once from the settings store (in memory only while the store is not open, as in tests).
RecommendationCache? _cache;

Future<RecommendationCache> _loadCache(Ref ref) async {
  if (_cache case final cache?) return cache;
  String? saved;
  try {
    saved = (await ref.read(settingsStoreProvider.future)).get(recommendationCacheKey);
  } catch (_) {}
  return _cache ??= RecommendationCache.decode(saved);
}

/// A series' recommendations, by manga id and title.
final recommendationsProvider = FutureProvider.autoDispose.family<List<Recommendation>, (int, String)>((ref, key) async {
  final (mangaId, title) = key;
  final cache = await _loadCache(ref);
  if (cache.cached(mangaId) case final cached?) return cached;
  int? tracked;
  try {
    final db = await ref.read(appDatabaseProvider.future);
    for (final t in TrackRepository(db).tracksOf(mangaId)) {
      if (t.syncId == 2 && t.mediaId > 0) {
        tracked = t.mediaId;
        break;
      }
    }
  } catch (_) {}
  final items = await ref.read(recommendationsFetcherProvider)(mediaId: tracked, title: title) ?? const [];
  final encoded = cache.store(items, mangaId);
  try {
    await (await ref.read(settingsStoreProvider.future)).set(recommendationCacheKey, encoded);
  } catch (_) {}
  return items;
}, retry: (_, _) => null);

/// The section: the header row, then while expanded the covers, a spinner, "No recommendations on AniList" or
/// "Couldn't load recommendations" with Retry. Full width on the page background, 20 points in from the margins.
class MoreLikeThisSection extends ConsumerWidget {
  const MoreLikeThisSection({super.key, required this.mangaId, required this.title});
  final int mangaId;
  final String title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final expanded = ref.watch(boolSettingProvider(moreLikeThisExpandedKey));
    final key = (mangaId, title);
    final RecommendationsPhase phase = !expanded
        ? const RecommendationsLoading()
        : switch (ref.watch(recommendationsProvider(key))) {
            AsyncData(:final value) => value.isEmpty ? const RecommendationsEmpty() : RecommendationsLoaded(value),
            AsyncError() => const RecommendationsFailed(),
            _ => const RecommendationsLoading(),
          };
    Widget message(String text) => Text(text, style: IosType.footnote.copyWith(color: palette.secondaryText));
    final header = Semantics(
      button: true,
      header: true,
      label: context.l10n.detailsMoreLikeThis,
      value: expanded ? context.l10n.detailsExpanded : context.l10n.detailsCollapsed,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          Haptics.play(HapticEvent.toggle);
          ref.read(boolSettingProvider(moreLikeThisExpandedKey).notifier).set(!expanded);
        },
        child: SizedBox(
          height: 40,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Expanded(child: Text(context.l10n.detailsMoreLikeThis, style: IosType.headline.copyWith(color: palette.onSurface))),
                AnimatedRotation(
                  turns: expanded ? 0.25 : 0,
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeInOut,
                  // `chevron.right` at `.footnote.weight(.semibold)`: the Cupertino glyph is thinner.
                  child: SfSymbol(
                    'chevron.right',
                    size: 13,
                    weight: FontWeight.w600,
                    color: palette.secondaryText,
                    placeholder: Icon(CupertinoIcons.chevron_right, size: 15, color: palette.secondaryText),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final Widget content = switch (phase) {
      RecommendationsLoading() => const Align(
          alignment: Alignment.centerLeft,
          child: Padding(padding: EdgeInsets.symmetric(horizontal: 20), child: CupertinoActivityIndicator(radius: 8)),
        ),
      RecommendationsEmpty() => Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: message(context.l10n.detailsNoRecommendations)),
      RecommendationsFailed() => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(children: [
            Expanded(child: message(context.l10n.detailsRecommendationsFailed)),
            CupertinoButton(
              padding: EdgeInsets.zero,
              minimumSize: const Size(44, 30),
              onPressed: () => ref.invalidate(recommendationsProvider(key)),
              child: Text(context.l10n.commonRetry, style: IosType.footnote.semibold.copyWith(color: palette.primary)),
            ),
          ]),
        ),
      RecommendationsLoaded(:final items) => _Covers(items: items),
    };
    return AnimatedSize(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeInOut,
      alignment: Alignment.topCenter,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          if (expanded)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 34), child: Align(alignment: Alignment.centerLeft, child: content)),
            ),
        ],
      ),
    );
  }
}

class _Covers extends ConsumerWidget {
  const _Covers({required this.items});
  final List<Recommendation> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final english = ref.watch(boolSettingProvider(AppSettingKeys.englishTitles));
    return SizedBox(
      height: 135 + 4 + 32,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, i) {
          final item = items[i];
          final title = english ? item.englishTitle ?? item.title : item.title;
          return Semantics(
            button: true,
            label: title,
            hint: context.l10n.detailsRecommendationHint,
            excludeSemantics: true,
            child: GestureDetector(
              // iOS `navigate(.globalSearch(query:))`: the manga global search, pushed in this tab, never recorded.
              onTap: () => openGlobalSearch(context, title),
              child: SizedBox(
                width: 90,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CoverImage(url: item.cover, radius: 6),
                    const SizedBox(height: 4),
                    SizedBox(
                      height: 32,
                      child: Text(title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: IosType.caption.copyWith(color: palette.onSurface, height: 16 / 12)),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
