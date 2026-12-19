import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yorin_extensions/yorin_extensions.dart';

import '../../data/settings/setting_keys.dart';
import '../../data/settings/setting_value.dart' show SettingKind;
import '../../data/settings/settings_providers.dart' show boolSettingProvider;
import '../manga_source.dart';
import 'local_runtime.dart';
import 'mihon_cover_routing.dart';
import 'mihon_models.dart';
import 'mihon_source.dart';

/// Whether Mihon extensions can run here: Android, and iOS builds that link the extension runtime (iOS
/// `hub.isInBuild`; local_runtime.dart).
final mihonSupportedProvider = Provider<bool>((ref) => ref.watch(localRuntimeInfoProvider).hasVM);

/// "Run extensions on this iPhone/device" (iOS `LocalExtensionsHub.Keys.enabled`, `manga.localExtensions.enabled`).
/// iOS keeps it off until it's turned on; Android has always run its extensions, so there it's on until turned off.
const _localExtensionsOffByDefault = BoolKey('manga.localExtensions.enabled', SettingKind.bool, false, synced: false);
const _localExtensionsOnByDefault = BoolKey('manga.localExtensions.enabled', SettingKind.bool, true, synced: false);

/// The setting behind the switch on this platform.
BoolKey get localExtensionsEnabledKey =>
    defaultTargetPlatform == TargetPlatform.android ? _localExtensionsOnByDefault : _localExtensionsOffByDefault;

/// The stored switch (iOS `hub.enabled`), shown even where the runtime is not in the build.
final localExtensionsEnabledProvider = Provider<bool>((ref) => ref.watch(boolSettingProvider(localExtensionsEnabledKey)));

/// Whether extensions run here now: in the build and turned on (iOS `guard enabled, isInBuild`).
final mihonEnabledProvider = Provider<bool>((ref) => ref.watch(mihonSupportedProvider) && ref.watch(localExtensionsEnabledProvider));

/// The extension host (the `yorin_extensions` plugin). Tests override it.
final extensionHostProvider = Provider<ExtensionHost>((ref) => MethodChannelExtensionHost());

/// The sources of the installed extensions, as the host lists them; empty where extensions don't run.
final mihonSourceInfosProvider = FutureProvider<List<MihonSourceInfo>>((ref) async {
  if (!ref.watch(mihonEnabledProvider)) return const [];
  // Native `reconcileInstalled`: after the runtime starts, the host's list wins. Watched here, not invalidated by the
  // runtime's notifier, which this provider depends on (through [mihonEnabledProvider]).
  ref.watch(localRuntimeInfoProvider.select((info) => info.started));
  final host = ref.watch(extensionHostProvider);
  try {
    return mihonObjects(await host.result('sources')).map(MihonSourceInfo.fromJson).toList();
  } on ExtensionHostException catch (e) {
    if (e.isUnsupported) return const [];
    rethrow;
  }
});

/// The extensions' `memo` state, kept across rebuilds of [mihonSourcesProvider].
final mihonMemosProvider = Provider<MihonMemos>((ref) => MihonMemos());

/// Every manga source of every installed Mihon extension; empty until they have loaded and off Android. Registered in
/// `sourceFamiliesProvider`.
final mihonSourcesProvider = Provider<List<MangaSource>>((ref) {
  final infos = ref.watch(mihonSourceInfosProvider).value ?? const [];
  final host = ref.watch(extensionHostProvider);
  final memos = ref.watch(mihonMemosProvider);
  final sources = [
    for (final info in infos)
      if (!info.isAnime) MihonSource(info, host, memos: memos),
  ];
  MihonCoverRouting.shared.set(sources);
  return sources;
});

/// Installing and removing extensions; each change reloads [mihonSourceInfosProvider].
final mihonExtensionsProvider = Provider<MihonExtensions>(
  (ref) => MihonExtensions(
    ref.watch(extensionHostProvider),
    onChanged: () => ref.invalidate(mihonSourceInfosProvider),
    // iOS `hub.unsupported`: a refused install marks the extension "Not supported on iPhone yet"; a good one clears it.
    onInstallResult: (pkg, refusal) => setLocalUnsupported(ref, pkg, refusal),
  ),
);

class MihonExtensions {
  MihonExtensions(this.host, {required this.onChanged, this.onInstallResult});

  final ExtensionHost host;
  final void Function() onChanged;

  /// After an install of a known package: null when it installed, else why the host can't run it here.
  final Future<void> Function(String pkg, String? refusal)? onInstallResult;

  /// The repository at [url] (`repo.json`, `index.min.json` or a store index). On iOS the host answers from its last
  /// listing while the runtime is stopped; [fresh] starts it and fetches the index again (iOS
  /// `LocalExtensionsHub.refresh`).
  Future<MihonRepository> repository(String url, {bool fresh = false}) async =>
      MihonRepository.fromJson(mihonObject(await host.result('repo', {'url': url, if (fresh) 'fresh': true})));

  Future<List<MihonInstalledExtension>> installed() async =>
      mihonObjects(await host.result('installed')).map(MihonInstalledExtension.fromJson).toList();

  /// Installs [extension] from [repository], trusting the repository's signing key.
  Future<MihonInstalledExtension> install(
    MihonAvailableExtension extension, {
    required MihonRepository repository,
    Set<String> trustedExtensions = const {},
  }) =>
      installApk(
        apkUrl: extension.apkUrl,
        pkgName: extension.pkg,
        signingKeys: [?repository.signingKey],
        trustedExtensions: trustedExtensions,
      );

  /// Installs the APK at [apkUrl] (or the local file [path]). It loads only when signed by one of [signingKeys] or
  /// trusted as `pkg:versionCode:signature` in [trustedExtensions]; refusals throw the host's reason code
  /// (`unsigned`, `untrusted`, `unsupportedLibVersion`, …).
  Future<MihonInstalledExtension> installApk({
    String? apkUrl,
    String? path,
    String? pkgName,
    List<String> signingKeys = const [],
    Set<String> trustedExtensions = const {},
  }) async {
    final Object? result;
    try {
      result = await host.result('install', {
        'apkUrl': ?apkUrl,
        'path': ?path,
        'pkgName': ?pkgName,
        'signingKeys': signingKeys,
        'trustedExtensions': trustedExtensions.toList(),
      });
    } on ExtensionHostException catch (e) {
      if (pkgName != null && localUnsupportedCodes.contains(e.code)) await onInstallResult?.call(pkgName, e.message);
      rethrow;
    }
    if (pkgName != null) await onInstallResult?.call(pkgName, null);
    onChanged();
    return MihonInstalledExtension.fromJson(mihonObject(result));
  }

  Future<void> uninstall(String pkgName) async {
    await host.result('uninstall', {'pkgName': pkgName});
    onChanged();
  }
}
