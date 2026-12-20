/// A title's page: hero, header, Play, tabs (port of `MediaDetailView`).
library;

import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../design/haptics.dart';

import '../../../data/db/media_records.dart';
import '../../../sources/media/media_errors.dart' show ChallengeRequired;
import '../../../data/account/account_models.dart' show SharedTitle;
import '../../../data/account/cloud_row.dart' show CloudKeys;
import '../../../data/db/providers.dart' show mediaRepositoryProvider;
import '../../../data/downloads/download_providers.dart' show mediaDownloadCenterProvider;
import '../../../data/downloads/download_settings.dart' show DownloadKeys;
import '../../../data/downloads/media_download_models.dart' show MediaDownloadPhase;
import '../../../data/settings/settings_providers.dart' show boolSettingProvider;
import '../../../design/widgets/states.dart';
import '../../../design/theme.dart';
import '../../../design/tokens.dart';
import '../../../design/widgets/glass.dart';
import '../../../design/widgets/palette_extras.dart';
import '../../../design/widgets/yorin_menu.dart';
import '../../../design/widgets/yorin_nav_bar.dart';
import '../../account/account_controller.dart';
import '../../account/friends/recommend_sheet.dart' show showRecommendSheet;
import '../../details/details_hooks.dart' show detailsPlatformProvider;
import '../../details/download_source_memory.dart';
import '../../media_tracking/media_tracking_manager.dart' show MediaTrackingManager;
import '../../media_tracking/media_tracking_providers.dart' show mediaTrackingManagerProvider;
import '../../details/title_action_bar.dart';
import '../../../domain/media/media.dart';
import '../../../design/widgets/ios_type.dart';
import '../../../data/backup/backup_export.dart' show stremioSourceId;
import '../../media_library/media_library_logic.dart' show MediaLibraryItem;
import '../../media_library/media_library_sheets.dart' show showMediaCategoriesSheet;
import '../../media_tracking/media_tracking_sheet.dart';
import '../../settings/title_page_layout.dart';
import '../../library/title_aliases.dart' show TitleAliases, TitleKind, titleAliasesProvider;
import '../../settings/title_pages_screen.dart' show TitlePageEditorSheet, TitlePreviewContent;
import '../media_widgets.dart' show MediaPoster;
import '../catalog/catalog_providers.dart';
import '../catalog/catalog_models.dart' show CatalogMedia;
import '../catalog/media_store.dart' show MediaExternalProvider;
import '../media_show_paths.dart';
import '../media_target.dart';
import '../show/anilist_show.dart';
import '../show/show_info.dart';
import '../show/show_parts.dart';
import '../show/show_scaffold.dart';
import '../show/show_tabs.dart';
import '../show/tmdb_client.dart';
import 'episodes_tab.dart';
import 'media_detail_model.dart';
import 'media_detail_parts.dart';
import 'media_playback.dart';
import 'anilist_info_screen.dart';
import 'anilist_title.dart';
import '../discover/catalog_info_screen.dart' show CatalogInfoScreen;
import '../discover/discover_grid_screen.dart' show DiscoverGridArgs, DiscoverGridScreen;
import '../discover/schedule_screen.dart' show ScheduleScreen;
import '../../../app/shell_navigation.dart' show ShellNavigation;
import 'anime_season_row.dart';
import 'media_continue_hint.dart';
import 'media_source_switcher.dart';
import '../../account/continue_on/continue_on_center.dart' show continueOnCenterProvider;
import '../../stremio/data/anime_detect_store.dart' show animeDetectStoreProvider;
import '../../stremio/data/stremio_entry_store.dart' show StremioAnimeLibrary;
import '../../stremio/core/stremio_library.dart' show StremioLibrary;
import '../../../data/db/repositories/media_repository.dart' show MediaProgress;
import '../../../design/widgets/yorin_alert.dart';
import '../../../design/widgets/yorin_page_route.dart';
import '../../../l10n/l10n.dart';

class MediaDetailScreen extends ConsumerStatefulWidget {
  const MediaDetailScreen({super.key, required this.target});
  final MediaTarget target;

  @override
  ConsumerState<MediaDetailScreen> createState() => _MediaDetailScreenState();
}

class _MediaDetailScreenState extends ConsumerState<MediaDetailScreen> {
  String? _tab;
  int? _resolvingRelation;

  /// The Share and More glass group in the bar; its menus open from the whole group.
  final _barGroup = GlobalKey();
  String? _resolvingSimilar;

  /// A short notice above Play (iOS `notice`): "Downloading 3 episodes", "Couldn't find this title".
  String? _notice;
  Timer? _noticeTimer;

  /// Episodes still to queue after the first one's "Download from…".
  MediaDetailModel get _model => ref.read(mediaDetailProvider(widget.target).notifier);

  @override
  void dispose() {
    _noticeTimer?.cancel();
    _trackingListened?.sheetRequest.removeListener(_onSheetRequest);
    super.dispose();
  }

  /// The tracking manager whose `sheetRequest` the page follows.
  MediaTrackingManager? _trackingListened;

  void _followSheetRequest(MediaTrackingManager? manager) {
    if (identical(manager, _trackingListened)) return;
    _trackingListened?.sheetRequest.removeListener(_onSheetRequest);
    _trackingListened = manager;
    manager?.sheetRequest.addListener(_onSheetRequest);
    if (manager != null) WidgetsBinding.instance.addPostFrameCallback((_) => _onSheetRequest());
  }

  /// iOS `.onChange(of: app.mediaTracking.sheetRequest)`: the "Track on X?" toast found nothing to bind and asked
  /// this title's page to open the tracking sheet so the user picks the entry.
  void _onSheetRequest() {
    final manager = _trackingListened;
    if (manager == null || !mounted) return;
    final id = ref.read(mediaDetailProvider(widget.target)).media?.id;
    if (id == null || manager.sheetRequest.value != id) return;
    manager.sheetRequest.value = null;
    _openTracking(context);
  }

  /// iOS `.webViewSheet(page: $model.challenge) { await model.load(app:) }`: a Cloudflare check opens in the web
  /// view, and the page loads again once it closes.
  Future<void> _openChallenge(ChallengeRequired challenge) async {
    final model = _model;
    model.clearChallenge();
    final platform = ref.read(detailsPlatformProvider);
    if (!platform.canOpenWebView) {
      _show(challenge.toString(), seconds: 4);
      return;
    }
    await platform.openWebView(context, challenge.url, title: challenge.host);
    if (mounted) await model.load();
  }

  /// iOS `show(_:)`: a selection haptic and the notice for two seconds.
  void _show(String text, {int seconds = 2}) {
    HapticFeedback.selectionClick();
    _noticeTimer?.cancel();
    setState(() => _notice = text);
    _noticeTimer = Timer(Duration(seconds: seconds), () {
      if (mounted && _notice == text) setState(() => _notice = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(mediaDetailProvider(widget.target));
    final model = _model;
    final palette = context.palette;
    final kind = model.showKind;
    final tabs = model.tabs;
    final tab = tabs.contains(_tab) ? _tab! : tabs.first;
    final info = state.info;
    final record = state.media;

    // iOS `hero`: blurred for every kind, the wide art when there is one, else the poster.
    final hero = ShowHero(ShowHeroStyle.blurred, model.heroUrl, seed: model.title);

    ref.listen(mediaDetailProvider(widget.target).select((s) => s.challenge), (_, challenge) {
      if (challenge != null) unawaited(_openChallenge(challenge));
    });
    _followSheetRequest(ref.watch(mediaTrackingManagerProvider));

    // iOS: nothing loaded shows "Couldn't load" over the page (pull to refresh tries again).
    if (state.error != null && record == null) {
      return CupertinoPageScaffold(
        backgroundColor: palette.background,
        navigationBar: YorinNavigationBar(middle: Text(model.title)),
        child: CustomScrollView(slivers: [
          CupertinoSliverRefreshControl(onRefresh: model.refresh),
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: EmptyStateView(icon: CupertinoIcons.wifi_exclamationmark, title: context.l10n.mediaCouldNotLoad, message: state.error),
            ),
          ),
        ]),
      );
    }
    // iOS: an error once something loaded is an alert ("Something went wrong").
    ref.listen(mediaDetailProvider(widget.target).select((s) => (s.error, s.loading, s.media != null)), (previous, next) {
      final (error, loading, hasMedia) = next;
      if (error != null && !loading && hasMedia && error != previous?.$1) {
        unawaited(showCupertinoDialog<void>(
          context: context,
          builder: (c) => YorinAlertDialog(
            title: Text(context.l10n.mediaSomethingWentWrongTitle),
            content: Text(error),
            actions: [CupertinoDialogAction(onPressed: () => Navigator.pop(c), child: Text(context.l10n.commonOk))],
          ),
        ));
      }
    });

    // Once per loaded entry: Continue on's hint, and the anime check of a Stremio title.
    final loadedId = record?.id;
    if (loadedId != null && _hintFor != loadedId) {
      _hintFor = loadedId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_refreshContinueHint());
        // A tracking request made before the entry had its id.
        _onSheetRequest();
      });
    }
    if (loadedId != null && _detectedFor != loadedId && model.isStremio && info?.cinemeta != null) {
      _detectedFor = loadedId;
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_detectAnime()));
    }
    ref.listen(continueOnCenterProvider, (_, _) => unawaited(_refreshContinueHint()));
    // A Continue watching card asked (iOS `PendingPlayAsk`): Where to watch for its episode, once the page loaded.
    if (!_pendingAskChecked && !state.loading && record != null) {
      _pendingAskChecked = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_takePendingAsk()));
    }
    _loadSeasons(state, model);

    final movie = kind.usesMovieLayout;
    final playTitle = movie ? model.moviePlayTitle(context.l10n) : model.playLabel(context.l10n);
    final playable = state.episodes.isNotEmpty;

    final pageLayout = ref.watch(titleLayoutProvider(_pageKind(kind)));
    ref.watch(animeSourcesProvider);
    final watchChoices = MediaSourceSwitcher.supports(sourceId: widget.target.sourceId, kind: model.mediaKind)
        ? MediaSourceSwitcher.choices(ref)
        : const <WatchChoice>[];
    final Widget more = _BarIcon(icon: CupertinoIcons.ellipsis_circle, label: context.l10n.mediaMore, menu: () => _moreMenu(state, pageLayout), group: pageLayout.topShare ? _barGroup : null);
    final Widget trailing = pageLayout.topShare
        ? GlassToolbarGroup(key: _barGroup, children: [
            // iOS `ShareLink`: the share sheet at once.
            _ShareIcon(onTap: () => _share(state)),
            more,
          ])
        : SizedBox.square(
            dimension: NavBarMetrics.button,
            child: LiquidGlass(shape: const CircleBorder(), child: more),
          );

    // The kind's accent for the page and what it opens (`.showKind(kind, base:)`): anime pink, TV purple, movie gold.
    final themed = Palette(
      primary: kind.accent,
      secondary: kind.accent,
      onPrimary: kind.onAccent,
      background: palette.background,
      onSurface: palette.onSurface,
    );
    return YorinTheme(
      palette: themed,
      dark: context.isDark,
      child: CupertinoTheme(
        data: CupertinoTheme.of(context).copyWith(primaryColor: kind.accent, primaryContrastingColor: kind.onAccent),
        child: ShowScaffold(
        title: _displayTitle(state),
        hero: hero,
        tabs: tabs,
        selected: tab,
        onSelect: (t) => setState(() => _tab = t),
        trailing: trailing,
        header: (layout) => _header(context, state, model, movie ? layout : null, pageLayout),
        content: (t) => _content(t, state, model),
        onRefresh: model.refresh,
        // iOS: the notice, then on Episodes the selection capsule or Sub / Dub and Play, 10 points apart; a movie's
        // Play sits in its header.
        overlay: Column(mainAxisSize: MainAxisSize.min, children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: _notice == null
                ? const SizedBox.shrink()
                : Padding(padding: const EdgeInsets.only(bottom: 10), child: MediaNoticeToast(key: ValueKey(_notice), text: _notice!)),
          ),
          if (tab == 'Episodes' && !movie)
            if (state.selecting)
              Padding(padding: const EdgeInsets.only(bottom: 16), child: _selectionBar(context, state, model))
            else ...[
              // "Watching from: <source> ⌄" above Play: moves the title to another source, keeping its progress.
              if (state.media != null && watchChoices.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: WatchingFromMenu(
                    choices: watchChoices,
                    current: MediaSourceSwitcher.currentFor(ref, widget.target.sourceId, widget.target.url),
                    switching: _switchingSource,
                    onPick: (choice) => _watchFrom(choice, watchChoices),
                  ),
                ),
              if (playable && state.media != null)
              // Sub / Dub and the Play capsule, centred above the tab bar (`MediaDetailPage` overlay).
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  if (model.showsSubDub) ...[
                    ShowSubDubToggle(
                      dub: state.kind == StreamKind.dub,
                      accent: kind.accent,
                      onAccent: kind.onAccent,
                      onChoose: (dub) => model.chooseKind(dub ? StreamKind.dub : StreamKind.sub),
                    ),
                    const SizedBox(width: 10),
                  ],
                  _PlayCapsule(
                    label: playTitle,
                    accent: kind.accent,
                    onAccent: kind.onAccent,
                    onPlay: () => _playResume(),
                    onChoose: () => _playResume(forcePick: true),
                  ),
                ]),
              ),
            ],
        ]),
      ),
      ),
    );
  }

  Widget _header(BuildContext context, MediaDetailState state, MediaDetailModel model, ShowLayout? movieLayout,
      TitlePageLayout pageLayout) {
    final info = state.info;
    final kind = model.showKind;
    final show = info?.anilist;
    final tmdb = info?.tmdb;
    final meta = info?.cinemeta;
    final facts = switch (kind) {
      ShowKind.anime => model.animeFacts(seasonHeader: _seasonHeader(state, model)),
      ShowKind.tv => model.tvFacts,
      ShowKind.movie || ShowKind.animeFilm => model.movieFacts,
    };
    // iOS: the movie layout shows the raw title alone; otherwise the title "English titles" picks (from the
    // `title_alias` cache) with the other name under it while the page layout's "other title" is on and it differs.
    final shown = kind.usesMovieLayout ? model.title : _displayTitle(state);
    final subtitle = kind.usesMovieLayout
        ? null
        : TitlePageLayout.otherTitle(
            shown: shown,
            other: _aliases.otherName(model.title, kind: _titleKind),
            enabled: pageLayout.showOtherTitle,
          );
    final desc = model.description ?? show?.description ?? meta?.description;
    final palette = context.palette;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ShowHeader(
        title: shown,
        cover: model.posterUrl,
        kindLabel: kind.labelIn(context.l10n),
        facts: facts,
        // A movie's ratings are the pills under its header.
        rating: kind.usesMovieLayout ? null : info?.rating,
        subtitle: subtitle,
      ),
      if (kind.usesMovieLayout) ShowMovieExtras(tagline: tmdb?.tagline, ratings: info?.ratings ?? const []),
      // iOS: a movie's Sub / Dub, Play and download sit in its header.
      if (kind.usesMovieLayout && state.media != null && state.episodes.isNotEmpty) ...[
        if (model.showsSubDub)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Center(
              child: ShowSubDubToggle(
                dub: state.kind == StreamKind.dub,
                accent: kind.accent,
                onAccent: kind.onAccent,
                onChoose: (dub) => model.chooseKind(dub ? StreamKind.dub : StreamKind.sub),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: ShowPlayButton(
            title: model.moviePlayTitle(context.l10n),
            progress: model.movieProgress,
            onPlay: () => _playResume(),
            onChoose: () => _playResume(forcePick: true),
          ),
        ),
        if (model.movieEpisode case final movie? when movie.id != null && ref.watch(episodeDownloaderProvider) != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: MediaMovieDownloadButton(
              episodeId: movie.id!,
              source: model.isStremio && state.media?.id != null ? ref.read(downloadSourceMemoryProvider).label(state.media!.id!) : null,
              start: () => _startDownload(movie),
              chooseSource: model.isStremio ? () => _chooseDownloadSource(movie) : null,
            ),
          ),
      ],
      if (movieLayout != null) ?_seasonSection(state, model),
      const SizedBox(height: 16),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: TitleActionBar(
          layout: pageLayout,
          items: _barItems(state),
          card: palette.card(dark: context.isDark),
        ),
      ),
      // "Continue at 12:31 · iPad": another device's position, which Resume continues from.
      if (_continueHint case final hint?)
        if (state.episodes.where((e) => e.id == hint.episodeId).firstOrNull case final episode?)
          MediaHeaderCapsule(
            tint: kind.accent,
            onTap: () => _continueFromHint(hint, episode),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(CupertinoIcons.device_phone_portrait, size: 13, color: kind.accent),
              const SizedBox(width: 6),
              Text(hint.textIn(context.l10n), style: TextStyle(color: kind.accent)),
            ]),
          ),
      // "This is an anime · Move to Anime": a Stremio title the library keeps as TV or a movie that AniList knows.
      if (_animeSuggestion != null && state.media?.kind != MediaKind.anime)
        Semantics(
          button: true,
          child: MediaHeaderCapsule(
            tint: ShowKind.anime.accent,
            onTap: _moveToAnime,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(context.l10n.mediaThisIsAnime, style: TextStyle(color: palette.secondaryText)),
              const SizedBox(width: 6),
              Text(context.l10n.mediaMoveToAnime, style: TextStyle(color: ShowKind.anime.accent)),
            ]),
          ),
        ),
      if (desc != null && desc.trim().isNotEmpty) ShowDescription(text: AniListShowClient.stripHtml(desc)),
      const SizedBox(height: 14),
      ShowGenreChips(genres: model.genres),
    ]);
  }

  /// The page's title as the English titles switch shows it (iOS `displayTitle`: `TitleAliases.shared.display`).
  String _displayTitle(MediaDetailState state) => _aliases.display(_model.title, kind: _titleKind);

  TitleAliases get _aliases => ref.watch(titleAliasesProvider);

  /// Anime have English aliases; movies and TV show their title as it is (iOS `TitleAliases.kind`).
  TitleKind? get _titleKind => _model.isAnime ? TitleKind.anime : null;

  /// "Season 2 of 3" when the franchise row shows (iOS `seasonHeader`).
  String? _seasonHeader(MediaDetailState state, MediaDetailModel model) {
    final franchise = _franchise;
    final id = _currentAniListId(state);
    if (!model.isAnime || model.isStremio || franchise == null || id == null || !franchise.isShown(id)) return null;
    return franchise.headerText(id);
  }

  String? _webUrl(MediaDetailState state) => _model.webUrl((url) => StremioLibrary.webUrl(url));

  Widget _content(String tab, MediaDetailState state, MediaDetailModel model) {
    Widget box(Widget child) => SliverToBoxAdapter(child: child);
    switch (tab) {
      case 'Episodes':
        final seasons = model.showKind.usesMovieLayout ? null : _seasonSection(state, model);
        final episodesTab = MediaEpisodesTab(
          target: widget.target,
          callbacks: EpisodeCallbacks(
            play: (e) => _play(e),
            playFromStart: (e) => _play(e, startOver: true),
            chooseSource: (e) => _play(e, forcePick: true),
            download: _startDownload,
            chooseDownloadSource: model.isStremio ? _chooseDownloadSource : null,
            bulkDownload: (choice) => _bulkDownload(_bulkEpisodes(choice)),
          ),
        );
        return seasons == null ? episodesTab : SliverMainAxisGroup(slivers: [SliverToBoxAdapter(child: seasons), episodesTab]);
      case 'More like this':
        return box(ShowMoreLikeThisTab(
          titles: state.similar,
          loading: state.similarLoading || state.loading,
          resolving: _resolvingSimilar,
          onOpen: _openSimilar,
        ));
      case 'Cast':
        return box(ShowCastTab(
          characters: model.isAnime ? model.anilist?.characters ?? const [] : const [],
          people: model.tmdb?.cast ?? const [],
          names: model.cinemeta?.cast ?? const [],
        ));
      case 'Relations':
        return box(ShowRelationsTab(
          relations: state.info?.relations ?? const [],
          resolving: _resolvingRelation,
          onOpen: _openRelation,
        ));
      default:
        return box(ShowDetailsTab(
          details: ShowDetails(
            l10n: context.l10n,
            info: state.info,
            sourceName: model.isStremio ? null : state.sourceName,
            sourceStatus: state.detail?.status,
            sourceStudios: state.detail?.studios ?? const [],
            sourceType: state.detail?.item.type,
            sourceGenres: model.genres,
          ),
        ));
    }
  }

  /// Selecting episodes: Done, the count, All and Download selected, where Play sits otherwise.
  Widget _selectionBar(BuildContext context, MediaDetailState state, MediaDetailModel model) {
    final kind = model.showKind;
    return MediaSelectionBar(
      count: state.selected.length,
      accent: kind.accent,
      onAccent: kind.onAccent,
      onDone: model.stopSelecting,
      onSelectAll: () {
        final all = {for (final row in model.decoratedEpisodes) row.id};
        model.selectAll(state.selected.containsAll(all) ? const <int>[] : all);
      },
      onDownload: () {
        final chosen = _episodesById(EpisodeBulkDownload.selected(state.selected, _bulkEntries()));
        model.stopSelecting();
        _bulkDownload(chosen);
      },
    );
  }

  // MARK: Downloads

  /// The title's episodes in watching order as "Download…" sees them; queued and downloaded ones aren't queued again
  /// (a failed one is).
  List<BulkEntry> _bulkEntries() {
    final center = ref.read(mediaDownloadCenterProvider).value;
    final phases = <int, MediaDownloadPhase>{for (final item in center?.items ?? const []) item.episodeId: item.phase};
    return [
      for (final e in watchingOrder(ref.read(mediaDetailProvider(widget.target)).episodes))
        if (e.id != null)
          BulkEntry(id: e.id!, seen: e.seen, downloaded: phases[e.id] != null && phases[e.id] != MediaDownloadPhase.failed),
    ];
  }

  List<MediaEpisodeRecord> _episodesById(List<int> ids) {
    final byId = {for (final e in ref.read(mediaDetailProvider(widget.target)).episodes) e.id: e};
    return [for (final id in ids) ?byId[id]];
  }

  List<MediaEpisodeRecord> _bulkEpisodes(EpisodeBulkDownload choice) => _episodesById(choice.episodes(_bulkEntries()));

  /// A Stremio title asks "Download from…" the first time; later episodes use the remembered source.
  bool get _needsDownloadSourceChoice {
    final id = _model.media?.id;
    return _model.isStremio && (id == null || ref.read(downloadSourceMemoryProvider).label(id) == null);
  }

  /// Download: a Stremio title asks "Download from…" the first time (playing never starts from here).
  void _startDownload(MediaEpisodeRecord episode) {
    if (_needsDownloadSourceChoice) {
      unawaited(_chooseDownloadSource(episode));
      return;
    }
    _enqueueDownload(episode, null);
  }

  /// "Download…" and "Download selected": queued in watching order. A title without a remembered source asks once,
  /// for the first.
  void _bulkDownload(List<MediaEpisodeRecord> episodes) {
    if (episodes.isEmpty) {
      _show(context.l10n.mediaNothingNewToDownload);
      return;
    }
    if (_needsDownloadSourceChoice) {
      unawaited(_chooseDownloadSource(episodes.first, rest: episodes.skip(1).toList()));
      return;
    }
    for (final e in episodes) {
      _enqueueDownload(e, null, quiet: true);
    }
    if (!_waitsForWifi) _show(context.l10n.mediaDownloadingEpisodes(episodes.length));
  }

  /// "Download from…" (and "Change download source…"): the chooser; the pick becomes the title's source and the rest
  /// of a bulk download follows it.
  Future<void> _chooseDownloadSource(MediaEpisodeRecord episode, {List<MediaEpisodeRecord> rest = const []}) async {
    final media = _model.media;
    final picker = ref.read(playStreamPickerProvider);
    if (media == null || picker == null) return;
    final center = ref.read(mediaDownloadCenterProvider).value;
    for (final item in center?.items.toList() ?? const []) {
      if (item.episodeId == episode.id && item.phase == MediaDownloadPhase.failed) unawaited(center!.delete(item.id));
    }
    List<RankedStream> ranked;
    try {
      ranked = await MediaPlayback.streams(ref, sourceId: media.sourceId, episodeUrl: episode.url);
    } on Object {
      // The title's own source has nothing; add-ons and plugins may still.
      ranked = const [];
    }
    if (!mounted) return;
    final picked = await picker(
      context,
      ref,
      media: media,
      episode: episode,
      ranked: ranked,
      download: true,
      extras: _playExtras(),
    );
    if (picked == null || picked.isEmpty || !mounted) return;
    _enqueueDownload(episode, picked.first);
    for (final next in rest) {
      _enqueueDownload(next, null, quiet: true);
    }
  }

  bool get _waitsForWifi =>
      ref.read(boolSettingProvider(DownloadKeys.mediaWifiOnly)) &&
      (ref.read(mediaDownloadCenterProvider).value?.network.expensive ?? false);

  void _enqueueDownload(MediaEpisodeRecord episode, MediaStream? from, {bool quiet = false}) {
    final media = _model.media;
    final downloader = ref.read(episodeDownloaderProvider);
    if (media == null || downloader == null) return;
    downloader(media, episode, from: from);
    if (_waitsForWifi) _show("Downloads when you're on Wi-Fi");
  }

  // MARK: Actions

  bool _switchingSource = false;

  // MARK: Anime seasons

  AnimeSeasonList? _franchise;
  int? _franchiseFor;
  int? _seasonSearching;
  AnimeSeason? _seasonMissing;
  bool _searchingOthers = false;

  /// The source's AniList id, the one the season row opened the page for, else what the info lookup found, else a
  /// Stremio anime's linked id (iOS `currentAniListID`, `linkedAniListID`).
  int? _currentAniListId(MediaDetailState state) =>
      state.detail?.anilistId ?? widget.target.anilistId ?? state.info?.anilist?.id ?? _linkedAniListId(state);

  /// A Stremio title kept as anime: the AniList id stored with it (iOS `detectAnime`).
  int? _linkedAniListId(MediaDetailState state) {
    final media = state.media;
    final id = media?.id;
    if (!_model.isStremio || media?.kind != MediaKind.anime || id == null) return null;
    return int.tryParse(ref.read(mediaRepositoryProvider).externalIds(id)[MediaExternalProvider.anilist] ?? '');
  }

  /// What the page subtracts from the source's numbers when it counts on from the previous season (iOS
  /// `MediaDetailModel.episodeOffset`): only with the season row shown and a main season open.
  double _episodeOffset(MediaDetailState state) {
    final list = _franchise;
    final id = _currentAniListId(state);
    if (!_model.isAnime || _model.isStremio || list == null || id == null || !list.isShown(id)) return 0;
    final season = list.season(id);
    if (season == null || !season.isMain) return 0;
    return AnimeSeasons.episodeOffset(
      numbers: [for (final e in state.episodes) e.episodeNumber],
      count: season.episodes,
      prior: list.priorEpisodes(id),
    ).toDouble();
  }

  /// What Play and Where to watch know from this page (iOS `MediaDetailModel`): the film kind, the Sub/Dub choice,
  /// the AniList entry and the season's renumbering.
  PlayExtras _playExtras() {
    final state = ref.read(mediaDetailProvider(widget.target));
    return PlayExtras(
      animeFilm: _model.showKind == ShowKind.animeFilm,
      showsSubDub: _model.showsSubDub,
      aniListId: _currentAniListId(state),
      episodeOffset: _episodeOffset(state),
      onKindPicked: (kind) {
        if (mounted) _model.chooseKind(kind);
      },
      onClose: () {
        if (mounted) _model.reloadEpisodes();
      },
    );
  }

  /// The row from the cache straight away, then fresh from AniList (iOS `loadSeasons`). The trusted id (the
  /// source's, the season row's or the stored one, never a title lookup) is remembered as this page's entry on its
  /// source and, opened from the season row, written back as the entry's external ids when it has none. A fetch that
  /// found nothing (AniList unreachable or rate limited, nothing cached) is tried again on a later build.
  void _loadSeasons(MediaDetailState state, MediaDetailModel model) {
    if (!model.isAnime || model.isStremio) return;
    final id = _currentAniListId(state);
    if (id == null || _franchiseFor == id) return;
    _franchiseFor = id;
    final store = ref.read(animeSeasonsStoreProvider);
    if (_franchise?.season(id) == null) _franchise = store.cached(id);
    final mediaId = state.media?.id;
    final stored = mediaId == null ? null : ref.read(mediaRepositoryProvider).externalIds(mediaId);
    final trusted =
        state.detail?.anilistId ?? widget.target.anilistId ?? int.tryParse(stored?[MediaExternalProvider.anilist] ?? '');
    if (trusted == id) {
      ref.read(animeSeasonSourceMapProvider).remember(
            widget.target.sourceId,
            id,
            AnimeSeasonHit(url: widget.target.url, title: model.title, cover: model.coverUrl),
          );
      if (mediaId != null && widget.target.anilistId == id && stored?[MediaExternalProvider.anilist] == null) {
        final mal = _franchise?.season(id)?.malId ?? state.info?.anilist?.malId;
        ref.read(mediaRepositoryProvider).setExternalIds(mediaId, {
          MediaExternalProvider.anilist: '$id',
          if (mal != null) MediaExternalProvider.mal: '$mal',
        });
      }
    }
    unawaited(() async {
      await store.ready();
      if (!mounted || _franchiseFor != id) return;
      final cached = store.cached(id);
      if (_franchise?.season(id) == null && cached != null) setState(() => _franchise = cached);
      final list = await store.seasons(id);
      if (!mounted || _franchiseFor != id) return;
      if (list == null || list.season(id) == null) {
        if (_franchise?.season(id) == null) _franchiseFor = null;
        return;
      }
      setState(() => _franchise = list);
    }());
  }

  /// The row and its "Not on <source>" card, for anime from a source whose franchise has two seasons or more.
  Widget? _seasonSection(MediaDetailState state, MediaDetailModel model) {
    final list = _franchise;
    final id = _currentAniListId(state);
    if (!model.isAnime || model.isStremio || list == null || id == null || !list.isShown(id)) return null;
    final missing = _seasonMissing;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      AnimeSeasonRow(
        list: list,
        current: id,
        searching: _seasonSearching,
        onSelect: (season) => _selectSeason(season, list, current: id),
      ),
      AnimatedSize(
        duration: const Duration(milliseconds: 220),
        alignment: Alignment.topCenter,
        child: missing == null
            ? const SizedBox(width: double.infinity)
            : AnimeSeasonMissingCard(
                season: missing,
                sourceName: ref.read(installedSourceNameProvider(widget.target.sourceId)) ?? context.l10n.mediaThisSource,
                searching: _searchingOthers,
                onSearchOthers: () => _searchOtherSources(missing),
              ),
      ),
    ]);
  }

  /// Finds the season's entry on this page's source and opens it in place; a miss shows the card.
  Future<void> _selectSeason(AnimeSeason season, AnimeSeasonList list, {required int current}) async {
    if (season.id == current || _seasonSearching != null) return;
    HapticFeedback.selectionClick();
    final source = ref.read(animeSourcesProvider).where((s) => s.id == widget.target.sourceId).firstOrNull;
    setState(() {
      _seasonMissing = null;
      _seasonSearching = season.id;
    });
    // An AniList-backed page has every season: its own AniList page (iOS `AnimeSeasonFinder.find`).
    final hit = _model.isAniList
        ? AnimeSeasonHit(url: AniListTitle.url(season.id), title: season.title, cover: season.cover)
        : source == null
            ? null
            : await AnimeSeasonFinder.find(season, list, source: source, map: ref.read(animeSeasonSourceMapProvider));
    if (!mounted) return;
    setState(() {
      _seasonSearching = null;
      if (hit == null) _seasonMissing = season;
    });
    if (hit == null) {
      Haptics.play(HapticEvent.failure);
      return;
    }
    if (hit.url == widget.target.url) return;
    unawaited(Navigator.of(context).pushReplacement(YorinPageRoute<void>(
      builder: (_) => MediaDetailScreen(
        target: MediaTarget(
          sourceId: widget.target.sourceId,
          url: hit.url,
          title: hit.title,
          coverUrl: hit.cover,
          anilistId: season.id,
        ),
      ),
    )));
  }

  /// "Search other sources": every installed anime source like the Relations tab, then AniList's page.
  Future<void> _searchOtherSources(AnimeSeason season) async {
    if (_searchingOthers) return;
    HapticFeedback.mediumImpact();
    setState(() => _searchingOthers = true);
    final relation = ShowRelation(
      anilistId: season.id,
      malId: season.malId,
      relation: 'SEQUEL',
      type: 'ANIME',
      title: season.englishTitle ?? season.title,
      altTitle: season.englishTitle == null ? null : season.title,
      cover: season.cover,
      format: season.format,
      year: season.year,
      episodes: season.episodes,
    );
    try {
      final sources = ref.read(animeSourcesProvider);
      final match = await RelationFinder.find(relation, [for (final s in sources) (id: s.id, search: s.search)]);
      if (!mounted) return;
      if (match == null) {
        // iOS `.mediaAniList`: AniList's page in the show look.
        pushAniListInfo(context, id: season.id, title: relation.title, cover: season.cover);
      } else {
        pushTitle(
          context,
          MediaTarget(sourceId: match.sourceId, url: match.item.url, title: match.item.title, coverUrl: match.item.cover),
        );
      }
    } finally {
      if (mounted) setState(() => _searchingOthers = false);
    }
  }

  bool _pendingAskChecked = false;

  Future<void> _takePendingAsk() async {
    final pending = PendingPlayAsk.take(widget.target.sourceId, widget.target.url);
    if (pending == null || !mounted) return;
    final state = ref.read(mediaDetailProvider(widget.target));
    final media = state.media;
    final episode = state.episodes.where((e) => e.id == pending.episodeId).firstOrNull ?? _model.resumeEpisode;
    if (media == null || episode == null) return;
    await MediaPlayback.askFromPage(
      context,
      ref,
      media: media,
      episode: episode,
      kind: _model.showsSubDub ? state.kind : null,
      offersSubAndDub: _model.hasSubAndDub,
      note: pending.note,
      extras: _playExtras(),
    );
    if (mounted) _model.reloadEpisodes();
  }

  // MARK: Continue hint and anime detection

  WatchContinueHint? _continueHint;
  int? _hintFor;
  AnimeIds? _animeSuggestion;
  int? _detectedFor;

  /// What an account device is playing now for this title (Continue on), once per loaded entry and when the
  /// records change.
  Future<void> _refreshContinueHint() async {
    final state = ref.read(mediaDetailProvider(widget.target));
    final media = state.media;
    if (media == null || media.id == null) return;
    final key = CloudKeys.media(media.sourceId, media.url);
    final record = await ref.read(continueOnCenterProvider.notifier).hintRecord(key);
    if (!mounted) return;
    final offset = ref.read(accountControllerProvider).clockOffset;
    final hint = record == null
        ? null
        : WatchContinueHint.fromRecord(
            record,
            media: media,
            episodes: ref.read(mediaDetailProvider(widget.target)).episodes,
            nowMs: DateTime.now().millisecondsSinceEpoch + offset,
            offset: offset,
          );
    setState(() => _continueHint = hint);
  }

  /// Continues the hint's episode; a now-playing position is saved here first, so every way to play starts there.
  Future<void> _continueFromHint(WatchContinueHint hint, MediaEpisodeRecord episode) async {
    if (hint.savesPosition) {
      ref.read(mediaRepositoryProvider).saveProgress(
            hint.episodeId,
            MediaProgress(positionMs: hint.positionMs, durationMs: episode.durationMs),
          );
      _model.reloadEpisodes();
      final fresh = ref.read(mediaDetailProvider(widget.target)).episodes.where((e) => e.id == hint.episodeId).firstOrNull;
      await _play(fresh ?? episode);
    } else {
      await _play(episode);
    }
  }

  /// A Stremio title in the library as TV or a movie that AniList knows is offered as "Move to Anime"
  /// (`docs/stremio-anime-detect.md`).
  Future<void> _detectAnime() async {
    final state = ref.read(mediaDetailProvider(widget.target));
    final media = state.media;
    final meta = state.info?.cinemeta;
    if (media == null || !media.favorite || media.kind == MediaKind.anime || meta == null) return;
    final imdb = meta.imdbId;
    if (!imdb.startsWith('tt')) return;
    final found = (await ref.read(animeDetectStoreProvider).detect(DetectTitle(
          imdbId: imdb,
          isMovie: media.kind == MediaKind.movie,
          name: media.title,
          year: AnimeDetect.year(meta.releaseInfo),
          genres: meta.genres,
          country: meta.country,
        ))).ids;
    if (!mounted || found == null) return;
    setState(() => _animeSuggestion = found);
  }

  /// "Move to Anime": stores the title as anime with its AniList, MAL, Kitsu and IMDb ids.
  Future<void> _moveToAnime() async {
    final ids = _animeSuggestion;
    final media = _model.media;
    if (ids == null || media == null) return;
    StremioAnimeLibrary.markAnime(
      ref.read(mediaRepositoryProvider),
      ids,
      media,
      imdbId: ref.read(mediaDetailProvider(widget.target)).info?.cinemeta?.imdbId,
    );
    setState(() => _animeSuggestion = null);
    await _model.refresh();
    Haptics.play(HapticEvent.success);
  }

  /// "Watching from" (iOS `watchFrom`): moves the title to the picked source and reopens the page there; a source
  /// without the title says so and leaves it where it was.
  Future<void> _watchFrom(WatchChoice choice, List<WatchChoice> choices) async {
    final media = _model.media;
    if (media == null || _switchingSource) return;
    setState(() => _switchingSource = true);
    try {
      final target = await MediaSourceSwitcher.switchTo(
        ref,
        choice,
        media: media,
        currentName: MediaSourceSwitcher.name(MediaSourceSwitcher.currentFor(ref, widget.target.sourceId, widget.target.url), choices),
      );
      if (!mounted) return;
      Haptics.play(HapticEvent.success);
      if (target.sourceId != widget.target.sourceId || target.url != widget.target.url) {
        unawaited(Navigator.of(context).pushReplacement(
          YorinPageRoute<void>(builder: (_) => MediaDetailScreen(target: target)),
        ));
      }
    } on Object catch (error) {
      if (!mounted) return;
      Haptics.play(HapticEvent.failure);
      _show('$error', seconds: 3);
    } finally {
      if (mounted) setState(() => _switchingSource = false);
    }
  }

  Future<void> _play(MediaEpisodeRecord episode, {bool startOver = false, bool forcePick = false}) async {
    final media = ref.read(mediaDetailProvider(widget.target)).media;
    if (media == null) return;
    await MediaPlayback.play(
      context,
      ref,
      media: media,
      episode: episode,
      kind: _model.showsSubDub ? ref.read(mediaDetailProvider(widget.target)).kind : null,
      startOver: startOver,
      forcePick: forcePick,
      offersSubAndDub: _model.hasSubAndDub,
      extras: _playExtras(),
    );
    if (mounted) _model.reloadEpisodes();
  }

  Future<void> _playResume({bool forcePick = false}) async {
    final model = _model;
    final episode = model.showKind.usesMovieLayout ? model.movieEpisode : model.resumeEpisode;
    if (episode == null) return;
    await _play(episode, forcePick: forcePick);
  }

  /// Select episodes (`startSelecting`): switches to Episodes and starts the selection.
  void _startSelecting() {
    HapticFeedback.selectionClick();
    setState(() => _tab = 'Episodes');
    _model.startSelecting();
  }

  void _openTracking(BuildContext context) {
    // The Tracking feature's sheet, as iOS presents `MediaTrackingSheet`.
    final media = ref.read(mediaDetailProvider(widget.target)).media;
    final id = media?.id;
    if (media == null || id == null) return;
    unawaited(showMediaTrackingSheet(context, mediaId: id, title: media.title, kind: media.kind).then((_) {
      if (mounted) setState(() {});
    }));
  }

  Future<void> _openRelation(ShowRelation relation) async {
    HapticFeedback.mediumImpact();
    setState(() => _resolvingRelation = relation.anilistId);
    try {
      final sources = ref.read(animeSourcesProvider);
      final match = await RelationFinder.find(
        relation,
        [for (final s in sources) (id: s.id, search: s.search)],
        preferredSourceId: widget.target.sourceId,
      );
      if (!mounted) return;
      if (match == null) {
        // iOS opens AniList's info page for the title (`.mediaAniList`).
        pushAniListInfo(context, id: relation.anilistId, title: relation.title, cover: relation.cover);
        return;
      }
      pushTitle(
        context,
        MediaTarget(
          sourceId: match.sourceId,
          url: match.item.url,
          title: match.item.title,
          coverUrl: match.item.cover ?? relation.cover,
          anilistId: relation.anilistId,
        ),
      );
    } finally {
      if (mounted) setState(() => _resolvingRelation = null);
    }
  }

  Future<void> _openSimilar(ShowSimilarTitle title) async {
    HapticFeedback.mediumImpact();
    setState(() => _resolvingSimilar = title.id);
    try {
      var imdb = title.imdbId;
      if (imdb == null && title.tmdb != null) {
        imdb = await ref.read(tmdbClientProvider).imdbId(title.tmdb!);
      }
      if (!mounted) return;
      if (imdb == null) {
        _show("Couldn't find this title");
        return;
      }
      pushTitle(
        context,
        MediaTarget(
          sourceId: ref.read(stremioSourceIdProvider),
          url: '${title.isMovie ? 'movie' : 'series'}/$imdb',
          title: title.title,
          coverUrl: title.posterUrl ?? StremioPosters.poster(imdb),
          kind: title.isMovie ? MediaKind.movie : MediaKind.tv,
        ),
      );
    } finally {
      if (mounted) setState(() => _resolvingSimilar = null);
    }
  }

  static TitlePageKind _pageKind(ShowKind kind) => switch (kind) {
        ShowKind.anime || ShowKind.animeFilm => TitlePageKind.anime,
        ShowKind.tv || ShowKind.movie => TitlePageKind.movies,
      };

  String _shareText(MediaDetailState state) {
    final url = _webUrl(state);
    return url == null ? _model.title : '${_model.title} $url';
  }

  Future<void> _share(MediaDetailState state) =>
      ref.read(detailsPlatformProvider).share(context, text: _shareText(state), subject: _model.title);

  void _openWeb(MediaDetailState state) {
    final url = _webUrl(state);
    if (url != null) ref.read(detailsPlatformProvider).openWebView(context, Uri.parse(url), title: _model.title);
  }

  List<YorinMenuEntry> _downloadChoices(MediaDetailState state) => [
        for (final choice in EpisodeBulkDownload.values)
          YorinMenuAction(label: choice.label(context.l10n), onTap: () => _bulkDownload(_bulkEpisodes(choice))),
        YorinMenuAction(label: context.l10n.mediaSelectEpisodes, icon: CupertinoIcons.checkmark_circle, onTap: _startSelecting),
      ];

  /// The action bar's buttons (`MediaDetailPage.actions`): Library, Tracking, Trailer (not anime), WebView, Share,
  /// Download and Select.
  Map<TitleAction, TitleBarItem> _barItems(MediaDetailState state) {
    final model = _model;
    final kind = model.showKind;
    final hasMedia = state.media != null;
    final web = _webUrl(state);
    final trailer = model.trailerUrl;
    final inLibrary = model.inLibrary;
    final mediaId = state.media?.id;
    final tracked = mediaId == null ? 0 : (ref.read(mediaTrackingManagerProvider)?.trackedCount(mediaId) ?? 0);
    return {
      // A tap adds or removes; in the library a long press edits its categories.
      TitleAction.library: TitleBarItem(
        label: inLibrary ? context.l10n.mediaInLibrary : context.l10n.mediaAddToLibrary,
        icon: inLibrary ? CupertinoIcons.heart_fill : CupertinoIcons.heart,
        filled: inLibrary,
        onTap: hasMedia ? model.toggleLibrary : null,
        onLongPress: hasMedia && inLibrary
            ? () {
                HapticFeedback.mediumImpact();
                _editCategories(state);
              }
            : null,
      ),
      // "1 tracker" / "2 trackers", filled with a checkmark once tracked.
      if (hasMedia)
        TitleAction.tracking: TitleBarItem(
          label: tracked == 0 ? context.l10n.mediaTracking : context.l10n.mediaTrackerCount(tracked),
          icon: tracked > 0 ? CupertinoIcons.checkmark : CupertinoIcons.arrow_2_circlepath,
          filled: tracked > 0,
          onTap: () => _openTracking(context),
        ),
      if (trailer != null && !kind.isAnime)
        TitleAction.trailer: TitleBarItem(
          label: context.l10n.mediaTrailer,
          icon: CupertinoIcons.play_rectangle,
          onTap: () => launchUrl(Uri.parse(trailer), mode: LaunchMode.externalApplication),
        ),
      // A long press opens the page in the browser.
      if (web != null && ref.read(detailsPlatformProvider).canOpenWebView)
        TitleAction.webView: TitleBarItem(
          label: context.l10n.mediaWebView,
          icon: CupertinoIcons.globe,
          onTap: () => _openWeb(state),
          onLongPress: () {
            HapticFeedback.mediumImpact();
            unawaited(launchUrl(Uri.parse(web), mode: LaunchMode.externalApplication));
          },
        ),
      TitleAction.share: TitleBarItem(label: context.l10n.mediaShare, icon: CupertinoIcons.share, onTap: () => _share(state)),
      // A movie downloads at once; a series offers the bulk choices.
      if (hasMedia && state.episodes.isNotEmpty)
        TitleAction.download: kind.usesMovieLayout
            ? TitleBarItem(
                label: context.l10n.mediaDownload,
                icon: CupertinoIcons.arrow_down_circle,
                onTap: model.movieEpisode == null ? null : () => _startDownload(model.movieEpisode!),
              )
            : TitleBarItem(
                label: context.l10n.mediaDownload,
                icon: CupertinoIcons.arrow_down_circle,
                menu: () => _downloadChoices(state),
              ),
      if (state.episodes.isNotEmpty && !kind.usesMovieLayout)
        TitleAction.selectChapters: TitleBarItem(label: context.l10n.mediaSelect, icon: CupertinoIcons.checkmark_circle, onTap: _startSelecting),
    };
  }

  /// The ⋯ menu (`TitleMenu` over `menuEntries`): first the bar actions that aren't in the bar (an action with an
  /// entry of its own, like Download or Tracking, shows that entry there; Select has none), then Refresh, the
  /// watched marks, Edit categories, Match with AniList and Open in browser in the layout's order, then Customize
  /// page…. Entries named after a bar action (Download, Tracking, Share) appear only among the pinned ones.
  List<YorinMenuEntry> _moreMenu(MediaDetailState state, TitlePageLayout layout) {
    final model = _model;
    final kind = model.showKind;
    final bar = _barItems(state);
    final inBar = layout.shownButtons(bar.keys.toSet());
    final web = _webUrl(state);
    final hasMedia = state.media != null;
    final hasEpisodes = hasMedia && state.episodes.isNotEmpty;
    // `barActionEntries`: the menu's version of the bar-only actions.
    final actions = <TitleAction, List<YorinMenuEntry>>{
      if (hasMedia)
        TitleAction.library: [
          YorinMenuAction(
            label: model.inLibrary ? context.l10n.mediaRemoveFromLibrary : context.l10n.mediaAddToLibrary,
            icon: model.inLibrary ? CupertinoIcons.heart_slash : CupertinoIcons.heart,
            onTap: model.toggleLibrary,
          ),
        ],
      if (model.trailerUrl != null && !kind.isAnime)
        TitleAction.trailer: [
          YorinMenuAction(
            label: context.l10n.mediaTrailer,
            icon: CupertinoIcons.play_rectangle,
            onTap: () => launchUrl(Uri.parse(model.trailerUrl!), mode: LaunchMode.externalApplication),
          ),
        ],
      if (web != null && ref.read(detailsPlatformProvider).canOpenWebView)
        TitleAction.webView: [
          YorinMenuAction(label: context.l10n.mediaWebView, icon: CupertinoIcons.globe, onTap: () => _openWeb(state)),
        ],
    };
    final movieEpisode = model.movieEpisode;
    final entries = <String, List<YorinMenuEntry>>{
      'refresh': [YorinMenuAction(label: context.l10n.mediaRefresh, icon: CupertinoIcons.arrow_clockwise, onTap: model.refresh)],
      if (hasEpisodes)
        'markWatched': kind.usesMovieLayout
            ? [
                YorinMenuAction(
                  label: (movieEpisode?.seen ?? false) ? context.l10n.mediaMarkAsUnwatched : context.l10n.mediaMarkAsWatched,
                  icon: (movieEpisode?.seen ?? false) ? CupertinoIcons.circle : CupertinoIcons.checkmark_circle,
                  onTap: () {
                    if (movieEpisode?.id != null) model.setSeen([movieEpisode!.id!], !movieEpisode.seen);
                  },
                ),
              ]
            : [
                YorinMenuAction(
                  label: context.l10n.mediaMarkAllAsWatched,
                  icon: CupertinoIcons.checkmark_circle,
                  onTap: () => model.setSeen([for (final e in state.episodes) ?e.id], true),
                ),
                YorinMenuAction(
                  label: context.l10n.mediaMarkAllAsUnwatched,
                  icon: CupertinoIcons.circle,
                  onTap: () => model.setSeen([for (final e in state.episodes) ?e.id], false),
                ),
              ],
      if (hasEpisodes && !kind.usesMovieLayout)
        'download': [YorinSubmenu(label: context.l10n.mediaDownload, icon: CupertinoIcons.arrow_down_circle, entries: _downloadChoices(state))],
      if (model.inLibrary)
        'editCategories': [
          YorinMenuAction(label: context.l10n.mediaEditCategories, icon: CupertinoIcons.folder, onTap: () => _editCategories(state)),
        ],
      if (hasMedia)
        'tracking': [
          YorinMenuAction(
            label: context.l10n.mediaTracking,
            icon: CupertinoIcons.arrow_2_circlepath,
            symbol: 'arrow.triangle.2.circlepath',
            onTap: () => _openTracking(context),
          ),
        ],
      if (hasMedia && model.isAnime && !model.isStremio && state.info != null && _anilistMatchable(state))
        'matchAniList': [
          YorinMenuAction(label: context.l10n.mediaMatchWithAniList, icon: CupertinoIcons.link, onTap: () => _matchAniList(state)),
        ],
      if (hasMedia && ref.read(accountControllerProvider).isSignedIn)
        'recommend': [
          YorinMenuAction(label: context.l10n.mediaRecommendToFriend, icon: CupertinoIcons.paperplane, onTap: () => _recommend(state)),
        ],
      'share': [YorinMenuAction(label: context.l10n.mediaShare, icon: CupertinoIcons.share, onTap: () => _share(state))],
      if (web != null)
        'openBrowser': [
          YorinMenuAction(
            label: context.l10n.mediaOpenInBrowser,
            icon: CupertinoIcons.compass,
            symbol: 'safari',
            onTap: () => launchUrl(Uri.parse(web), mode: LaunchMode.externalApplication),
          ),
        ],
    };
    final pageKind = _pageKind(kind);
    return [
      for (final action in TitlePageLayout.pinned(inBar: inBar, topShare: layout.topShare))
        ...?(actions[action] ?? entries[action.name]),
      for (final id in layout.menuItems(entries.keys.toList())) ...?entries[id],
      const YorinMenuDivider(),
      YorinMenuAction(
        label: context.l10n.mediaCustomizePage,
        icon: CupertinoIcons.slider_horizontal_3,
        onTap: () => TitlePageEditorSheet.show(context, pageKind, content: _previewContent(state)),
      ),
    ];
  }

  /// The open title, for Customize page's preview (iOS `TitlePreviewContent`): the first three facts.
  TitlePreviewContent _previewContent(MediaDetailState state) {
    final model = _model;
    final aliases = ref.read(titleAliasesProvider);
    final title = aliases.display(model.title, kind: _titleKind);
    final facts = model.isAnime ? model.animeFacts(seasonHeader: _seasonHeader(state, model)) : model.tvFacts;
    return TitlePreviewContent(
      title: title,
      otherTitle: aliases.otherName(model.title, kind: _titleKind),
      details: [for (final f in facts.take(3)) (showFactIcon(f.icon), f.text)],
      inLibrary: model.inLibrary,
      cover: MediaPoster(title: title, coverUrl: model.posterUrl, radius: 6),
    );
  }

  /// "Recommend to a friend" (iOS `recommend`): the title with its AniList, MyAnimeList, TMDB and IMDb ids.
  void _recommend(MediaDetailState state) {
    final media = state.media;
    final id = media?.id;
    if (media == null || id == null) return;
    final ids = ref.read(mediaRepositoryProvider).externalIds(id);
    unawaited(showRecommendSheet(
      context,
      item: SharedTitle(
        title: media.title,
        cover: media.thumbnailUrl,
        itemKey: CloudKeys.media(media.sourceId, media.url),
        externalIds: {for (final e in ids.entries) if (const {'anilist', 'mal', 'tmdb', 'imdb'}.contains(e.key)) e.key: e.value},
        sourceId: media.sourceId,
        url: media.url,
      ),
      kind: switch (media.kind) { MediaKind.anime => 'anime', MediaKind.movie => 'movie', _ => 'tv' },
    ));
  }

  /// "Match with AniList" shows for an anime that isn't linked to AniList yet.
  bool _anilistMatchable(MediaDetailState state) {
    final id = state.media?.id;
    if (id == null) return false;
    return ref.read(mediaRepositoryProvider).externalIds(id)[MediaExternalProvider.anilist] == null;
  }

  /// "Match with AniList" (iOS `AniListMatchSheet`): search AniList by the title, pick the entry, and the page
  /// links to it and reloads its info.
  Future<void> _matchAniList(MediaDetailState state) async {
    final id = state.media?.id;
    if (id == null) return;
    final picked = await showAniListMatchSheet(context, ref, title: _model.title);
    if (picked == null || !mounted) return;
    ref.read(mediaRepositoryProvider).setExternalIds(id, {
      MediaExternalProvider.anilist: '${picked.id}',
      if (picked.idMal != null) MediaExternalProvider.mal: '${picked.idMal}',
    });
    unawaited(_model.relinkAniList());
  }

  /// Edit categories (`editCategories`): the library's categories sheet for this title.
  void _editCategories(MediaDetailState state) {
    final media = state.media;
    final id = media?.id;
    if (media == null || id == null) return;
    final categories = ref.read(mediaRepositoryProvider).categoryIdsOf(id);
    showMediaCategoriesSheet(context, [
      MediaLibraryItem(id: id, title: media.title, kind: media.kind, categoryIds: categories),
    ]);
  }
}

/// A top-bar icon that opens a menu (share, ⋯), as on a manga's page.
class _BarIcon extends StatelessWidget {
  const _BarIcon({required this.icon, required this.label, required this.menu, this.group});
  final IconData icon;
  final String label;
  final List<YorinMenuEntry> Function() menu;

  /// The glass group the button sits in: iOS opens a toolbar item's menu from the whole group, its trailing edge
  /// on the group's, covering the group's other buttons.
  final GlobalKey? group;

  Rect? _groupRect() {
    final box = group?.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  @override
  Widget build(BuildContext context) => YorinMenuButton(
        entries: menu,
        semanticLabel: label,
        alignEnd: true,
        anchor: group == null ? null : _groupRect,
        child: SizedBox(
          width: 48,
          height: NavBarMetrics.button,
          child: Center(child: Icon(icon, size: 24, color: context.palette.onSurface)),
        ),
      );
}

/// The top bar's Share (iOS `ShareLink`): opens the share sheet at once.
class _ShareIcon extends StatelessWidget {
  const _ShareIcon({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: context.l10n.mediaShare,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(
            width: 48,
            height: NavBarMetrics.button,
            child: Center(child: Icon(CupertinoIcons.share, size: 24, color: context.palette.onSurface)),
          ),
        ),
      );
}

/// The Play capsule (`MediaDetailPage.playCapsule`): headline, 26 × 14 padding, the kind's accent with a soft
/// shadow; tap plays, long press chooses the source.
class _PlayCapsule extends StatelessWidget {
  const _PlayCapsule({
    required this.label,
    required this.accent,
    required this.onAccent,
    required this.onPlay,
    required this.onChoose,
  });
  final String label;
  final Color accent;
  final Color onAccent;
  final VoidCallback onPlay;
  final VoidCallback onChoose;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        customSemanticsActions: {CustomSemanticsAction(label: context.l10n.mediaChooseSource): onChoose},
        excludeSemantics: true,
        child: GestureDetector(
          onTap: onPlay,
          onLongPress: () {
            HapticFeedback.mediumImpact();
            onChoose();
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 14),
            decoration: ShapeDecoration(
              shape: const StadiumBorder(),
              color: accent,
              shadows: const [BoxShadow(color: Color(0x40000000), blurRadius: 24, offset: Offset(0, 6))],
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(CupertinoIcons.play_fill, size: 18, color: onAccent),
              const SizedBox(width: 8),
              Text(label, style: IosType.headline.copyWith(color: onAccent)),
            ]),
          ),
        ),
      );
}

/// Pushes a title page on the current tab's stack, as SwiftUI's `NavigationLink` in the tab's `NavigationStack`: the
/// floating tab bar stays visible (a manga's page is pushed the same way). [MediaShowPaths.detail] stays for links
/// that open a title from outside a tab.
void pushTitle(BuildContext context, MediaTarget target) {
  Navigator.of(context).push(YorinPageRoute<void>(builder: (_) => MediaDetailScreen(target: target)));
}

/// Pushes the AniList info page of a catalog title (Discover's "info" action) on the current tab's stack.
void pushCatalogInfo(BuildContext context, CatalogMedia media) {
  Navigator.of(context).push(YorinPageRoute<void>(builder: (_) => CatalogInfoScreen(media: media)));
}

/// Pushes a Discover See-all grid on the current tab's stack (iOS `Route.discoverGrid`, `Routes.swift:66`): the tab bar
/// stays, a re-tap pops it, and the tab keeps it across a mode switch.
void pushDiscoverGrid(BuildContext context, DiscoverGridArgs args) {
  ShellNavigation.tabNavigator(context)
      .push(YorinPageRoute<void>(builder: (_) => DiscoverGridScreen(args: args)));
}

/// Pushes the airing schedule on the current tab's stack (iOS `Route.schedule`, `Routes.swift:67`).
void pushSchedule(BuildContext context) {
  ShellNavigation.tabNavigator(context).push(YorinPageRoute<void>(builder: (_) => const ScheduleScreen()));
}

/// Opens a media route ([MediaShowPaths.detail] with a [MediaTarget], [MediaShowPaths.catalogInfo] with a
/// [CatalogMedia], [MediaShowPaths.grid] with [DiscoverGridArgs], [MediaShowPaths.schedule]) on the current tab's
/// stack, as SwiftUI's `NavigationLink`, so the tab bar stays; other paths go through the router. Returns false
/// when [location] isn't one of these.
bool pushMediaPath(BuildContext context, String location, Object? extra) {
  if (location == MediaShowPaths.grid && extra is DiscoverGridArgs) {
    pushDiscoverGrid(context, extra);
    return true;
  }
  if (location == MediaShowPaths.schedule) {
    pushSchedule(context);
    return true;
  }
  if (location == MediaShowPaths.detail && extra is MediaTarget) {
    pushTitle(context, extra);
    return true;
  }
  if (location == MediaShowPaths.catalogInfo && extra is CatalogMedia) {
    pushCatalogInfo(context, extra);
    return true;
  }
  return false;
}

/// The Stremio source's id, as the Movies & TV feature registers it.
final stremioSourceIdProvider = Provider<int>((ref) => stremioSourceId);
