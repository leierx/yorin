/// What Browse › Sources and Settings › Sources decide without a screen (iOS `SourcesLogic`): which extensions go in
/// Get more, how a repository's extensions split into lists, and the words of the buttons.
library;

import '../browse/source_sections.dart';
import 'sources_catalog.dart';
import '../../l10n/l10n.dart';

/// One Get more card: a repository and the extensions of the tab it still offers.
class GetMoreCard {
  const GetMoreCard({required this.url, required this.name, required this.ids, required this.languages});
  final String url;
  final String name;

  /// Every extension of the card, A to Z.
  final List<String> ids;

  /// Language codes, sorted.
  final List<String> languages;
}

class RepoProgress {
  const RepoProgress({this.installed = 0, this.total = 0, this.updates = 0});
  final int installed;
  final int total;
  final int updates;
  double get fraction => total == 0 ? 0 : installed / total;
}

/// A repository page's lists for a tab.
class RepoLists {
  const RepoLists({this.installed = const [], this.notInstalled = const [], this.updates = const []});
  final List<CatalogEntry> installed;
  final List<CatalogEntry> notInstalled;
  final List<CatalogEntry> updates;
}

abstract final class SourcesLogic {
  /// The same address written two ways is one repo (native `SourcesPageModel.key`): trimmed, lower case, no trailing
  /// slashes, http as https.
  static String repositoryKey(String url) {
    var value = url.trim().toLowerCase();
    while (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    return value.replaceAll('http://', 'https://');
  }

  /// `multi`, `all` and an empty code are all `all`; the rest compare without case.
  static String languageKey(String code) {
    final lowered = code.toLowerCase();
    return lowered.isEmpty || lowered == 'multi' ? 'all' : lowered;
  }

  /// Whether a source in [lang] is for one of the user's [languages]. No languages chosen means no filter.
  static bool isInLanguages(String lang, Set<String> languages) {
    if (languages.isEmpty) return true;
    return languages.map(languageKey).contains(languageKey(lang));
  }

  static int _byName(CatalogEntry a, CatalogEntry b) => a.name.toLowerCase().compareTo(b.name.toLowerCase());

  /// Get more: for the tab, a card per repository that still has extensions to install in the user's languages, in
  /// the order of [repos] (then any unlisted repository by address). Extensions this build cannot run, installed
  /// ones and names that miss [query] are left out.
  static List<GetMoreCard> getMore(
    List<CatalogEntry> entries, {
    required List<RepoItem> repos,
    required SourcesTab tab,
    required Set<String> languages,
    String query = '',
  }) {
    final text = query.trim().toLowerCase();
    final offered = entries.where(
      (e) =>
          !e.installed &&
          e.runnable &&
          e.tabs.contains(tab) &&
          isInLanguages(e.lang, languages) &&
          (text.isEmpty || e.name.toLowerCase().contains(text)),
    );
    final byRepo = <String, List<CatalogEntry>>{};
    for (final entry in offered) {
      byRepo.putIfAbsent(entry.repository, () => []).add(entry);
    }
    final cards = <GetMoreCard>[];
    final used = <String>{};
    void card(String url, String name) {
      final items = byRepo[url];
      if (!used.add(url) || items == null || items.isEmpty) return;
      final sorted = [...items]..sort(_byName);
      final codes = sortedLanguages({for (final e in sorted) languageKey(e.lang)});
      cards.add(GetMoreCard(url: url, name: name, ids: [for (final e in sorted) e.id], languages: codes));
    }

    for (final repo in repos) {
      card(repo.url, repo.name);
    }
    for (final url in byRepo.keys.where((k) => !used.contains(k)).toList()..sort()) {
      card(url, Uri.tryParse(url)?.host ?? url);
    }
    return cards;
  }

  /// "12 not installed · English, Japanese".
  static String cardLine(int count, List<String> languages) {
    final names = languages.map(languageName).join(', ');
    return names.isEmpty ? currentL10n().browseNotInstalledCount(count) : currentL10n().browseNotInstalledCountLanguages(count, names);
  }

  /// The first card shows its first three extensions; "Show all N" opens the repository page.
  static const cardPreview = 3;

  static RepoProgress progress(List<CatalogEntry> items, {SourcesTab? tab}) {
    var installed = 0;
    var total = 0;
    var updates = 0;
    for (final item in items) {
      if (tab != null && !item.tabs.contains(tab)) continue;
      total++;
      if (item.installed) {
        installed++;
        if (item.hasUpdate) updates++;
      }
    }
    return RepoProgress(installed: installed, total: total, updates: updates);
  }

  /// "18 of 41 installed".
  static String installedLine(RepoProgress progress) => currentL10n().browseInstalledOf(progress.installed, progress.total);

  static String updatesLine(int count) => currentL10n().browseUpdatesCount(count);

  /// The repository page's lists for a tab (all tabs when null): installed extensions (all languages, so no update is
  /// out of reach), updates first, and the not installed ones in the user's languages this build can run.
  static RepoLists lists(List<CatalogEntry> items, {SourcesTab? tab, required Set<String> languages}) {
    final ofKind = [for (final i in items) if (tab == null || i.tabs.contains(tab)) i];
    final installed = ofKind.where((i) => i.installed).toList()
      ..sort((a, b) => a.hasUpdate != b.hasUpdate ? (a.hasUpdate ? -1 : 1) : _byName(a, b));
    final missing = ofKind.where((i) => !i.installed && i.runnable && isInLanguages(i.lang, languages)).toList()..sort(_byName);
    return RepoLists(installed: installed, notInstalled: missing, updates: installed.where((i) => i.hasUpdate).toList());
  }

  /// The kinds a repository's extensions are, with how many of each, in the chips' order (iOS `SourcesLogic.kinds`).
  static List<(SourcesTab, int)> kinds(List<CatalogEntry> items) => [
        for (final tab in SourcesTab.values)
          if (items.where((i) => i.tabs.contains(tab)).length case final count when count > 0) (tab, count),
      ];

  /// "English", or "English · v1.4.2 → v1.4.3" when the repository has a newer version (iOS
  /// `RepositoryPage.versionLine`): [installedVersion] as the installed list shows it ([InstalledExtensionItem.version]:
  /// raw for JS packages, "v…" for the others), then the last part of the entry's detail.
  static String versionLine(CatalogEntry item, {String? installedVersion}) {
    final language = languageName(item.lang);
    final newer = item.detail.split(' · ').last;
    if (!item.hasUpdate || installedVersion == null || newer == language) return language;
    return '$language · $installedVersion → $newer';
  }

  /// "Install all English (12)"; with several languages, "Install all in your languages (12)".
  static String installAllTitle(int count, Set<String> languages) {
    final keys = languages.map(languageKey).toSet();
    if (keys.length == 1) return currentL10n().browseInstallAllLanguage(languageName(keys.first), count);
    return currentL10n().browseInstallAllInLanguages(count);
  }

  /// "5 sources", "1 add-on". [noun] is one of source, add-on, plugin, catalog or provider (localized); any other is
  /// pluralised the English way.
  static String count(int number, String noun) {
    final l10n = currentL10n();
    return switch (noun) {
      'source' => l10n.browseCountSources(number),
      'add-on' => l10n.browseCountAddOns(number),
      'plugin' => l10n.browseCountPlugins(number),
      'catalog' => l10n.browseProvidesCatalogs(number),
      'provider' => l10n.browseCountProviders(number),
      _ => '$number $noun${number == 1 ? '' : 's'}',
    };
  }

  /// "5 sources and 2 add-ons": the parts that are not zero, joined; null when all are zero.
  static String? summary(List<(int, String)> parts) {
    final named = [for (final (n, noun) in parts) if (n > 0) count(n, noun)];
    return switch (named.length) {
      0 => null,
      1 => named.first,
      _ => currentL10n().browseListPair(named.sublist(0, named.length - 1).join(', '), named.last),
    };
  }
}
