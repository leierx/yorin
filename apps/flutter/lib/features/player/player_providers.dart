import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../player/media_kit_engine.dart';
import '../../player/player_engine.dart';
import '../../player/player_model.dart';
import '../media_providers/player_offers_live.dart';

/// Makes the engine for one player screen; the screen disposes it. Tests override this with a fake.
final playerEngineFactoryProvider = Provider<PlayerEngine Function()>((ref) => MediaKitEngine.new);

/// What the player model reads from outside (HTTP, mirror health, AniSkip, OpenSubtitles). Override
/// `onlineSubtitleSearch` to merge Stremio add-on subtitles; tests override the whole object.
final playerDepsProvider = Provider<PlayerDeps>((ref) => PlayerDeps(offers: ref.watch(playerOffersProvider)));
