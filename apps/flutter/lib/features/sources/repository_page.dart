/// One repository (iOS `RepositoryPage`): its logo, link and kinds, Install all in your languages and Update, a kind
/// filter, what is installed and what is not, and Remove repository. Opened from Get more, Browse › Sources and
/// Settings › Sources.
library;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design/theme.dart';
import '../../design/tokens.dart';
import '../../design/widgets/ios_type.dart';
import '../../design/widgets/palette_extras.dart';
import '../../design/widgets/yorin_nav_bar.dart';
import '../browse/browse_prefs.dart';
import '../browse/source_sections.dart' show languageName;
import 'install_queue.dart';
import 'repositories.dart';
import 'repository_siblings.dart';
import 'source_sheet.dart' show showInstalledSourceSheet;
import 'source_widgets.dart';
import 'sources_catalog.dart';
import 'sources_languages_sheet.dart';
import 'sources_logic.dart';
import 'sources_settings_screen.dart' show sourcesTabTint;
import '../../design/widgets/yorin_alert.dart';
import '../../l10n/l10n.dart';

class RepositoryPage extends ConsumerStatefulWidget {
  const RepositoryPage({super.key, required this.url, this.tab});
  final String url;

  /// The kind the page opens filtered to (the mode Browse was in, or the Settings section); null lists every kind.
  final SourcesTab? tab;

  @override
  ConsumerState<RepositoryPage> createState() => _RepositoryPageState();
}

/// The kind filter's "All" choice ([SourcesTab] has none).
enum _All { all }

class _RepositoryPageState extends ConsumerState<RepositoryPage> {
  late SourcesTab? _filter = widget.tab;

  String get _link => widget.url.replaceFirst('https://', '').replaceFirst('http://', '');

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    // Native RepositoryPage: the repository and its items are matched by `SourcesPageModel.key`.
    final key = SourcesLogic.repositoryKey(widget.url);
    final repo = ref.watch(repoItemsProvider).where((r) => SourcesLogic.repositoryKey(r.url) == key).firstOrNull;
    final items = [
      for (final e in ref.watch(catalogProvider))
        if (SourcesLogic.repositoryKey(e.repository) == key) e,
    ];
    final installedList = ref.watch(installedExtensionsProvider);
    final installedVersions = {for (final e in installedList) e.id: e.version};
    final installedById = {for (final e in installedList) e.id: e};
    final languages = ref.watch(enabledLanguagesProvider);
    final kinds = SourcesLogic.kinds(items);
    // A kind the repository does not have falls back to All.
    final active = kinds.any((k) => k.$1 == _filter) ? _filter : null;
    final lists = SourcesLogic.lists(items, tab: active, languages: languages);
    final queue = ref.watch(installQueueProvider);
    final notifier = ref.read(installQueueProvider.notifier);
    final name = repo?.name ?? (Uri.tryParse(widget.url) == null ? widget.url : repositoryLabel(Uri.parse(widget.url)));
    final secondary = secondaryLabel(context);
    Widget card(List<Widget> rows) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SourcesCard(
            dividers: false,
            children: [
              for (var i = 0; i < rows.length; i++) ...[if (i > 0) const SourcesDivider(), rows[i]],
            ],
          ),
        );
    return CupertinoPageScaffold(
      backgroundColor: palette.background,
      navigationBar: YorinNavigationBar(backgroundColor: palette.background.withValues(alpha: 0.92), border: null),
      child: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            SliverList.list(
              children: [
                _header(context, name, kinds, repo),
                _actions(context, lists, languages, notifier),
                if (kinds.length > 1)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                    child: CupertinoSlidingSegmentedControl<Object>(
                      groupValue: active ?? _All.all,
                      onValueChanged: (value) => setState(() => _filter = value is SourcesTab ? value : null),
                      children: {_All.all: Text(context.l10n.browseAllCount(items.length)), for (final (tab, count) in kinds) tab: Text('${tab.title} $count')},
                    ),
                  ),
                if (lists.installed.isNotEmpty) ...[
                  SourcesSectionLabel(context.l10n.browseInstalledHeader(lists.installed.length)),
                  card([
                    for (final e in lists.installed)
                      _row(
                        context,
                        e,
                        // iOS `onTapGesture { detail = current }`: the source's sheet.
                        onTap: installedById[e.id] == null ? null : () => showInstalledSourceSheet(context, installedById[e.id]!),
                        subtitle: SourcesLogic.versionLine(e, installedVersion: installedVersions[e.id]),
                        trailing: e.hasUpdate
                            ? SourceGetControl(state: queue.stateOf(e.id), title: context.l10n.browseActionUpdate, onPressed: () => notifier.enqueue([e]))
                            : Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(CupertinoIcons.checkmark, size: 13, weight: 700, color: secondary),
                                  const SizedBox(width: 4),
                                  Text(context.l10n.browseInstalled, style: IosType.footnote.semibold.copyWith(color: secondary)),
                                ],
                              ),
                      ),
                  ]),
                ],
                if (lists.notInstalled.isNotEmpty) ...[
                  SourcesSectionLabel(context.l10n.browseNotInstalledHeader(lists.notInstalled.length)),
                  card([
                    for (final e in lists.notInstalled)
                      _row(
                          context,
                          e,
                          dimmed: true,
                          subtitle: '${languageName(e.lang)}${e.nsfw ? ' · 18+' : ''}${e.unverified ? ' · ${context.l10n.browseUnverified}' : ''}',
                          warn: e.unverified,
                          trailing: SourceGetControl(
                            state: queue.stateOf(e.id),
                            onPressed: () => e.unverified ? _confirmUnverified([e]) : notifier.enqueue([e]),
                          ),
                        ),
                  ]),
                ] else if (items.isEmpty && repo != null)
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(context.l10n.browseRepoNoSourcesYet, style: IosType.subheadline.copyWith(color: secondary)),
                  ),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => showSourcesLanguagesSheet(context),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                    child: Text(
                      context.l10n.browseOnlyYourLanguages,
                      style: IosType.footnote.copyWith(color: secondary),
                    ),
                  ),
                ),
                // iOS `removeSection` is always there; without a stored repository the confirmation does nothing.
                _remove(context, name, repo),
                SizedBox(height: MediaQuery.paddingOf(context).bottom + 32),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context, String name, List<(SourcesTab, int)> kinds, RepoItem? repo) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: Column(
        children: [
          SourceIconView(name: name, size: 64),
          const SizedBox(height: 6),
          Text(
            name,
            textAlign: TextAlign.center,
            style: IosType.title2.copyWith(fontWeight: FontWeight.w800, color: palette.onSurface),
          ),
          const SizedBox(height: 6),
          Text(
            _link,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: IosType.footnote.copyWith(color: secondaryLabel(context)),
          ),
          if (kinds.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              alignment: WrapAlignment.center,
              children: [
                for (final (tab, count) in kinds)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: ShapeDecoration(color: _kindTint(context, tab).withValues(alpha: 0.16), shape: const StadiumBorder()),
                    child: Text(
                      '${tab.title.toUpperCase()} $count',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 0.4, color: _kindText(context, tab)),
                    ),
                  ),
              ],
            ),
          ],
          if (repo?.signed == false) ...[
            const SizedBox(height: 6),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(CupertinoIcons.exclamationmark_triangle_fill, size: 12, color: CupertinoColors.systemOrange),
                const SizedBox(width: 4),
                Text(context.l10n.browseUnverifiedRepository, style: IosType.caption.semibold.copyWith(color: CupertinoColors.systemOrange)),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static Color _kindTint(BuildContext context, SourcesTab tab) => switch (tab) {
        SourcesTab.manga => context.palette.primary,
        SourcesTab.anime || SourcesTab.moviesTV => sourcesTabTint(context, tab),
        SourcesTab.novels => context.isDark ? YorinColors.novelsAccent : YorinColors.novelsAccentTextLight,
      };

  static Color _kindText(BuildContext context, SourcesTab tab) =>
      tab == SourcesTab.manga ? context.palette.readableAccent(context.palette.background) : _kindTint(context, tab);

  Widget _actions(BuildContext context, RepoLists lists, Set<String> languages, InstallQueueNotifier notifier) {
    final missing = lists.notInstalled;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: SourcesPrimaryButton(
              label: SourcesLogic.installAllTitle(missing.length, languages),
              onPressed: missing.isEmpty ? null : () => missing.any((e) => e.unverified) ? _confirmUnverified(missing) : notifier.enqueue(missing),
            ),
          ),
          if (lists.updates.isNotEmpty) ...[
            const SizedBox(width: 10),
            IntrinsicWidth(
              child: SourcesSecondaryButton(label: context.l10n.browseUpdateCount(lists.updates.length), onPressed: () => notifier.enqueue(lists.updates)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context,
    CatalogEntry e, {
    required String subtitle,
    required Widget trailing,
    bool dimmed = false,
    bool warn = false,
    VoidCallback? onTap,
  }) {
    final palette = context.palette;
    final icon = SourceIconView(name: e.name, size: 40, url: e.iconUrl);
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          children: [
            dimmed ? Opacity(opacity: 0.9, child: icon) : icon,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    e.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: IosType.body.semibold.copyWith(color: palette.onSurface),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: IosType.caption.copyWith(color: warn ? CupertinoColors.systemOrange : secondaryLabel(context)),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            trailing,
          ],
        ),
      ),
    );
    return onTap == null ? row : GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: row);
  }

  Widget _remove(BuildContext context, String name, RepoItem? repo) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Semantics(
              button: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _confirmRemoval(name, repo),
                child: SourcesCard(
                  child: SizedBox(
                    height: 50,
                    child: Center(
                      child: Text(context.l10n.browseRemoveRepository, style: IosType.body.semibold.copyWith(color: CupertinoColors.systemRed)),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(context.l10n.browseInstalledStay, style: IosType.footnote.copyWith(color: palette.secondaryText)),
        ],
      ),
    );
  }

  /// iOS `confirmationDialog("Remove <name>?")`.
  Future<void> _confirmRemoval(String name, RepoItem? repo) async {
    final remove = await showCupertinoModalPopup<bool>(
      context: context,
      builder: (sheet) => CupertinoActionSheet(
        title: Text(context.l10n.browseRemoveNameQuestion(name)),
        message: Text(context.l10n.browseInstalledStay),
        actions: [
          CupertinoActionSheetAction(isDestructiveAction: true, onPressed: () => Navigator.of(sheet).pop(true), child: Text(context.l10n.browseRemoveRepository)),
        ],
        cancelButton: CupertinoActionSheetAction(onPressed: () => Navigator.of(sheet).pop(false), child: Text(context.l10n.commonCancel)),
      ),
    );
    if (remove != true || !mounted || repo == null) return;
    final navigator = Navigator.of(context);
    await ref.read(sourceRepositoriesProvider).remove(repo);
    if (navigator.canPop()) navigator.pop();
  }

  /// iOS "Install unverified sources?".
  Future<void> _confirmUnverified(List<CatalogEntry> entries) async {
    final install = await showCupertinoDialog<bool>(
      context: context,
      builder: (dialog) => YorinAlertDialog(
        title: Text(context.l10n.browseInstallUnverifiedSources),
        content: Text(context.l10n.browseInstallUnverifiedSourcesMessage),
        // SwiftUI puts the `.cancel` button first (left) in a two-button alert.
        actions: [
          CupertinoDialogAction(isDefaultAction: true, onPressed: () => Navigator.of(dialog).pop(false), child: Text(dialog.l10n.commonCancel)),
          CupertinoDialogAction(onPressed: () => Navigator.of(dialog).pop(true), child: Text(dialog.l10n.browseInstall)),
        ],
      ),
    );
    if (install == true) ref.read(installQueueProvider.notifier).enqueue(entries);
  }
}
