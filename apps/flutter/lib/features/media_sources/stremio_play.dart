/// Play for a Movies & TV title (port of `MediaDetailModel.stremioPlay` in `App/Media/Stremio/StremioDetail.swift`):
/// the player's loader runs on the same live lookup as Where to watch (`StreamLookup`: every add-on, then every
/// plugin). Play starts as soon as a web/debrid stream is there (after a short grace for the others) instead of waiting
/// for the slowest provider. Web streams first (the remembered add-on's first, the plugins' after the add-ons'), then
/// the torrents as offers (`StreamOffers`: TorBox streams for the ones TorBox has cached, else P2P; started only when
/// one plays). `waitAll` waits for the providers still searching and gives every stream, for the player's late list.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/media_records.dart';
import '../../domain/media/media.dart' hide PluginStreamOrder, StreamProvider;
import '../media_providers/core/stremio_streams.dart';
import '../media_providers/nuvio_plugins.dart';
import '../media_providers/providers.dart';
import '../media_providers/torrent/torrent_streaming.dart' show SeasonEpisode;
import '../stremio/core/stremio_models.dart' show StremioRef;
import '../stremio/data/stremio_detail.dart';
import '../stremio/data/stremio_hub.dart';
import 'stream_jobs.dart';
import 'stream_lookup.dart';

/// Season and episode of an IMDb series id (`tt…:1:5`), for season packs; null otherwise (iOS
/// `MediaDetailModel.episode(of:)`).
SeasonEpisode? stremioEpisodeOf(StremioRef ref) {
  final parts = ref.id.split(':');
  if (ref.type != 'series' || parts.length < 3 || !parts.first.startsWith('tt')) return null;
  final season = int.tryParse(parts[parts.length - 2]);
  final number = int.tryParse(parts[parts.length - 1]);
  if (season == null || number == null || number < 1) return null;
  return (season: season, number: number);
}

/// The add-on and plugin jobs for one Stremio episode (the same as Where to watch's).
Future<List<StreamProviderJob>> stremioPlayJobs(Ref ref, StremioRef stremioRef, {required MediaRecord media}) async {
  final hub = ref.read(stremioHubProvider.notifier);
  final addons = await stremioProviderJobs(hub, stremioRef);
  NuvioPlugins? plugins;
  try {
    plugins = await ref.read(nuvioPluginsProvider.future);
  } catch (_) {
    plugins = null;
  }
  final ids = ref.read(externalIdStoreProvider);
  final parts = stremioRef.id.split(':');
  final season = stremioRef.type == 'series' && parts.length >= 3 ? int.tryParse(parts[parts.length - 2]) : null;
  final number = stremioRef.type == 'series' && parts.length >= 3 ? double.tryParse(parts.last) : null;
  return StreamJobs.stremio(
    addons: addons,
    plugins: plugins,
    type: stremioRef.type,
    pluginRequest: () async => plugins?.request(
      ids: ids,
      mediaId: media.id,
      stremioType: stremioRef.type,
      videoId: stremioRef.id,
      season: season,
      number: number ?? 1,
    ),
  );
}

/// The streams Play hands the player for [episodeUrl] of [media].
Future<List<MediaStream>> stremioPlayStreams(
  Ref ref, {
  required MediaRecord media,
  required String episodeUrl,
  required bool waitAll,
  required bool prefersRemembered,
}) async {
  final stremioRef = StremioRef.parse(episodeUrl);
  if (stremioRef == null) return const [];
  final live = await StreamLookup.shared(
    key: stremioLookupKey(media.url, stremioRef),
    jobs: () => stremioPlayJobs(ref, stremioRef, media: media),
  );
  if (waitAll) {
    await live.finished();
  } else {
    await live.firstPlayable();
  }
  final result = live.result;
  var list = PluginStreamOrder.pluginsLast(result.streams, plugins: live.pluginNames);
  if (prefersRemembered) {
    final remembered = await ref.read(stremioHubProvider.notifier).rememberedAddon(media.url);
    if (remembered != null) {
      list = [...list.where((s) => s.label == remembered), ...list.where((s) => s.label != remembered)];
    }
  }
  if (result.torrents.isEmpty) return list;
  final offers = await ref.read(streamOffersProvider.future);
  return [...list, ...await offers.offers(result.torrents, episode: stremioEpisodeOf(stremioRef))];
}
