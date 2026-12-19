/// Migration (iOS `MigrationViews`, `MigrationConfirm`, `BatchMigrationViews`): pick a source, pick a series, pick
/// the same title on another source, choose what to carry over; or select several series and migrate them together.
library;

import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/providers.dart';
import '../../data/db/records.dart';
import '../../data/db/repositories/manga_repository.dart' show LibraryManga;
import '../../design/theme.dart';
import '../../design/tokens.dart';
import '../../design/widgets/cover_image.dart';
import '../../design/widgets/grouped_section.dart';
import '../../design/widgets/ios_type.dart';
import '../../design/widgets/large_title_page.dart';
import '../../design/widgets/palette_extras.dart';
import '../../design/widgets/states.dart';
import '../../domain/manga.dart';
import '../../sources/manga_source.dart';
import '../browse/browse_prefs.dart';
import '../browse/source_sections.dart';
import 'migration_logic.dart';
import 'sheet_frame.dart';
import 'source_widgets.dart';
import '../../design/widgets/bottom_inset.dart';
import '../../app/shell_navigation.dart' show tabBarHiddenRouteName;
import '../../design/widgets/search_field.dart' show ScrollQuiet;
import '../../design/widgets/yorin_page_route.dart';
import '../../l10n/l10n.dart';

/// Browse › Migration: the sources that have library titles, with counts.
class MigrationSourcesScreen extends ConsumerWidget {
  const MigrationSourcesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final library = ref.watch(libraryProvider).value ?? const <LibraryManga>[];
    final sources = {for (final s in ref.watch(sourcesProvider)) s.id: s};
    final icons = ref.watch(sourceIconsProvider);
    final counts = <int, int>{};
    for (final entry in library) {
      counts[entry.manga.source] = (counts[entry.manga.source] ?? 0) + 1;
    }
    final ids = counts.keys.toList()
      ..sort((a, b) => (sources[a]?.name ?? '').toLowerCase().compareTo((sources[b]?.name ?? '').toLowerCase()));
    return InlineTitlePage(
      title: context.l10n.browseMenuMigration,
      child: SafeArea(
        bottom: false,
        child: ids.isEmpty
            ? Center(
                child: EmptyStateView(
                  icon: CupertinoIcons.arrow_right_arrow_left,
                  title: context.l10n.browseNothingToMigrate,
                  message: context.l10n.browseNothingToMigrateMessage,
                ),
              )
            : ListView(
                padding: const EdgeInsets.only(top: Spacing.m, bottom: Spacing.xxl).plusBottomInset(context),
                children: [
                  GroupedSection(
                    separatorIndent: Spacing.l + 36 + Spacing.m,
                    children: [
                      for (final id in ids)
                        PressableRow(
                          onTap: () => Navigator.of(context).push(YorinPageRoute<void>(builder: (_) => MigrationMangaScreen(sourceId: id))),
                          child: Row(
                            children: [
                              SourceIconView(name: sources[id]?.name ?? '?', lang: sources[id]?.lang, size: 36, data: icons[id]),
                              const SizedBox(width: Spacing.m),
                              Expanded(child: Text(sources[id]?.name ?? context.l10n.browseSourceNumber('$id'), style: IosType.body.copyWith(color: palette.onSurface))),
                              Text('${counts[id]}', style: IosType.body.copyWith(color: palette.secondaryText)),
                              const SizedBox(width: Spacing.s),
                              Icon(CupertinoIcons.chevron_right, size: 14, color: palette.secondaryText),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ),
      ),
    );
  }
}

/// One source's library series to migrate: tap one to migrate it, or Select several (or all) to migrate together.
class MigrationMangaScreen extends ConsumerStatefulWidget {
  const MigrationMangaScreen({super.key, required this.sourceId});
  final int sourceId;

  @override
  ConsumerState<MigrationMangaScreen> createState() => _MigrationMangaScreenState();
}

class _MigrationMangaScreenState extends ConsumerState<MigrationMangaScreen> {
  var _selecting = false;
  final _selection = <int>{};

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final source = ref.watch(sourceByIdProvider(widget.sourceId));
    final all = [
      for (final m in ref.watch(libraryProvider).value ?? const <LibraryManga>[])
        if (m.manga.source == widget.sourceId) m,
    ]..sort((a, b) => a.manga.title.toLowerCase().compareTo(b.manga.title.toLowerCase()));
    final headers = source?.headers ?? const <String, String>{};
    Widget row(LibraryManga item) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: Spacing.l, vertical: 6),
          child: Row(
            children: [
              if (_selecting) ...[
                Icon(
                  _selection.contains(item.id) ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.circle,
                  color: _selection.contains(item.id) ? palette.primary : palette.secondaryText,
                ),
                const SizedBox(width: Spacing.m),
              ],
              SizedBox(width: 40, child: CoverImage(url: item.manga.thumbnailUrl, headers: headers, radius: 4, framed: false)),
              const SizedBox(width: Spacing.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.manga.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: IosType.body.copyWith(color: palette.onSurface)),
                    Text(context.l10n.browseChaptersCount(item.totalChapters), style: IosType.caption.copyWith(color: palette.secondaryText)),
                  ],
                ),
              ),
              if (!_selecting) Icon(CupertinoIcons.chevron_right, size: 14, color: palette.secondaryText),
            ],
          ),
        );
    return InlineTitlePage(
      title: _selecting ? context.l10n.browseSelectedOf(_selection.length, all.length) : (source?.name ?? context.l10n.browseMenuMigration),
      trailing: CupertinoButton(
        padding: EdgeInsets.zero,
        minimumSize: const Size(44, 44),
        onPressed: () => setState(() {
          _selecting = !_selecting;
          _selection.clear();
        }),
        child: Text(_selecting ? context.l10n.commonCancel : context.l10n.browseSelect, style: IosType.body.copyWith(color: palette.primary)),
      ),
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: all.isEmpty
                  ? Center(child: EmptyStateView(icon: CupertinoIcons.book, title: context.l10n.browseNoSeriesLeft))
                  : ListView(
                      padding: const EdgeInsets.only(top: Spacing.m, bottom: Spacing.xxl).plusBottomInset(context),
                      children: [
                        if (!_selecting && all.length > 1)
                          GroupedSection(
                            children: [
                              AccentButtonRow(
                                icon: CupertinoIcons.checkmark_square,
                                label: context.l10n.browseMigrateSeveral,
                                onTap: () => setState(() {
                                  _selecting = true;
                                  _selection
                                    ..clear()
                                    ..addAll(all.map((m) => m.id));
                                }),
                              ),
                            ],
                          ),
                        GroupedSection(
                          separatorIndent: Spacing.l + 40 + Spacing.m,
                          children: [
                            for (final item in all)
                              PressableRow(
                                padding: EdgeInsets.zero,
                                onTap: () {
                                  if (_selecting) {
                                    HapticFeedback.selectionClick();
                                    setState(() => _selection.contains(item.id) ? _selection.remove(item.id) : _selection.add(item.id));
                                  } else {
                                    // The results (`MigrationResultsView`) keep the tab bar, as from details, Source
                                    // health and Continue on; only `PreMigrationView`'s source picker hides it.
                                    Navigator.of(context).push(YorinPageRoute<void>(
                                      builder: (_) => MigrationSearchScreen(manga: item.manga),
                                    ));
                                  }
                                },
                                child: row(item),
                              ),
                          ],
                        ),
                        if (!_selecting && all.length > 1)
                          SectionFooter(context.l10n.browseMigrateSeveralFooter),
                      ],
                    ),
            ),
            if (_selecting)
              Padding(
                padding: EdgeInsets.fromLTRB(Spacing.l, Spacing.s, Spacing.l, MediaQuery.paddingOf(context).bottom + Spacing.l),
                child: GestureDetector(
                  onTap: _selection.isEmpty
                      ? null
                      : () {
                          final chosen = [for (final m in all) if (_selection.contains(m.id)) m.manga];
                          Navigator.of(context).push(YorinPageRoute<void>(
                            // `BatchMigrationView` hides the tab bar.
                            settings: const RouteSettings(name: tabBarHiddenRouteName),
                            builder: (_) => BatchMigrationScreen(series: chosen),
                          ));
                        },
                  child: Opacity(
                    opacity: _selection.isEmpty ? 0.5 : 1,
                    child: Container(
                      height: 50,
                      alignment: Alignment.center,
                      decoration: ShapeDecoration(color: palette.primary, shape: const StadiumBorder()),
                      child: Text(
                        context.l10n.browseMigrateSeries(_selection.length),
                        style: IosType.body.bold.copyWith(color: palette.onPrimary),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The sources a migration looks at: installed ones the user browses, other than [excluding].
List<MangaSource> migrationSources(WidgetRef ref, {int? excluding}) {
  final hidden = ref.read(hiddenSourcesProvider);
  return [
    for (final s in ref.read(sourcesProvider))
      if (s.id != excluding && !hidden.contains('${s.id}') && s.kind != SourceKind.demo) s,
  ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
}

/// Migrating one title: the search on every other source, results by source with their chapter counts, then the
/// options sheet.
class MigrationSearchScreen extends ConsumerStatefulWidget {
  const MigrationSearchScreen({super.key, required this.manga, this.pickOnly = false});
  final MangaRecord manga;

  /// Returns the picked [MigrationTarget] instead of migrating (the batch's "Choose another").
  final bool pickOnly;

  @override
  ConsumerState<MigrationSearchScreen> createState() => _MigrationSearchScreenState();
}

class _SearchRow {
  _SearchRow(this.source);
  final MangaSource source;
  var loading = true;
  Object? error;
  List<SourceManga> results = const [];
}

class _MigrationSearchScreenState extends ConsumerState<MigrationSearchScreen> {
  late final _query = TextEditingController(text: widget.manga.title);
  var _rows = <_SearchRow>[];
  var _generation = 0;
  final _counts = <String, int?>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _search());
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final generation = ++_generation;
    final text = _query.text.trim();
    final sources = migrationSources(ref, excluding: null);
    setState(() => _rows = [for (final s in sources) _SearchRow(s)]);
    if (text.isEmpty) {
      setState(() {
        for (final r in _rows) {
          r.loading = false;
        }
      });
      return;
    }
    // A few at a time, so a long source list does not open a hundred connections at once.
    var next = 0;
    Future<void> worker() async {
      while (next < _rows.length) {
        final row = _rows[next++];
        try {
          final page = await row.source.search(text, 1).timeout(const Duration(seconds: 25));
          if (generation != _generation || !mounted) return;
          setState(() {
            row.results = page.mangas.take(12).toList();
            row.loading = false;
          });
        } catch (error) {
          if (generation != _generation || !mounted) return;
          setState(() {
            row.error = error;
            row.loading = false;
          });
        }
      }
    }

    await Future.wait([for (var i = 0; i < 3; i++) worker()]);
  }

  Future<void> _count(MangaSource source, SourceManga manga) async {
    final key = '${source.id}|${manga.url}';
    if (_counts.containsKey(key)) return;
    _counts[key] = null;
    try {
      final chapters = await source.chapters(manga);
      if (mounted) setState(() => _counts[key] = chapters.length);
    } catch (_) {
      if (mounted) setState(() => _counts[key] = -1);
    }
  }

  Future<void> _choose(MangaSource source, SourceManga manga) async {
    final key = '${source.id}|${manga.url}';
    final target = MigrationTarget(source: source, manga: manga, chapters: (_counts[key] ?? -1) >= 0 ? _counts[key] : null);
    if (widget.pickOnly) {
      Navigator.of(context).pop(target);
      return;
    }
    await showSourcesSheet<void>(
      context,
      title: context.l10n.browseMenuMigration,
      heightFactor: 0.75,
      builder: (sheet) => MigrationConfirmSheet(
        from: widget.manga,
        to: target,
        onDone: () {
          Navigator.of(sheet).pop();
          if (mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return InlineTitlePage(
      title: widget.manga.title,
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.only(top: Spacing.m, bottom: Spacing.xxl).plusBottomInset(context),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Spacing.l, 0, Spacing.l, Spacing.m),
              child: ScrollQuiet(child: CupertinoSearchTextField(
                controller: _query,
                placeholder: context.l10n.browseSearchOtherSources,
                style: TextStyle(color: palette.onSurface),
                onSubmitted: (_) => _search(),
              )),
            ),
            if (_rows.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 40),
                child: EmptyStateView(icon: CupertinoIcons.compass, title: context.l10n.browseNoOtherSources, message: context.l10n.browseNoOtherSourcesMessage),
              ),
            for (final row in _rows)
              GroupedSection(
                header: row.source.name,
                separatorIndent: Spacing.l + 40 + Spacing.m,
                children: [
                  if (row.loading)
                    const Padding(padding: EdgeInsets.all(Spacing.l), child: Center(child: CupertinoActivityIndicator()))
                  else if (row.error != null)
                    Padding(
                      padding: const EdgeInsets.all(Spacing.l),
                      child: Text(describeError(row.error!), style: IosType.footnote.copyWith(color: palette.secondaryText)),
                    )
                  else if (row.results.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(Spacing.l),
                      child: Text(context.l10n.browseNoResultsShort, style: IosType.footnote.copyWith(color: palette.secondaryText)),
                    )
                  else
                    for (final manga in row.results)
                      Builder(builder: (context) {
                        _count(row.source, manga);
                        final count = _counts['${row.source.id}|${manga.url}'];
                        return PressableRow(
                          padding: const EdgeInsets.symmetric(horizontal: Spacing.l, vertical: 6),
                          onTap: () => _choose(row.source, manga),
                          child: Row(
                            children: [
                              SizedBox(width: 40, child: CoverImage(url: manga.thumbnailUrl, headers: row.source.headers, radius: 4, framed: false)),
                              const SizedBox(width: Spacing.m),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(manga.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: IosType.body.copyWith(color: palette.onSurface)),
                                    Text(
                                      count == null ? context.l10n.browseCountingChapters : (count < 0 ? context.l10n.browseChaptersUnavailable : context.l10n.browseChaptersCount(count)),
                                      style: IosType.caption.copyWith(color: palette.secondaryText),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// J2K's migration options: what to carry over, then Copy or Migrate.
class MigrationConfirmSheet extends ConsumerStatefulWidget {
  const MigrationConfirmSheet({super.key, required this.from, required this.to, required this.onDone});
  final MangaRecord from;
  final MigrationTarget to;
  final VoidCallback onDone;

  @override
  ConsumerState<MigrationConfirmSheet> createState() => _MigrationConfirmSheetState();
}

class _MigrationConfirmSheetState extends ConsumerState<MigrationConfirmSheet> {
  var _busy = false;
  String? _error;

  Future<void> _run(bool replace) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final options = MigrationFlags(ref.read(intSettingProvider(BrowseKeys.migrateFlags)));
      await ref.read(migrationRunnerProvider).migrate(from: widget.from, to: widget.to, options: options, replace: replace);
      if (mounted) widget.onDone();
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = describeError(error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final flags = MigrationFlags(ref.watch(intSettingProvider(BrowseKeys.migrateFlags)));
    final notifier = ref.read(intSettingProvider(BrowseKeys.migrateFlags).notifier);
    final fromChapters = ref.watch(libraryProvider).value?.where((m) => m.id == widget.from.id).firstOrNull?.totalChapters;
    final targetCount = widget.to.chapters;
    Widget summary(String label, String title, String? detail) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: Spacing.l, vertical: Spacing.m),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: IosType.body.copyWith(color: palette.onSurface)),
              const SizedBox(width: Spacing.l),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(title, textAlign: TextAlign.end, style: IosType.body.copyWith(color: palette.secondaryText)),
                    if (detail != null) Text(detail, style: IosType.caption.copyWith(color: palette.secondaryText)),
                  ],
                ),
              ),
            ],
          ),
        );
    Widget option(String title, int bit) => SwitchRow(title: title, value: flags.has(bit), onChanged: (on) => notifier.set(flags.toggled(bit, on).flags));
    Widget button(String label, VoidCallback onTap, {bool primary = false}) => GestureDetector(
          onTap: _busy ? null : onTap,
          child: Opacity(
            opacity: _busy ? 0.5 : 1,
            child: Container(
              height: 50,
              alignment: Alignment.center,
              decoration: ShapeDecoration(color: primary ? palette.primary : palette.card(dark: context.isDark), shape: const StadiumBorder()),
              child: _busy && primary
                  ? CupertinoActivityIndicator(color: palette.onPrimary)
                  : Text(label, style: IosType.body.bold.copyWith(color: primary ? palette.onPrimary : palette.primary)),
            ),
          ),
        );
    return ListView(
      padding: const EdgeInsets.only(top: Spacing.m, bottom: Spacing.xxl).plusBottomInset(context),
      children: [
        GroupedSection(
          children: [
            summary(context.l10n.browseMigrateFrom, widget.from.title, fromChapters == null ? null : context.l10n.browseChaptersCount(fromChapters)),
            summary(context.l10n.browseMigrateTo, widget.to.manga.title, targetCount == null ? context.l10n.browseCountingChapters : context.l10n.browseChaptersCount(targetCount)),
          ],
        ),
        GroupedSection(
          header: context.l10n.browseCarryOver,
          children: [
            option(context.l10n.browseCarryChapters, MigrationFlags.chapters),
            option(context.l10n.browseCarryCategories, MigrationFlags.categories),
            option(context.l10n.browseCarryTracking, MigrationFlags.tracking),
          ],
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(Spacing.xl, 0, Spacing.xl, Spacing.m),
            child: Text(_error!, style: IosType.footnote.copyWith(color: CupertinoColors.systemRed)),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Spacing.l),
          child: Column(
            children: [
              button(context.l10n.browseMigrate, () => _run(true), primary: true),
              const SizedBox(height: Spacing.s),
              button(context.l10n.browseCopy, () => _run(false)),
            ],
          ),
        ),
        SectionFooter(context.l10n.browseMigrateFooter),
      ],
    );
  }
}

// MARK: Batch

enum _BatchSearch { waiting, searching, found, notFound }

enum _BatchOutcome { pending, migrating, migrated, failed }

class _BatchItem {
  _BatchItem(this.manga);
  final MangaRecord manga;
  var search = _BatchSearch.waiting;
  MigrationTarget? target;
  var skipped = false;
  var outcome = _BatchOutcome.pending;
  String? failure;

  bool get isReady => target != null && !skipped && outcome != _BatchOutcome.migrated;
}

/// Many series from one source: each is searched on the chosen sources in order (a few at a time), gets the first
/// good title match, which can be changed or skipped, and then every matched series is migrated with the same
/// options (Mihon's `MigrationListScreen`).
class BatchMigrationScreen extends ConsumerStatefulWidget {
  const BatchMigrationScreen({super.key, required this.series});
  final List<MangaRecord> series;

  @override
  ConsumerState<BatchMigrationScreen> createState() => _BatchMigrationScreenState();
}

class _BatchMigrationScreenState extends ConsumerState<BatchMigrationScreen> {
  late final _items = [for (final m in widget.series) _BatchItem(m)];
  late List<MangaSource> _sources;
  final _disabled = <int>{};
  var _started = false;
  var _migrating = false;
  var _replace = true;

  @override
  void initState() {
    super.initState();
    _sources = migrationSources(ref, excluding: widget.series.isEmpty ? null : widget.series.first.source);
  }

  Future<void> _start() async {
    setState(() => _started = true);
    final chosen = [for (final s in _sources) if (!_disabled.contains(s.id)) s];
    var next = 0;
    Future<void> worker() async {
      while (next < _items.length) {
        final item = _items[next++];
        if (!mounted) return;
        setState(() => item.search = _BatchSearch.searching);
        MigrationTarget? found;
        for (final source in chosen) {
          try {
            final page = await source.search(item.manga.title, 1).timeout(const Duration(seconds: 25));
            final best = MigrationTitleMatch.best<SourceManga>(item.manga.title, page.mangas.take(12), (m) => m.title);
            if (best != null) {
              int? count;
              try {
                count = (await source.chapters(best).timeout(const Duration(seconds: 25))).length;
              } catch (_) {
                count = null;
              }
              found = MigrationTarget(source: source, manga: best, chapters: count);
              break;
            }
          } catch (_) {
            continue;
          }
        }
        if (!mounted) return;
        setState(() {
          item.target = found;
          item.search = found == null ? _BatchSearch.notFound : _BatchSearch.found;
        });
      }
    }

    await Future.wait([for (var i = 0; i < 3; i++) worker()]);
  }

  Future<void> _migrateAll() async {
    setState(() => _migrating = true);
    final runner = ref.read(migrationRunnerProvider);
    final options = MigrationFlags(ref.read(intSettingProvider(BrowseKeys.migrateFlags)));
    for (final item in _items.where((i) => i.isReady)) {
      if (!mounted) return;
      setState(() => item.outcome = _BatchOutcome.migrating);
      try {
        await runner.migrate(from: item.manga, to: item.target!, options: options, replace: _replace);
        if (mounted) setState(() => item.outcome = _BatchOutcome.migrated);
      } catch (error) {
        if (mounted) {
          setState(() {
            item.outcome = _BatchOutcome.failed;
            item.failure = describeError(error);
          });
        }
      }
    }
    if (mounted) setState(() => _migrating = false);
  }

  Future<void> _change(_BatchItem item) async {
    final picked = await Navigator.of(context).push<MigrationTarget>(
      YorinPageRoute(builder: (_) => MigrationSearchScreen(manga: item.manga, pickOnly: true)),
    );
    if (picked != null && mounted) {
      setState(() {
        item.target = picked;
        item.search = _BatchSearch.found;
        item.skipped = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final flags = MigrationFlags(ref.watch(intSettingProvider(BrowseKeys.migrateFlags)));
    final flagsNotifier = ref.read(intSettingProvider(BrowseKeys.migrateFlags).notifier);
    final ready = _items.where((i) => i.isReady).length;
    final migrated = _items.where((i) => i.outcome == _BatchOutcome.migrated).length;
    final searching = _items.any((i) => i.search == _BatchSearch.waiting || i.search == _BatchSearch.searching);
    final done = _started && !searching;
    return InlineTitlePage(
      title: context.l10n.browseMigrateSeries(widget.series.length),
      child: SafeArea(
        bottom: false,
        child: !_started
            ? ListView(
                padding: const EdgeInsets.only(top: Spacing.m, bottom: Spacing.xxl).plusBottomInset(context),
                children: [
                  GroupedSection(
                    header: context.l10n.browseLookOnSources,
                    separatorIndent: Spacing.l + 36 + Spacing.m,
                    children: [
                      for (final source in _sources)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: Spacing.l, vertical: 6),
                          child: Row(
                            children: [
                              SourceIconView(name: source.name, lang: source.lang, size: 36),
                              const SizedBox(width: Spacing.m),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(source.name, style: IosType.body.copyWith(color: palette.onSurface)),
                                    Text(sourceSubtitle(source), style: IosType.caption.copyWith(color: palette.secondaryText)),
                                  ],
                                ),
                              ),
                              CupertinoSwitch(
                                value: !_disabled.contains(source.id),
                                activeTrackColor: palette.primary,
                                onChanged: (on) => setState(() => on ? _disabled.remove(source.id) : _disabled.add(source.id)),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  SectionFooter(context.l10n.browseLookOnSourcesFooter),
                  GroupedSection(
                    header: context.l10n.browseCarryOver,
                    children: [
                      SwitchRow(title: context.l10n.browseCarryChapters, value: flags.has(MigrationFlags.chapters), onChanged: (on) => flagsNotifier.set(flags.toggled(MigrationFlags.chapters, on).flags)),
                      SwitchRow(title: context.l10n.browseCarryCategories, value: flags.has(MigrationFlags.categories), onChanged: (on) => flagsNotifier.set(flags.toggled(MigrationFlags.categories, on).flags)),
                      SwitchRow(title: context.l10n.browseCarryTracking, value: flags.has(MigrationFlags.tracking), onChanged: (on) => flagsNotifier.set(flags.toggled(MigrationFlags.tracking, on).flags)),
                      SwitchRow(title: context.l10n.browseRemoveOldEntries, value: _replace, onChanged: (on) => setState(() => _replace = on)),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Spacing.l),
                    child: GestureDetector(
                      onTap: _sources.length == _disabled.length ? null : _start,
                      child: Container(
                        height: 50,
                        alignment: Alignment.center,
                        decoration: ShapeDecoration(color: palette.primary, shape: const StadiumBorder()),
                        child: Text(context.l10n.browseFindMatches, style: IosType.body.bold.copyWith(color: palette.onPrimary)),
                      ),
                    ),
                  ),
                ],
              )
            : Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.only(top: Spacing.m, bottom: Spacing.xxl).plusBottomInset(context),
                      children: [
                        GroupedSection(
                          separatorIndent: Spacing.l,
                          children: [
                            for (final item in _items) _batchRow(context, item),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(Spacing.l, Spacing.s, Spacing.l, MediaQuery.paddingOf(context).bottom + Spacing.l),
                    child: GestureDetector(
                      onTap: done && !_migrating && ready > 0 ? _migrateAll : null,
                      child: Opacity(
                        opacity: done && !_migrating && ready > 0 ? 1 : 0.5,
                        child: Container(
                          height: 50,
                          alignment: Alignment.center,
                          decoration: ShapeDecoration(color: palette.primary, shape: const StadiumBorder()),
                          child: _migrating || !done
                              ? CupertinoActivityIndicator(color: palette.onPrimary)
                              : Text(
                                  ready == 0 && migrated > 0 ? context.l10n.browseMigratedCount(migrated) : context.l10n.browseMigrateSeries(ready),
                                  style: IosType.body.bold.copyWith(color: palette.onPrimary),
                                ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _batchRow(BuildContext context, _BatchItem item) {
    final palette = context.palette;
    final secondary = IosType.caption.copyWith(color: palette.secondaryText);
    final target = item.target;
    final String status;
    switch (item.outcome) {
      case _BatchOutcome.migrated:
        status = context.l10n.browseMigrated;
      case _BatchOutcome.migrating:
        status = context.l10n.browseMigrating;
      case _BatchOutcome.failed:
        status = item.failure ?? context.l10n.browseFailed;
      case _BatchOutcome.pending:
        status = switch (item.search) {
          _BatchSearch.waiting => context.l10n.browseWaiting,
          _BatchSearch.searching => context.l10n.browseSearching,
          _BatchSearch.notFound => context.l10n.browseNotFound,
          _BatchSearch.found => item.skipped
              ? context.l10n.browseSkipped
              : '${target!.source.name}${target.chapters == null ? '' : ' · ${context.l10n.browseChaptersCount(target.chapters!)}'}',
        };
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Spacing.l, vertical: Spacing.m),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.manga.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: IosType.body.copyWith(color: palette.onSurface)),
                if (target != null)
                  Text('→ ${target.manga.title}', maxLines: 1, overflow: TextOverflow.ellipsis, style: IosType.subheadline.copyWith(color: palette.onSurface.withValues(alpha: 0.8))),
                Text(status, maxLines: 2, overflow: TextOverflow.ellipsis, style: secondary),
              ],
            ),
          ),
          if (item.search == _BatchSearch.searching || item.outcome == _BatchOutcome.migrating)
            const CupertinoActivityIndicator()
          else if (item.outcome == _BatchOutcome.migrated)
            Icon(CupertinoIcons.checkmark_circle_fill, color: palette.primary)
          else if (item.search == _BatchSearch.found || item.search == _BatchSearch.notFound) ...[
            GestureDetector(
              onTap: () => _change(item),
              child: Padding(
                padding: const EdgeInsets.all(Spacing.s),
                child: Text(item.search == _BatchSearch.notFound ? context.l10n.browseSearch : context.l10n.browseChange, style: IosType.footnote.bold.copyWith(color: palette.primary)),
              ),
            ),
            if (item.search == _BatchSearch.found)
              GestureDetector(
                onTap: () => setState(() => item.skipped = !item.skipped),
                child: Padding(
                  padding: const EdgeInsets.all(Spacing.s),
                  child: Text(item.skipped ? context.l10n.browseInclude : context.l10n.browseSkip, style: IosType.footnote.bold.copyWith(color: palette.secondaryText)),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
