/// "Watching from" (port of `MediaSourceSwitcher.swift`): an anime title's source, switchable on its page. Switching
/// re-maps the stored entry to the new source (the strict match over AniList's titles), keeps progress per episode
/// number ([MediaRepository.moveMedia]) and is remembered with the entry itself.
library;

import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/backup/backup_export.dart' show stremioSourceId;
import '../../../data/db/media_records.dart';
import '../../../data/db/providers.dart' show mediaRepositoryProvider;
import '../../../design/theme.dart';
import '../../../design/widgets/glass.dart';
import '../../../design/widgets/ios_type.dart';
import '../../../design/widgets/yorin_menu.dart';
import '../../../domain/media/anime_match.dart' show AnimeMatch;
import '../../../domain/media/title_similarity.dart';
import '../catalog/catalog_models.dart';
import '../catalog/catalog_providers.dart';
import '../catalog/media_store.dart';
import '../media_target.dart';
import '../../../data/settings/settings_providers.dart' show settingsStoreProvider;
import '../../../sources/media/media_models.dart' show MediaDetail, MediaEpisode;
import '../../settings/settings_keys.dart' show AppSettingKeys;
import '../show/episode_extras.dart' show AniZipClient;
import '../show/tmdb_client.dart' show showHttpProvider;
import 'anilist_title.dart';
import 'media_detail_parts.dart' show rankAniListMatches;
import '../../../l10n/l10n.dart';

/// Whether a Stremio add-on is on for anime (iOS `app.media.stremio.animeRefs`); the Stremio feature overrides it.
final animeAddonsOnProvider = FutureProvider<bool>((ref) async => false);

/// Whether the add-ons can find an AniList title: Kitsu's (or ani.zip's) Kitsu id for it, as add-ons take Kitsu ids.
/// Null when the Stremio feature isn't there.
typedef KitsuLookup = Future<bool> Function(int anilist, int? mal);

final kitsuLookupProvider = Provider<KitsuLookup?>((ref) => null);

/// One "Watching from" choice: an installed anime source, or the Stremio add-ons.
class WatchChoice {
  const WatchChoice({required this.key, required this.name});

  static const addons = 'addons';

  final String key;
  final String name;

  static String source(int id) => 'source:$id';

  static int? sourceIdOf(String key) => key.startsWith('source:') ? int.tryParse(key.substring('source:'.length)) : null;

  @override
  bool operator ==(Object other) => other is WatchChoice && other.key == key && other.name == name;

  @override
  int get hashCode => Object.hash(key, name);
}

/// The chosen source doesn't have the title; the entry stays where it was.
class WatchSourceNotFound implements Exception {
  const WatchSourceNotFound({required this.tried, required this.current});
  final String tried;
  final String current;

  @override
  String toString() => currentL10n().mediaWatchSourceNotFound(tried, current);
}

abstract final class MediaSourceSwitcher {
  static String get allSources => currentL10n().mediaAllSources;

  /// Anime from a source or AniList (not a Stremio entry).
  static bool supports({required int sourceId, required MediaKind kind}) =>
      kind == MediaKind.anime && sourceId != stremioSourceId;

  /// The Stremio add-ons (when one is on for anime), then the installed anime sources.
  static List<WatchChoice> choices(WidgetRef ref) => [
        if (ref.watch(animeAddonsOnProvider).value ?? false)
          WatchChoice(key: WatchChoice.addons, name: currentL10n().mediaStremioAddons),
        for (final s in ref.read(animeSourcesProvider)) WatchChoice(key: WatchChoice.source(s.id), name: s.name),
      ];

  /// [choices] read once, outside a build (the player's "Watching from", iOS `playerSourceSwitch`).
  static List<WatchChoice> choicesNow(WidgetRef ref) => [
        if (ref.read(animeAddonsOnProvider).value ?? false)
          WatchChoice(key: WatchChoice.addons, name: currentL10n().mediaStremioAddons),
        for (final s in ref.read(animeSourcesProvider)) WatchChoice(key: WatchChoice.source(s.id), name: s.name),
      ];

  /// The current choice; null for an AniList-backed title that lists every source and add-on ("All sources").
  static String? current(int sourceId, String url, {required bool addonsOnly}) {
    if (AniListTitle.isAniList(sourceId)) return addonsOnly ? WatchChoice.addons : null;
    return WatchChoice.source(sourceId);
  }

  /// [current] with the title's stored "add-ons only" choice.
  static String? currentFor(WidgetRef ref, int sourceId, String url) => current(
        sourceId,
        url,
        addonsOnly: ref.read(settingsStoreProvider).value?.get(AniListTitle.addonsOnlyKey(url)) ?? false,
      );

  static String name(String? key, List<WatchChoice> choices) =>
      choices.where((c) => c.key == key).firstOrNull?.name ?? allSources;

  /// The AniList entry the match goes by: the linked one, else the confident result of a title search.
  static Future<CatalogMedia?> _entry(WidgetRef ref, int? anilistId, String title) async {
    final client = ref.read(aniListClientProvider);
    try {
      if (anilistId != null) return await client.media(anilistId).timeout(const Duration(seconds: 8));
      final text = TitleSimilarity.searchableMainTitle(title);
      if (text.isEmpty) return null;
      final found = await client.search(text).timeout(const Duration(seconds: 8));
      final best = rankAniListMatches(found, [title]).firstOrNull;
      return best != null && best.score >= AnimeMatch.accept ? best.media : null;
    } on Object {
      return null;
    }
  }

  /// Moves [media] to [choice]'s source and returns where it lives now. The Stremio add-ons move it to its AniList
  /// page (`anime/<id>`) with "add-ons only" stored for it, as the add-ons go by its Kitsu id.
  /// Throws [WatchSourceNotFound] when that source doesn't have the title (or the add-ons can't map it).
  static Future<MediaTarget> switchTo(
    WidgetRef ref,
    WatchChoice choice, {
    required MediaRecord media,
    required String currentName,
  }) async {
    final notFound = WatchSourceNotFound(tried: choice.name, current: currentName);
    final mediaId = media.id;
    if (mediaId == null) throw notFound;
    final repo = ref.read(mediaRepositoryProvider);
    final ids = repo.externalIds(mediaId);
    final anilist = int.tryParse(ids[MediaExternalProvider.anilist] ?? '');
    final mal = int.tryParse(ids[MediaExternalProvider.mal] ?? '');
    final int sourceId;
    final String url;
    if (choice.key == WatchChoice.addons) {
      final kitsu = ref.read(kitsuLookupProvider);
      if (anilist == null || kitsu == null || !await kitsu(anilist, mal)) throw notFound;
      sourceId = AniListTitle.sourceId;
      url = AniListTitle.url(anilist);
    } else {
      final target = WatchChoice.sourceIdOf(choice.key);
      if (target == null) throw notFound;
      final catalog = await _entry(ref, anilist, media.title);
      final wanted = catalog ?? CatalogMedia(id: 0, idMal: mal, romaji: media.title);
      final match = await ref.read(catalogMatcherProvider).matchOn(wanted, target);
      if (match == null) throw notFound;
      sourceId = target;
      url = match.url;
    }
    await ref.read(settingsStoreProvider).value?.set(AniListTitle.addonsOnlyKey(url), choice.key == WatchChoice.addons);
    final moved = MediaTarget(sourceId: sourceId, url: url, title: media.title, coverUrl: media.thumbnailUrl);
    if (sourceId == media.sourceId && url == media.url) return moved;
    final (detail, episodes) = await _fetch(ref, sourceId, url);
    if (episodes.isEmpty) throw notFound;
    repo.moveMedia(mediaId, sourceId: sourceId, url: url, incoming: MediaStore.records(episodes, mediaId));
    repo.setExternalIds(mediaId, {
      if (detail?.anilistId != null) MediaExternalProvider.anilist: '${detail!.anilistId}',
      if (detail?.malId != null) MediaExternalProvider.mal: '${detail!.malId}',
    });
    return moved;
  }

  static Future<(MediaDetail?, List<MediaEpisode>)> _fetch(WidgetRef ref, int sourceId, String url) async {
    if (AniListTitle.isAniList(sourceId)) {
      final id = AniListTitle.idOf(url);
      final entry = id == null ? null : await ref.read(aniListClientProvider).media(id);
      if (entry == null) return (null, const <MediaEpisode>[]);
      final extras = await AniZipClient.episodes(ref.read(showHttpProvider), anilistId: entry.id);
      final english = ref.read(settingsStoreProvider).value?.get(AppSettingKeys.englishTitles) ?? false;
      final detail = AniListTitle.detail(entry, extras: extras, english: english);
      return (detail, detail.episodes);
    }
    final source = ref.read(animeSourcesProvider).where((s) => s.id == sourceId).firstOrNull;
    if (source == null) return (null, const <MediaEpisode>[]);
    return MediaStore.fetch(source.host, url);
  }
}

/// "Watching from: TestMedia ⌄" above Play (iOS `WatchingFromMenu`): the sources, the current one checked; a spinner
/// while it switches.
class WatchingFromMenu extends StatelessWidget {
  const WatchingFromMenu({
    super.key,
    required this.choices,
    required this.current,
    required this.switching,
    required this.onPick,
  });

  final List<WatchChoice> choices;
  final String? current;
  final bool switching;
  final ValueChanged<WatchChoice> onPick;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return DecoratedBox(
      decoration: const BoxDecoration(boxShadow: [BoxShadow(color: Color(0x26000000), blurRadius: 8, offset: Offset(0, 4))]),
      child: YorinMenuButton(
        enabled: !switching,
        semanticLabel: context.l10n.mediaWatchingFrom(MediaSourceSwitcher.name(current, choices)),
        entries: () => [
          for (final choice in choices)
            YorinMenuAction(
              label: choice.name,
              selected: choice.key == current,
              onTap: () {
                if (choice.key != current) onPick(choice);
              },
            ),
        ],
        child: LiquidGlass(
          shape: const StadiumBorder(),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Flexible(
                child: Text(
                  context.l10n.mediaWatchingFrom(MediaSourceSwitcher.name(current, choices)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: IosType.subheadline.semibold.copyWith(color: palette.primary),
                ),
              ),
              const SizedBox(width: 6),
              if (switching)
                const CupertinoActivityIndicator(radius: 7)
              else
                Icon(CupertinoIcons.chevron_down, size: 11, weight: 700, color: palette.primary),
            ]),
          ),
        ),
      ),
    );
  }
}
