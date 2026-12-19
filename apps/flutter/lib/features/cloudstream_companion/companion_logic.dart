/// The CloudStream add-on's pure rules (ports of `CloudStreamLinks.kt`, `CloudStreamAddonSync.kt` and
/// `CloudStreamUrls.kt` in apps/android/app/src/main/java/mihon/feature/media/cloudstream, docs/cloudstream-companion.md).
/// No Flutter imports: the hub fetches and stores, these decide.
library;

import 'dart:convert';

import '../../sources/runtime/yorin_server/yorin_server_client.dart' show YorinServerRepo;

/// What a link read as a CloudStream repository says about itself.
class CloudStreamRepoInfo {
  const CloudStreamRepoInfo({required this.url, required this.name, required this.extensions});
  final String url;
  final String name;
  final int extensions;
}

/// Telling CloudStream repositories (`.cs3` extensions) from SkyStream ones, which share the `repo.json` shape. Pure:
/// the caller fetches.
abstract final class CloudStreamLinks {
  static const _scheme = 'cloudstreamrepo:';
  static const _maxLists = 10;

  static bool isCloudStreamLink(String link) => link.trim().toLowerCase().startsWith(_scheme);

  static Uri? _httpUri(String text) {
    final uri = Uri.tryParse(text);
    if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https') || uri.host.isEmpty) return null;
    return uri;
  }

  /// `cloudstreamrepo://host/path` is the https address of the repository file; an http(s) link stays.
  static String? httpUrl(String link) {
    final text = link.trim();
    if (!isCloudStreamLink(text)) return _httpUri(text) == null ? null : text;
    var rest = text.substring(_scheme.length);
    while (rest.startsWith('/')) {
      rest = rest.substring(1);
    }
    final url = 'https://$rest';
    return rest.isNotEmpty && _httpUri(url) != null ? url : null;
  }

  static bool _pathEndsWith(String url, String suffix) {
    var path = url;
    final query = path.indexOf('?');
    if (query >= 0) path = path.substring(0, query);
    final fragment = path.indexOf('#');
    if (fragment >= 0) path = path.substring(0, fragment);
    return path.toLowerCase().endsWith(suffix);
  }

  /// A plugin list entry made for CloudStream: a `.cs3` file, or CloudStream's own keys.
  static bool isCloudStreamEntry(Map<String, Object?> entry) {
    final url = entry['url'];
    return (url is String && _pathEndsWith(url, '.cs3')) || entry.containsKey('internalName');
  }

  /// Whether a plugin list (`plugins.json`) holds CloudStream extensions.
  static bool isCloudStreamList(String body) => _entries(body)?.any(isCloudStreamEntry) ?? false;

  static List<Map<String, Object?>>? _entries(String body) {
    final parsed = _parse(body);
    if (parsed is! List) return null;
    return [for (final e in parsed) if (e is Map) e.cast<String, Object?>()];
  }

  static Object? _parse(String body) {
    try {
      return jsonDecode(body);
    } on FormatException {
      return null;
    }
  }

  /// The plugin list URLs of a `repo.json`, resolved against [url].
  static List<String> pluginLists(String url, String body) {
    final root = _parse(body);
    if (root is! Map) return const [];
    final lists = root['pluginLists'];
    if (lists is! List) return const [];
    final base = _httpUri(url);
    final resolved = <String>[];
    for (final item in lists) {
      if (item is! String) continue;
      final text = item.trim();
      final target = base != null ? _resolve(base, text) : _httpUri(text)?.toString();
      if (target != null) resolved.add(target);
    }
    return resolved.take(_maxLists).toList();
  }

  static String? _resolve(Uri base, String reference) {
    final uri = Uri.tryParse(reference);
    if (uri == null) return null;
    final resolved = base.resolveUri(uri);
    return resolved.scheme == 'http' || resolved.scheme == 'https' ? resolved.toString() : null;
  }

  /// Reads a repository the link points at with [fetch] (null for a file that can't be read): the repository when it
  /// lists `.cs3` extensions, null when it is something else (a Nuvio or SkyStream repository, or no repository).
  static Future<CloudStreamRepoInfo?> read(String link, Future<String?> Function(String url) fetch) async {
    final url = httpUrl(link);
    if (url == null) return null;
    final body = await fetch(url);
    if (body == null) return null;
    final root = _parse(body);
    if (root is List) {
      final list = (_entries(body) ?? const []).where(isCloudStreamEntry).toList();
      return list.isEmpty ? null : CloudStreamRepoInfo(url: url, name: _hostOf(url), extensions: list.length);
    }
    if (root is! Map) return null;
    final lists = pluginLists(url, body);
    if (lists.isEmpty) return null;
    var count = 0;
    for (final list in lists) {
      final text = await fetch(list);
      if (text == null) continue;
      count += (_entries(text) ?? const []).where(isCloudStreamEntry).length;
    }
    if (count == 0) return null;
    final declared = root['name'];
    final name = declared is String && declared.trim().isNotEmpty ? declared : _hostOf(url);
    return CloudStreamRepoInfo(url: url, name: name, extensions: count);
  }

  static String _hostOf(String url) {
    final host = Uri.tryParse(url)?.host;
    return host == null || host.isEmpty ? url : host;
  }
}

/// One installed extension that loaded, served as a Stremio add-on (`GET addons`).
class CompanionAddon {
  const CompanionAddon({required this.internalName, required this.name, required this.manifestUrl});
  final String internalName;
  final String name;
  final String manifestUrl;
}

/// The add-ons Yorin keeps for the add-on's extensions. A managed add-on's row key is `cloudstream-addon://<name>`:
/// stable while the add-on's port and token change on every start, and the marker that it can't be edited by hand.
abstract final class CloudStreamAddonSync {
  static const scheme = 'cloudstream-addon://';

  static String key(String internalName) => '$scheme$internalName';

  static bool isManaged(String key) => key.startsWith(scheme);

  static String internalName(String key) => key.substring(scheme.length);

  /// [add] are new, [keep] are already there (their manifests are read again), [remove] are managed keys that are gone.
  static ({List<CompanionAddon> add, List<CompanionAddon> keep, List<String> remove}) plan(
    List<CompanionAddon> companion,
    Iterable<String> existing,
  ) {
    final byKey = <String, CompanionAddon>{};
    for (final addon in companion) {
      byKey.putIfAbsent(key(addon.internalName), () => addon);
    }
    final managed = existing.where(isManaged).toSet();
    return (
      add: [for (final e in byKey.entries) if (!managed.contains(e.key)) e.value],
      keep: [for (final e in byKey.entries) if (managed.contains(e.key)) e.value],
      remove: [for (final k in managed) if (!byKey.containsKey(k)) k]..sort(),
    );
  }

  /// Extensions installed here that the add-on has in its list but not installed (its data was wiped by an
  /// uninstall, a restore on another phone): `(repoUrl, internalName)`, to install again. Yorin is where extensions
  /// are installed and removed, so its list is the one to follow.
  static List<(String, String)> toReinstall(List<YorinServerRepo> saved, List<YorinServerRepo> remote) {
    final remoteByUrl = {for (final r in remote) r.url: r};
    final result = <(String, String)>[];
    for (final repo in saved) {
      final there = remoteByUrl[repo.url];
      if (there == null) continue;
      final byName = {for (final e in there.extensions) e.internalName: e};
      for (final e in repo.extensions) {
        if (e.isInstalled && byName[e.internalName]?.isInstalled == false) result.add((repo.url, e.internalName));
      }
    }
    return result;
  }
}

/// The current manifest address of each managed add-on key; the add-on's port and token change every start.
class CloudStreamUrls {
  Map<String, String> _urls = const {};

  String? get(String key) => _urls[key];

  void set(Map<String, String> urls) => _urls = urls;
}

/// `CloudStream add-on not installed` and the install sheet's readiness: how many extensions can't run.
int pausedExtensions({required bool installed, required bool connected, required List<YorinServerRepo> repos}) =>
    installed && connected ? 0 : repos.fold(0, (sum, r) => sum + r.extensions.where((e) => e.isInstalled).length);
