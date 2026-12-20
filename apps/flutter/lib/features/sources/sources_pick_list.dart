/// The pick list of a repository's sources and the big-repo page (iOS `SourcePickState`, `SourcesPickList`,
/// `SourcesRepoPage`): your languages open (five rows, then "Show N more"), the others folded with counts; search,
/// Popular, A–Z, Newest and Not installed; "Install N" and "Clear" at the bottom.
library;

import 'package:yorin/design/widgets/glass.dart' show GlassBackdrop;
import 'dart:ui' show ImageFilter;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design/theme.dart';
import '../../design/widgets/ios_type.dart';
import '../../design/widgets/palette_extras.dart';
import '../../design/widgets/yorin_nav_bar.dart';
import '../browse/browse_prefs.dart';
import '../browse/source_sections.dart' show languageName, sortedLanguages;
import 'install_queue.dart';
import 'source_grouping.dart';
import 'source_widgets.dart';
import 'sources_catalog.dart';
import '../../l10n/l10n.dart';

/// What is ticked and folded in a pick list. Shared by the Add sheet and the big-repo page, so ticks survive going
/// from one to the other.
class SourcePickState extends ChangeNotifier {
  Set<String> _ticked = {};

  /// Languages the user opened or closed, against their default (your languages open, the rest folded).
  final flipped = <String>{};

  /// Languages showing all their rows instead of the first five.
  final showingAll = <String>{};
  String _query = '';
  SourceOrder _order = SourceOrder.popular;
  bool _onlyNew = false;

  Set<String> get ticked => _ticked;
  set ticked(Set<String> value) {
    _ticked = value;
    notifyListeners();
  }

  String get query => _query;
  set query(String value) {
    _query = value;
    notifyListeners();
  }

  SourceOrder get order => _order;
  bool get onlyNew => _onlyNew;

  void setOrder(SourceOrder order) {
    _order = order;
    _onlyNew = false;
    notifyListeners();
  }

  void toggleOnlyNew() {
    _onlyNew = !_onlyNew;
    notifyListeners();
  }

  void toggle(String id) {
    final next = {..._ticked};
    if (!next.remove(id)) next.add(id);
    _ticked = next;
    HapticFeedback.selectionClick();
    notifyListeners();
  }

  void flip(String lang) {
    if (!flipped.remove(lang)) flipped.add(lang);
    notifyListeners();
  }

  void showAll(String lang) {
    showingAll.add(lang);
    notifyListeners();
  }
}

/// What the grouping reads of a catalog entry (iOS `AvailableItem.grouping`).
AvailableSource groupingOf(CatalogEntry entry, {bool markingInstalled = true}) => AvailableSource(
      id: entry.id,
      name: entry.name,
      lang: entry.lang,
      popular: entry.popular,
      runnable: entry.runnable,
      installed: markingInstalled && entry.installed,
    );

/// The sources of a repository by language.
class SourcesPickList extends ConsumerWidget {
  const SourcesPickList({super.key, required this.items, required this.languages, required this.state});
  final List<CatalogEntry> items;
  final List<String> languages;
  final SourcePickState state;

  List<CatalogEntry> get _visible {
    final query = state.query.trim().toLowerCase();
    return [
      for (final item in items)
        if ((query.isEmpty || item.name.toLowerCase().contains(query)) && !(state.onlyNew && item.installed)) item,
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visible = _visible;
    final groups = SourceGrouping.groupAvailable(
      [for (final e in visible) groupingOf(e, markingInstalled: state.onlyNew)],
      languages: languages,
      order: state.order,
    );
    final byId = {for (final e in visible) e.id: e};
    final secondary = secondaryLabel(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final section in groups.sections)
          Padding(padding: const EdgeInsets.only(bottom: 10), child: _sectionCard(context, ref, section, byId)),
        if (groups.leftOut > 0)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              context.l10n.browseLeftOutIsAre(groups.leftOut),
              style: IosType.footnote.copyWith(color: secondary),
            ),
          ),
        if (groups.sections.isEmpty)
          Padding(
            padding: const EdgeInsets.all(20),
            child: Text(
              state.query.isEmpty ? context.l10n.browseNothingToShow : context.l10n.browseNothingMatches(state.query),
              style: IosType.subheadline.copyWith(color: secondary),
            ),
          ),
      ],
    );
  }

  bool _isOpen(LanguageGroup section) => state.query.isNotEmpty || (section.open != state.flipped.contains(section.lang));

  Widget _sectionCard(BuildContext context, WidgetRef ref, LanguageGroup section, Map<String, CatalogEntry> byId) {
    final palette = context.palette;
    final accent = palette.readableAccent(palette.background);
    final open = _isOpen(section);
    final picked = section.ids.where(state.ticked.contains).length;
    final small = section.count < SourceGrouping.previewRows ? section.count : SourceGrouping.previewRows;
    final preview = section.visible > small ? section.visible : small;
    final shown = open ? (state.showingAll.contains(section.lang) || state.query.isNotEmpty ? section.ids.length : preview) : 0;
    final divider = Padding(padding: const EdgeInsets.only(left: 14), child: Container(height: 1 / 3, color: palette.separator));
    return SourcesCard(
      dividers: false,
      children: [
        Semantics(
          button: true,
          hint: open ? context.l10n.browseFoldsLanguage : context.l10n.browseOpensLanguage,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => state.flip(section.lang),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  children: [
                    AnimatedRotation(
                      turns: open ? 0.25 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: Icon(CupertinoIcons.chevron_right, size: 12, weight: 700, color: secondaryLabel(context)),
                    ),
                    const SizedBox(width: 8),
                    Text(languageName(section.lang), style: IosType.body.semibold.copyWith(color: palette.onSurface)),
                    if (picked > 0) ...[
                      const SizedBox(width: 8),
                      Text(context.l10n.browsePickedCount(picked), style: IosType.caption.semibold.copyWith(color: accent)),
                    ],
                    const Spacer(),
                    Text('${section.count}', style: IosType.subheadline.copyWith(color: secondaryLabel(context))),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (open) ...[
          for (final id in section.ids.take(shown))
            if (byId[id] case final item?) ...[divider, _row(context, ref, item)],
          if (shown < section.ids.length) ...[
            divider,
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => state.showAll(section.lang),
              child: SizedBox(
                height: 44,
                child: Center(
                  child: Text(context.l10n.browseShowMore(section.ids.length - shown), style: IosType.subheadline.semibold.copyWith(color: accent)),
                ),
              ),
            ),
          ],
        ],
      ],
    );
  }

  Widget _row(BuildContext context, WidgetRef ref, CatalogEntry item) {
    final installing = ref.watch(installQueueProvider).stateOf(item.id);
    final on = state.ticked.contains(item.id);
    return Semantics(
      button: true,
      selected: on,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: item.installed || installing.isActive ? null : () => state.toggle(item.id),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 54),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                SizedBox(
                  width: 24,
                  height: 24,
                  child: item.installed || installing is InstallDone
                      ? const Icon(CupertinoIcons.checkmark_circle_fill, size: 22, color: CupertinoColors.systemGreen)
                      : installing.isActive
                          ? const CupertinoActivityIndicator(radius: 8)
                          : SourceCheckbox(on: on),
                ),
                const SizedBox(width: 12),
                SourceIconView(name: item.name, size: 36, url: item.iconUrl),
                const SizedBox(width: 12),
                Expanded(child: pickRowText(context, item, installedSuffix: true)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A pick row's name (with its POPULAR and UNVERIFIED badges) and its detail line.
Widget pickRowText(BuildContext context, CatalogEntry item, {bool installedSuffix = false}) {
  final palette = context.palette;
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Flexible(
            child: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: IosType.body.semibold.copyWith(color: palette.onSurface)),
          ),
          if (item.popular) ...[const SizedBox(width: 6), SourceBadge(context.l10n.browseBadgePopular)],
          if (installedSuffix && item.unverified) ...[const SizedBox(width: 6), SourceBadge(context.l10n.browseBadgeUnverified)],
        ],
      ),
      const SizedBox(height: 2),
      Text(
        installedSuffix && item.installed ? '${item.detail} · ${context.l10n.browseInstalled}' : item.detail,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: IosType.caption.copyWith(color: secondaryLabel(context)),
      ),
    ],
  );
}

/// A big repository on its own page: search within it, the order chips, the pick list, and Install N at the bottom.
class SourcesRepoPage extends ConsumerStatefulWidget {
  const SourcesRepoPage({super.key, required this.title, required this.subtitle, required this.items, required this.state, required this.install});
  final String title;
  final String subtitle;
  final List<CatalogEntry> items;
  final SourcePickState state;

  /// Called with the sources to install; the sheet or page that opened this decides what else happens.
  final void Function(List<CatalogEntry> chosen) install;

  @override
  ConsumerState<SourcesRepoPage> createState() => _SourcesRepoPageState();
}

class _SourcesRepoPageState extends ConsumerState<SourcesRepoPage> {
  late final _search = TextEditingController(text: widget.state.query);

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final languages = sortedLanguages(ref.watch(enabledLanguagesProvider));
    final secondary = secondaryLabel(context);
    return CupertinoPageScaffold(
      backgroundColor: palette.background,
      navigationBar: YorinNavigationBar(backgroundColor: palette.background.withValues(alpha: 0.92), border: null),
      child: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: widget.state,
          builder: (context, _) {
            final state = widget.state;
            final chosen = [for (final e in widget.items) if (state.ticked.contains(e.id) && !e.installed) e];
            return Column(
              children: [
                Expanded(
                  child: ListView(
                    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.only(bottom: 24),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Semantics(
                              header: true,
                              child: Text(widget.title, style: IosType.largeTitle.copyWith(fontWeight: FontWeight.w800, color: palette.onSurface)),
                            ),
                            const SizedBox(height: 2),
                            Text(widget.subtitle, style: IosType.footnote.copyWith(color: secondary)),
                          ],
                        ),
                      ),
                      _searchField(context),
                      _orderChips(context, state),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                        child: SourcesPickList(items: widget.items, languages: languages, state: state),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                        child: Text(
                          context.l10n.browsePickListFooter,
                          style: IosType.footnote.copyWith(color: secondary),
                        ),
                      ),
                    ],
                  ),
                ),
                if (chosen.isNotEmpty)
                  SourcesBottomBar(
                    child: Row(
                      children: [
                        Expanded(
                          child: SourcesPrimaryButton(
                            label: context.l10n.browseInstallCount(chosen.length),
                            onPressed: () {
                              widget.install(chosen);
                              state.ticked = {};
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        SizedBox(width: 100, child: SourcesSecondaryButton(label: context.l10n.browseClearShort, onPressed: () => state.ticked = {})),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _searchField(BuildContext context) {
    final palette = context.palette;
    final secondary = secondaryLabel(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      child: Container(
        height: 42,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: ShapeDecoration(
          color: palette.onSurface.withValues(alpha: 0.08),
          shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(12)),
        ),
        child: Row(
          children: [
            Icon(CupertinoIcons.search, size: 17, color: secondary),
            const SizedBox(width: 8),
            Expanded(
              child: CupertinoTextField(
                controller: _search,
                placeholder: context.l10n.browseSearchSourcesCount(widget.items.length),
                placeholderStyle: IosType.body.copyWith(color: tertiaryLabel(context)),
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.search,
                decoration: null,
                padding: EdgeInsets.zero,
                style: IosType.body.copyWith(color: palette.onSurface),
                onChanged: (value) => widget.state.query = value,
              ),
            ),
            if (widget.state.query.isNotEmpty)
              Semantics(
                button: true,
                label: context.l10n.browseClearSearch,
                child: GestureDetector(
                  onTap: () {
                    _search.clear();
                    widget.state.query = '';
                  },
                  child: Icon(CupertinoIcons.xmark_circle_fill, size: 17, color: secondary),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _orderChips(BuildContext context, SourcePickState state) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: SizedBox(
          height: 34,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            children: [
              _chip(context, context.l10n.browseOrderPopular, state.order == SourceOrder.popular && !state.onlyNew, () => state.setOrder(SourceOrder.popular)),
              _chip(context, context.l10n.browseOrderAZ, state.order == SourceOrder.az && !state.onlyNew, () => state.setOrder(SourceOrder.az)),
              _chip(context, context.l10n.browseOrderNewest, state.order == SourceOrder.newest && !state.onlyNew, () => state.setOrder(SourceOrder.newest)),
              _chip(context, context.l10n.browseOrderNotInstalled, state.onlyNew, state.toggleOnlyNew),
            ],
          ),
        ),
      );

  Widget _chip(BuildContext context, String title, bool on, VoidCallback onTap) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Semantics(
        button: true,
        selected: on,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: ShapeDecoration(color: on ? palette.onSurface : palette.onSurface.withValues(alpha: 0.08), shape: const StadiumBorder()),
            child: Center(
              widthFactor: 1,
              child: Text(
                title,
                style: IosType.footnote.copyWith(fontWeight: on ? FontWeight.w600 : FontWeight.w500, color: on ? palette.background : palette.onSurface),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// iOS `.background(.bar)` under a sheet's or page's bottom buttons: the bar material, blurred.
class SourcesBottomBar extends StatelessWidget {
  const SourcesBottomBar({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return ClipRect(
      child: GlassBackdrop(
        solid: palette.background,
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          decoration: BoxDecoration(
            color: (context.isDark ? const Color(0xFF1C1C1E) : const Color(0xFFF9F9F9)).withValues(alpha: 0.8),
            border: Border(top: BorderSide(color: palette.separator, width: 1 / 3)),
          ),
          padding: EdgeInsets.fromLTRB(16, 10, 16, 10 + MediaQuery.paddingOf(context).bottom),
          child: child,
        ),
      ),
    );
  }
}
