/// Modern Browse (iOS `ModernMangaBrowse`, `ModernMediaBrowse`, `ModernTVBrowse`): the editorial page of shelves the
/// user chose in Settings > Browse > Customize Browse. It reads [browseLayoutProvider] for the order, visibility,
/// cover size, card style, hero and per-shelf Latest; [browseCatalogProvider] for what exists (a mode's sources and
/// [browseExtraEntriesProvider]'s add-on catalogs); and [browseMediaPinSourcesProvider] for the sources a media mode
/// can pin. Manga builds its shelves here from its sources; the other modes fill their sections through
/// [BrowseModeContent.modernSection].
library;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../data/db/providers.dart';
import '../../design/tokens.dart';
import '../../domain/manga.dart';
import '../../sources/manga_source.dart';
import '../library/anchored_menu.dart';
import '../library/library_modes.dart';
import '../media_library/media_source_screen.dart' show pushMediaSource;
import '../search/global_search_screen.dart' show openGlobalSearch;
import '../search/search_screen.dart' show openSectionSearch;
import '../settings/browse_layout.dart';
import '../settings/customize_browse_screen.dart' show CustomizeBrowseSheet;
import '../sources/source_widgets.dart' show SourceIconData, SourceIconView, sourceIconsProvider;
import 'browse_mode_content.dart';
import 'browse_prefs.dart';
import 'modern_shelves.dart';
import 'source_settings_page.dart' show pushSourceSettings;
import 'source_sections.dart' show languageName, serverGroups, serverSectionTitle, sourceSubtitle;
import '../search/global_search_screen.dart' show nsfwSourceIdsProvider;
import '../sources/sources_settings_screen.dart' show SourcesSettingsScreen, sourcesTabOf;
import '../../sources/runtime/suwayomi/suwayomi_client.dart' show SuwayomiSource;
import '../../data/db/repositories/history_repository.dart' show HistoryEntry;
import '../servers/jellyfin_hub.dart' show jellyfinHubProvider;
import '../servers/jellyfin_screens.dart' show openJellyfinServer;
import '../servers/share_hub.dart' show shareHubProvider;
import '../servers/share_screens.dart' show openShare;
import '../../design/haptics.dart';
import '../recents/recent_row.dart' show openRecentChapter;
import '../search/search_preferences.dart' show searchPreferencesProvider;
import '../../design/widgets/yorin_page_route.dart';
import '../../l10n/l10n.dart';

/// The sections of [mode] Modern shows, top to bottom.
final modernSectionIdsProvider = Provider.family<List<String>, LibraryMode>((ref, mode) {
  final layout = ref.watch(browseLayoutProvider(mode));
  final catalog = ref.watch(browseCatalogProvider(mode));
  return BrowseLayoutLogic.visible(
    layout: layout,
    available: catalog.available,
    defaults: BrowseSection.defaultOrder(mode),
    defaultVisible: catalog.defaultVisible,
  );
});

/// Opens a media source or add-on by its id: the mode's own handler, else (anime) the media source's page.
void openMediaPin(BuildContext context, BrowseModeContent? content, String id) {
  if (content?.openSource != null) return content!.openSource!(context, id);
  final sourceId = int.tryParse(id);
  if (sourceId != null) pushMediaSource(context, sourceId);
}

/// More in the "Your sources" strip (iOS `.pushesSources(route: .extensions(mode))`): Settings › Sources on the
/// mode's tab.
void openBrowseExtensions(BuildContext context, LibraryMode mode) =>
    Navigator.of(context)
        .push(YorinPageRoute<void>(builder: (_) => SourcesSettingsScreen(jump: sourcesTabOf(mode))));

/// The pinned strip of a media mode (iOS `SourceQuickStrip` in `ModernMediaBrowse` / `ModernTVBrowse`): every source,
/// the pinned ones first in pin order, then the others; nothing when there are none or the layout hides the section. Used by Modern Browse and above the Discover | Sources control of a mode without sections.
class ModernPinnedStrip extends ConsumerWidget {
  const ModernPinnedStrip({super.key, required this.mode, required this.content, this.bottomPadding = Spacing.l});
  final LibraryMode mode;
  final BrowseModeContent? content;

  /// The gap under the strip above Discover | Sources; none on the Modern page, which spaces its sections.
  final double bottomPadding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pins = ref.watch(browseMediaPinSourcesProvider(mode));
    final layout = ref.watch(browseLayoutProvider(mode));
    final ids = ref.watch(modernSectionIdsProvider(mode));
    if (pins.isEmpty || !ids.contains(BrowseSection.pinnedSources)) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(bottom: bottomPadding),
      child: SourceQuickStrip(
        // iOS: "Your add-ons" in Movies & TV, "Your sources" elsewhere, pinned or not.
        title: mode == LibraryMode.moviesTV ? context.l10n.browseYourAddOns : context.l10n.browseYourSources,
        sources: modernQuickTiles([for (final s in pins) _pinTile(s, false)], layout.pinned),
        onOpen: (tile) => openMediaPin(context, content, tile.id),
        onManage: () => openBrowseExtensions(context, mode),
        onMenu: (anchor, tile) => _pinMenu(ref, anchor, mode, tile),
      ),
    );
  }
}

SourceTileItem _pinTile(BrowseSourceInfo info, bool pinned) => SourceTileItem(
  id: info.id,
  name: info.name,
  iconUrl: info.iconUrl,
  subtitle: info.subtitle,
  lang: info.lang,
  pinned: pinned,
);

/// iOS `ModernMediaSources.quick`: the pinned tiles first in pin order (marked pinned), then the rest as they are.
List<SourceTileItem> modernQuickTiles(List<SourceTileItem> tiles, List<String> pinned) => [
  for (final id in pinned)
    for (final t in tiles.where((t) => t.id == id).take(1))
      SourceTileItem(
        id: t.id,
        name: t.name,
        iconUrl: t.iconUrl,
        iconData: t.iconData,
        subtitle: t.subtitle,
        lang: t.lang,
        pinned: true,
        badge: t.badge,
        nsfw: t.nsfw,
      ),
  for (final t in tiles)
    if (!pinned.contains(t.id)) t,
];

/// iOS `ModernServerGrids`: the Jellyfin / Emby servers and the shared folders as source grids, each opening its
/// library; nothing when there are none.
class ModernServerGrids extends ConsumerWidget {
  const ModernServerGrids({super.key, required this.spaced});
  final Widget Function(Widget child) spaced;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final servers = ref.watch(jellyfinHubProvider).records;
    final shares = ref.watch(shareHubProvider).records;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (servers.isNotEmpty)
          spaced(
            SourcesGridSection(
              title: context.l10n.browseYourServers,
              sources: [for (final s in servers) SourceTileItem(id: '${s.sourceId}', name: s.name, subtitle: s.subtitle)],
              onOpen: (tile) {
                final id = int.tryParse(tile.id);
                if (id != null) openJellyfinServer(context, id);
              },
            ),
          ),
        if (shares.isNotEmpty)
          spaced(
            SourcesGridSection(
              title: context.l10n.browseSharedFolders,
              sources: [for (final s in shares) SourceTileItem(id: '${s.sourceId}', name: s.name, subtitle: s.subtitle)],
              onOpen: (tile) {
                final id = int.tryParse(tile.id);
                if (id != null) openShare(context, id);
              },
            ),
          ),
      ],
    );
  }
}

void _pinMenu(WidgetRef ref, BuildContext anchor, LibraryMode mode, SourceTileItem tile) {
  final layout = ref.read(browseLayoutProvider(mode));
  final pinned = layout.pinned.contains(tile.id);
  showAnchoredMenu(anchor, [
    MenuAction(
      label: pinned ? anchor.l10n.browseUnpin : anchor.l10n.browsePin,
      icon: pinned ? CupertinoIcons.pin_slash : CupertinoIcons.pin,
      onTap: () => ref
          .read(browseLayoutActionsProvider)
          .update(mode, (l) => l.copyWith(pinned: BrowseLayoutLogic.togglePin(tile.id, l.pinned))),
    ),
  ]);
}

class ModernBrowse extends ConsumerStatefulWidget {
  const ModernBrowse({super.key, required this.mode, this.content});
  final LibraryMode mode;
  final BrowseModeContent? content;

  @override
  ConsumerState<ModernBrowse> createState() => _ModernBrowseState();
}

class _ModernBrowseState extends ConsumerState<ModernBrowse> {
  /// The visible hero card's id, for the backdrop.
  String? _heroCurrent;

  /// How far the page has scrolled, so the backdrop moves with the content behind it.
  final _scrolled = ValueNotifier<double>(0);

  LibraryMode get mode => widget.mode;
  bool get _manga => mode == LibraryMode.manga;

  @override
  void dispose() {
    _scrolled.dispose();
    super.dispose();
  }

  BrowseLayoutActions get _actions => ref.read(browseLayoutActionsProvider);

  /// Installed sources the user hasn't hidden, in a language they read (a server's in every language: iOS
  /// `SourceItem.isVisible`), by name.
  List<MangaSource> _visibleSources() {
    final hidden = ref.watch(hiddenSourcesProvider);
    final languages = ref.watch(enabledLanguagesProvider);
    return [
      // iOS `app.sources`: never the local source (it only leads All sources).
      for (final s in ref.watch(browseSourcesProvider))
        if (!hidden.contains('${s.id}') && (s.kind.isRemoteServer || languages.contains(s.lang))) s,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  /// iOS: the search records the query, then opens global search (Manga) or the section's own search.
  void _search(String text) {
    final query = text.trim();
    if (query.isEmpty) return;
    ref.read(searchPreferencesProvider.notifier).recordSearch(query);
    if (_manga) {
      openGlobalSearch(context, query);
    } else {
      // iOS `ModernMediaSearchPage`: the section's own search, pushed in Browse and locked to its kind.
      openSectionSearch(context, mode, query);
    }
  }

  void _open(ShelfItem item) => context.push(Routes.manga(item.sourceId), extra: item.manga);

  void _customize() => CustomizeBrowseSheet.show(context, mode);

  /// iOS `ModernMangaBrowse.toggleLibrary`: sets the favourite at once with a success haptic (no duplicate check
  /// from Modern's shelves and hero).
  Future<void> _toggleLibrary(ShelfItem item) async {
    final repository = ref.read(mangaRepositoryProvider);
    final record = repository.networkToLocal(item.manga, item.sourceId);
    final id = record.id;
    if (id == null) return;
    repository.setFavorite(id, !item.inLibrary);
    Haptics.play(HapticEvent.success);
  }

  @override
  Widget build(BuildContext context) {
    final wrap = widget.content?.modernWrap;
    if (wrap == null) return _page(context);
    return wrap(Builder(builder: _page));
  }

  Widget _page(BuildContext context) {
    final layout = ref.watch(browseLayoutProvider(mode));
    final ids = ref.watch(modernSectionIdsProvider(mode));
    final catalog = ref.watch(browseCatalogProvider(mode));
    final sources = _manga ? _visibleSources() : const <MangaSource>[];
    final history = _manga
        ? (ref.watch(recentHistoryProvider).value ?? const <HistoryEntry>[])
        : const <HistoryEntry>[];
    final continueEntries = history.take(15).toList();
    final continueItems = [
      for (final h in continueEntries)
        ShelfItem(
          sourceId: h.manga.source,
          manga: SourceManga(
            url: h.manga.url,
            title: h.manga.title,
            thumbnailUrl: h.manga.thumbnailUrl,
            author: h.manga.author,
          ),
          subtitle: h.chapter.name,
          headers: ref.read(sourceByIdProvider(h.manga.source))?.headers ?? const {},
          progress: _progress(h.chapter.lastPageRead, h.chapter.pagesLeft, h.chapter.read),
        ),
    ];
    final inLibrary = _manga
        ? {for (final m in ref.watch(libraryProvider).value ?? const []) '${m.manga.source}:${m.manga.url}'}
        : const <String>{};
    final shelfIds = [
      for (final id in ids)
        if (BrowseSection.sourceId(id) case final sid? when sources.any((s) => s.id == sid)) id,
    ];
    final firstShelf = shelfIds.isEmpty ? null : BrowseSection.sourceId(shelfIds.first);
    final firstLatest = firstShelf != null && layout.latestShelves.contains(BrowseSection.sourceShelf(firstShelf));

    // The hero: Manga's from the first shelf (after "Jump back in"); the other modes' from their feature.
    final ModernHeroFeed feed;
    if (!layout.showsHero) {
      feed = const ModernHeroNone();
    } else if (_manga) {
      final heroShelf = firstShelf == null
          ? null
          : ref.watch(mangaShelfProvider((source: firstShelf, latest: firstLatest)));
      final entries = _heroEntries(
        continueEntries,
        continueItems,
        heroShelf?.value ?? const [],
        firstShelf,
        sources,
        inLibrary,
      );
      feed = entries.isNotEmpty
          ? ModernHeroReady(entries)
          : (heroShelf?.isLoading ?? false)
          ? const ModernHeroLoading()
          : const ModernHeroNone();
    } else {
      feed = widget.content?.modernHero?.call(context, ref) ?? const ModernHeroNone();
    }
    final heroEntries = feed is ModernHeroReady ? feed.entries : const <HeroEntry>[];
    final current = heroEntries.where((e) => e.id == _heroCurrent).firstOrNull ?? heroEntries.firstOrNull;
    final backdrop = current == null ? null : (current.item.art ?? current.item.manga.thumbnailUrl);

    Widget spaced(Widget child) => Padding(
      padding: const EdgeInsets.only(top: ModernMetrics.sectionSpacing),
      child: child,
    );

    final list = CustomScrollView(
      slivers: [
        CupertinoSliverRefreshControl(
          onRefresh: () async {
            if (!_manga) {
              await widget.content?.modernRefresh?.call(ref);
              return;
            }
            // iOS: every shown shelf again, three at a time (the shelf store's limiter).
            final keys = [
              for (final id in shelfIds)
                (source: BrowseSection.sourceId(id)!, latest: layout.latestShelves.contains(id)),
            ];
            for (final key in keys) {
              ref.invalidate(mangaShelfProvider(key));
            }
            await Future.wait([
              for (final key in keys)
                ref.read(mangaShelfProvider(key).future).catchError((Object _) => <SourceManga>[]),
            ]);
          },
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // The search field is always first.
                ModernSearchField(
                  prompt: switch (mode) {
                    LibraryMode.manga => context.l10n.browseSearchAllSources,
                    LibraryMode.anime => context.l10n.browseSearchAnime,
                    LibraryMode.moviesTV => context.l10n.browseSearchMoviesShows,
                    _ => context.l10n.browseSearchMode(mode.title),
                  },
                  history: ref.watch(searchPreferencesProvider.select((p) => p.history)),
                  onSubmit: _search,
                ),
                switch (feed) {
                  ModernHeroLoading() => spaced(const ModernHeroSkeleton()),
                  ModernHeroReady(:final entries) when entries.isNotEmpty => spaced(
                    ModernHero(entries: entries, onCurrent: (e) => setState(() => _heroCurrent = e.id)),
                  ),
                  _ => const SizedBox.shrink(),
                },
              ],
            ),
          ),
        ),
        for (final id in ids)
          SliverToBoxAdapter(child: _section(id, layout, catalog, sources, continueItems, shelfIds, inLibrary, spaced)),
        SliverToBoxAdapter(child: spaced(CustomizeBrowseFooter(onTap: _customize))),
        SliverPadding(padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 32 + 64)),
      ],
    );
    return ClipRect(
      child: Stack(
        children: [
          // iOS `ModernBackdrop`: 640 tall, 220 above the top of the content, scrolling with it.
          if (layout.showsHero && backdrop != null)
            ValueListenableBuilder<double>(
              valueListenable: _scrolled,
              builder: (context, scrolled, child) =>
                  Positioned(left: 0, right: 0, top: -220 - scrolled, height: 640, child: child!),
              child: ModernBackdrop(url: backdrop, headers: current?.item.headers ?? const {}),
            ),
          NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n.depth == 0) _scrolled.value = n.metrics.pixels;
              return false;
            },
            child: list,
          ),
        ],
      ),
    );
  }

  static double? _progress(int read, int left, bool done) {
    final pages = read + left;
    return !done && pages > 0 ? read / pages : null;
  }

  /// "Jump back in" first when there's reading history, then the first shelf's picks.
  List<HeroEntry> _heroEntries(
    List<HistoryEntry> continueEntries,
    List<ShelfItem> continueItems,
    List<SourceManga> shelf,
    int? sourceId,
    List<MangaSource> sources,
    Set<String> inLibrary,
  ) {
    final entries = <HeroEntry>[];
    if (continueItems.isNotEmpty) {
      final last = continueItems.first;
      final entry = continueEntries.first;
      entries.add(
        HeroEntry(
          item: ShelfItem(
            sourceId: last.sourceId,
            manga: last.manga,
            subtitle: last.subtitle,
            headers: last.headers,
            progress: last.progress,
          ),
          eyebrow: context.l10n.browseJumpBackIn,
          primaryLabel: context.l10n.browseContinue,
          primaryIcon: CupertinoIcons.book_fill,
          // iOS: Continue opens the reader at the chapter read last.
          onPrimary: () => openRecentChapter(context, ref, entry.manga, entry.chapter),
          secondaryLabel: context.l10n.browseDetails,
          secondaryIcon: CupertinoIcons.info,
          onSecondary: () => _open(last),
        ),
      );
    }
    if (sourceId != null) {
      final source = sources.where((s) => s.id == sourceId).firstOrNull;
      for (final manga in shelf.where((m) => (m.thumbnailUrl ?? '').isNotEmpty).take(6)) {
        final item = ShelfItem(
          sourceId: sourceId,
          manga: manga,
          subtitle: manga.author,
          headers: source?.headers ?? const {},
          inLibrary: inLibrary.contains('$sourceId:${manga.url}'),
        );
        entries.add(
          HeroEntry(
            item: item,
            eyebrow: source == null ? null : context.l10n.browsePopularOn(source.name),
            primaryLabel: context.l10n.browseRead,
            primaryIcon: CupertinoIcons.book_fill,
            onPrimary: () => _open(item),
            secondaryLabel: item.inLibrary ? context.l10n.browseRemoveFromLibrary : context.l10n.browseAddToLibrary,
            secondaryIcon: item.inLibrary ? CupertinoIcons.checkmark : CupertinoIcons.plus,
            onSecondary: () => _toggleLibrary(item),
          ),
        );
      }
    }
    return entries;
  }

  Widget _section(
    String id,
    BrowseLayout layout,
    BrowseSectionCatalog catalog,
    List<MangaSource> sources,
    List<ShelfItem> continueItems,
    List<String> shelfIds,
    Set<String> inLibrary,
    Widget Function(Widget child) spaced,
  ) {
    if (!_manga) {
      switch (id) {
        case BrowseSection.pinnedSources:
          return spaced(ModernPinnedStrip(mode: mode, content: widget.content, bottomPadding: 0));
        case BrowseSection.allSources:
          final pins = ref.watch(browseMediaPinSourcesProvider(mode));
          // iOS: the servers and shared folders first, then the sources (add-ons) grid.
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ModernServerGrids(spaced: spaced),
              if (pins.isNotEmpty)
                spaced(
                  SourcesGridSection(
                    title: BrowseSection.title(id, mode),
                    sources: [for (final p in pins) _pinTile(p, layout.pinned.contains(p.id))],
                    onOpen: (tile) => openMediaPin(context, widget.content, tile.id),
                    onMenu: (anchor, tile) => _pinMenu(ref, anchor, mode, tile),
                  ),
                ),
            ],
          );
        default:
          // A mode's own sections space themselves, so an empty one leaves no gap (iOS: an empty shelf is left out).
          return widget.content?.modernSection?.call(context, id, catalog.entry(id)) ?? const SizedBox.shrink();
      }
    }
    switch (id) {
      case BrowseSection.continueReading:
        if (continueItems.isEmpty) return const SizedBox.shrink();
        return spaced(
          ModernShelf(
            title: context.l10n.browseContinueReading,
            header: ModernSectionHeader(title: context.l10n.browseContinueReading),
            items: continueItems,
            style: layout.cardStyle == BrowseCardStyle.wide ? BrowseCardStyle.wide : BrowseCardStyle.coverTitle,
            size: layout.coverSize == BrowseCoverSize.large ? BrowseCoverSize.regular : BrowseCoverSize.compact,
            onOpen: _open,
            onLongPress: (anchor, item) => showAnchoredMenu(anchor, [
              MenuAction(label: context.l10n.browseDetails, icon: CupertinoIcons.info_circle, onTap: () => _open(item)),
            ]),
          ),
        );
      case BrowseSection.pinnedSources:
        final tiles = _quickSources(sources);
        if (tiles.isEmpty) return const SizedBox.shrink();
        return spaced(
          SourceQuickStrip(
            title: ref.watch(pinnedSourcesProvider).isEmpty ? context.l10n.browseYourSources : context.l10n.browsePinnedSources,
            sources: tiles,
            onOpen: (tile) => context.push(Routes.source(int.parse(tile.id))),
            onManage: () => openBrowseExtensions(context, mode),
            onMenu: (anchor, tile) => _sourceMenu(anchor, tile, sources, shelfIds),
          ),
        );
      case BrowseSection.allSources:
        final icons = ref.watch(sourceIconsProvider);
        void open(SourceTileItem tile) => context.push(Routes.source(int.parse(tile.id)));
        void menu(BuildContext anchor, SourceTileItem tile) => _sourceMenu(anchor, tile, sources, shelfIds);
        // Each server's sources under the server's name, then the installed ones. iOS: the local source always
        // leads All sources, whatever the language and hidden filters.
        final local = _localSources();
        final rest = [
          for (final s in sources)
            if (!s.kind.isRemoteServer && s.kind != SourceKind.builtIn) s,
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (_, name, list) in serverGroups(sources))
              spaced(
                SourcesGridSection(
                  title: serverSectionTitle(name),
                  sources: [for (final s in list) _tile(s, icons[s.id])],
                  onOpen: open,
                  onMenu: menu,
                ),
              ),
            spaced(
              SourcesGridSection(
                title: context.l10n.browseAllSources,
                sources: [
                  for (final s in [...local, ...rest]) _tile(s, icons[s.id]),
                ],
                onOpen: open,
                onMenu: menu,
              ),
            ),
          ],
        );
      default:
        final sid = BrowseSection.sourceId(id);
        final source = sid == null ? null : sources.where((s) => s.id == sid).firstOrNull;
        if (source == null) return const SizedBox.shrink();
        return spaced(
          _SourceShelf(
            source: source,
            layout: layout,
            inLibrary: inLibrary,
            onOpen: _open,
            onToggleLibrary: _toggleLibrary,
            onHide: () => _actions.update(mode, (l) => l.copyWith(visibility: {...l.visibility, id: false})),
            onToggleLatest: () => _actions.update(mode, (l) {
              final next = {...l.latestShelves};
              next.contains(id) ? next.remove(id) : next.add(id);
              return l.copyWith(latestShelves: next);
            }),
            onCustomize: _customize,
          ),
        );
    }
  }

  /// Last used, then pinned sources; the first few when there are neither.
  List<SourceTileItem> _quickSources(List<MangaSource> sources) {
    final pinned = ref.watch(pinnedSourcesProvider);
    final lastUsed = ref.watch(lastUsedSourceProvider);
    final icons = ref.watch(sourceIconsProvider);
    final list = <MangaSource>[];
    final last = sources.where((s) => s.id == lastUsed).firstOrNull;
    if (last != null && !pinned.contains('${last.id}')) list.add(last);
    list.addAll(sources.where((s) => pinned.contains('${s.id}')));
    if (list.isEmpty) list.addAll(sources.take(6));
    return [for (final s in list) _tile(s, icons[s.id]).withBadge(s.id == lastUsed ? context.l10n.browseLastUsedBadge : null)];
  }

  SourceTileItem _tile(MangaSource source, SourceIconData? icon) => SourceTileItem(
    id: '${source.id}',
    name: source.name,
    iconData: icon,
    lang: source.lang,
    subtitle: sourceSubtitle(source),
    pinned: ref.watch(pinnedSourcesProvider).contains('${source.id}'),
    nsfw: ref.watch(nsfwSourceIdsProvider).contains(source.id) || (source is SuwayomiSource && source.isNsfw),
  );

  /// iOS `app.localSource`: the built-in local source, from every installed source (not only the visible ones).
  List<MangaSource> _localSources({bool watch = true}) => [
    for (final s in watch ? ref.watch(sourcesProvider) : ref.read(sourcesProvider))
      if (s.kind == SourceKind.builtIn) s,
  ];

  void _sourceMenu(BuildContext anchor, SourceTileItem tile, List<MangaSource> sources, List<String> shelfIds) {
    final id = int.parse(tile.id);
    final source =
        sources.where((s) => s.id == id).firstOrNull ?? _localSources(watch: false).where((s) => s.id == id).firstOrNull;
    if (source == null) return;
    final shelf = BrowseSection.sourceShelf(id);
    final shown = shelfIds.contains(shelf);
    showAnchoredMenu(anchor, [
      if (source.supportsLatest)
        MenuAction(
          label: context.l10n.browseLatest,
          icon: CupertinoIcons.clock,
          onTap: () => context.push('${Routes.source(id)}?listing=latest'),
        ),
      // iOS: Pin, Add/Remove shelf and Settings only for sources other than the local one.
      if (source.kind != SourceKind.builtIn) ...[
        MenuAction(
          label: tile.pinned ? context.l10n.browseUnpin : context.l10n.browsePin,
          icon: tile.pinned ? CupertinoIcons.pin_slash : CupertinoIcons.pin,
          onTap: () => ref.read(sourcePrefsProvider).setPinned(id, !tile.pinned),
        ),
        MenuAction(
          label: shown ? context.l10n.browseRemoveShelf : context.l10n.browseAddShelf,
          icon: shown ? CupertinoIcons.minus_rectangle : CupertinoIcons.plus_rectangle,
          onTap: () => _actions.update(mode, (l) => l.copyWith(visibility: {...l.visibility, shelf: !shown})),
        ),
        // iOS `Route.sourceSettings(id)`: always the settings page, "No settings" when it has none.
        MenuAction(label: context.l10n.browseSettings, icon: CupertinoIcons.gear, onTap: () => pushSourceSettings(context, source)),
      ],
    ]);
  }
}

/// One source's shelf: Popular or Latest, its header with See all and the shelf menu.
class _SourceShelf extends ConsumerWidget {
  const _SourceShelf({
    required this.source,
    required this.layout,
    required this.inLibrary,
    required this.onOpen,
    required this.onToggleLibrary,
    required this.onHide,
    required this.onToggleLatest,
    required this.onCustomize,
  });
  final MangaSource source;
  final BrowseLayout layout;
  final Set<String> inLibrary;
  final void Function(ShelfItem item) onOpen;
  final void Function(ShelfItem item) onToggleLibrary;
  final VoidCallback onHide;
  final VoidCallback onToggleLatest;
  final VoidCallback onCustomize;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = BrowseSection.sourceShelf(source.id);
    // iOS: a shelf in latestShelves shows Latest, with no supportsLatest check.
    final latest = layout.latestShelves.contains(id);
    final key = (source: source.id, latest: latest);
    final state = ref.watch(mangaShelfProvider(key));
    final icons = ref.watch(sourceIconsProvider);
    final items = [
      for (final m in state.value ?? const <SourceManga>[])
        ShelfItem(
          sourceId: source.id,
          manga: m,
          subtitle: m.author,
          headers: source.headers,
          inLibrary: inLibrary.contains('${source.id}:${m.url}'),
        ),
    ];
    return ModernShelf(
      title: latest ? context.l10n.browseLatestOn(source.name) : context.l10n.browsePopularOn(source.name),
      header: ModernSectionHeader(
        title: source.name,
        caption: [latest ? context.l10n.browseLatestUpdates : context.l10n.browseListingPopular, languageName(source.lang)].join(' · '),
        icon: SourceIconView(name: source.name, lang: source.lang, size: 30, data: icons[source.id]),
        onSeeAll: () => context.push('${Routes.source(source.id)}${latest ? '?listing=latest' : ''}'),
        onMenu: (anchor) => showAnchoredMenu(anchor, [
          if (source.supportsLatest)
            MenuAction(
              label: latest ? context.l10n.browseShowPopular : context.l10n.browseShowLatest,
              icon: latest ? CupertinoIcons.flame : CupertinoIcons.clock,
              onTap: onToggleLatest,
            ),
          MenuAction(label: context.l10n.browseHideShelf, icon: CupertinoIcons.eye_slash, onTap: onHide),
          MenuAction(label: context.l10n.browseCustomizeBrowse, icon: CupertinoIcons.slider_horizontal_3, onTap: onCustomize),
        ], alignEnd: true),
      ),
      items: items,
      style: layout.cardStyle,
      size: layout.coverSize,
      loading: state.isLoading,
      error: state.error,
      onRetry: () => ref.invalidate(mangaShelfProvider(key)),
      onOpen: onOpen,
      // iOS: Details, then Add to library or Remove from library.
      onLongPress: (anchor, item) => showAnchoredMenu(anchor, [
        MenuAction(label: context.l10n.browseDetails, icon: CupertinoIcons.info_circle, onTap: () => onOpen(item)),
        MenuAction(
          label: item.inLibrary ? context.l10n.browseRemoveFromLibrary : context.l10n.browseAddToLibrary,
          icon: item.inLibrary ? CupertinoIcons.heart_slash : CupertinoIcons.heart,
          onTap: () => onToggleLibrary(item),
        ),
      ]),
    );
  }
}
