import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../data/db/novel_records.dart';
import '../../data/db/providers.dart';
import '../../data/db/repositories/novel_repository.dart';
import '../js/js_sources_provider.dart';
import '../runtime/json_file_store.dart';
import '../runtime/runtime_providers.dart';
import 'novel_js_context.dart';
import 'novel_repo.dart';
import 'novel_source_manager.dart';
import 'novel_storage.dart';
import 'novel_transport.dart';

/// The `novel_source_repo` table through F2's [NovelRepository].
class DatabaseNovelRepoStore implements NovelRepoStore {
  DatabaseNovelRepoStore(this._repository);

  final NovelRepository _repository;

  @override
  Future<List<NovelSourceRepoRecord>> novelSourceRepos() async => _repository.sourceRepos();

  @override
  Future<void> saveNovelSourceRepo(NovelSourceRepoRecord repo) async => _repository.saveSourceRepo(repo);

  @override
  Future<void> removeNovelSourceRepo(String url) async => _repository.removeSourceRepo(url);
}

/// The repository store; tests override it with [InMemoryNovelRepoStore].
final novelRepoStoreProvider = Provider<NovelRepoStore>(
  (ref) => DatabaseNovelRepoStore(ref.watch(novelRepositoryProvider)),
);

/// The bundled novel runtime scripts, checked against `SHA256SUMS`.
final novelScriptsProvider = FutureProvider<NovelScripts>((ref) => NovelRuntimeAssets.load());

/// Requests of novel plugins: a guarded client on the shared cookies, with the WebView hand-off.
final novelTransportProvider = FutureProvider<NovelHttpTransport>((ref) async {
  final clients = await ref.watch(sourceHttpClientsProvider.future);
  return ClientNovelTransport(clients.client(guarded: true));
});

/// Browser mode for a plugin's requests (MangaKit `NovelBrowserTransport`). Null until the app's in-app browser
/// provides it; then every plugin's requests go through it.
final novelBrowserTransportProvider = Provider<NovelHttpTransport Function(String pluginId)?>((ref) => null);

/// The plugins' key-value storage: `<app support>/novel-plugin-storage.json`.
final novelPluginStorageProvider = FutureProvider<NovelPluginStorage>((ref) async {
  final root = await ref.watch(jsStorageDirectoryProvider.future);
  return FileNovelPluginStorage(JsonFileStore(File(p.join(root.path, 'novel-plugin-storage.json'))));
});

/// The novel sources: plugins in `<app support>/novel-plugins/<sourceId>/`.
final novelSourceManagerProvider = FutureProvider<NovelSourceManager>((ref) async {
  final root = await ref.watch(jsStorageDirectoryProvider.future);
  final manager = NovelSourceManager(
    store: ref.watch(novelRepoStoreProvider),
    plugins: NovelPluginStore(Directory(p.join(root.path, 'novel-plugins'))),
    engines: ref.watch(jsEnginesProvider),
    scripts: await ref.watch(novelScriptsProvider.future),
    transport: await ref.watch(novelTransportProvider.future),
    storage: await ref.watch(novelPluginStorageProvider.future),
    pluginTransport: ref.watch(novelBrowserTransportProvider),
    log: (level, message) => debugPrint('[$level] $message'),
  );
  ref.onDispose(manager.dispose);
  return manager;
});

/// Installed plugins (valid ones), refreshed after every install and uninstall.
final installedNovelPluginsProvider = StreamProvider<List<InstalledNovelPlugin>>((ref) async* {
  final manager = await ref.watch(novelSourceManagerProvider.future);
  yield manager.installed().valid;
  await for (final _ in manager.changes) {
    yield manager.installed().valid;
  }
});
