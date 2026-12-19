import 'package:flutter_test/flutter_test.dart';
import 'package:yorin/domain/media/media.dart';
import 'package:yorin/features/media_show/detail/media_playback.dart';
import 'package:yorin/features/media_sources/stremio_play.dart';
import 'package:yorin/features/stremio/core/stremio_models.dart' show StremioRef;
import 'package:yorin/player/playback_session.dart';

PlaybackSession _session(List<MediaStream> streams, {Future<List<MediaStream>> Function(PlayerEpisode)? fallback}) =>
    PlaybackSession(
      title: 'Show',
      episodes: const [PlayerEpisode(id: 1, number: 1)],
      startEpisodeId: 1,
      resolve: (_) async => streams,
      fallback: fallback,
    );

/// Continue with last source (iOS `LastSourcePlay.lock`) and the Stremio Play helpers.
void main() {
  group('Continue with last source', () {
    test("the remembered source's streams (its P2P torrents too) lock the player to it", () async {
      final session = _session([
        MediaStream(url: 'https://a', label: 'Other'),
        MediaStream(url: 'yorin-torrent://x:0', label: 'Torrentio · P2P'),
      ]);
      expect(await MediaPlayback.lock(session, 'Torrentio'), isNull);
      expect(session.lockedSource, 'Torrentio');
    });

    test('a source without the episode opens Where to watch with the note', () async {
      final session = _session([MediaStream(url: 'https://a', label: 'Other')]);
      expect(await MediaPlayback.lock(session, 'Torrentio'), "Torrentio doesn't have this episode");
      expect(session.lockedSource, isNull);
    });

    test("a live lookup's late answers count", () async {
      final session = _session(
        const [],
        fallback: (_) async => [MediaStream(url: 'https://late', label: 'Torrentio')],
      );
      expect(await MediaPlayback.lock(session, 'Torrentio'), isNull);
    });

    test('the long press always asks; Continue with last source without one asks', () {
      expect(PlayPress.decide(PlayPressBehavior.best, secondary: true), const PlayPressAsk());
      expect(PlayPress.decide(PlayPressBehavior.lastSource), const PlayPressAsk());
      expect(PlayPress.decide(PlayPressBehavior.lastSource, remembered: 'Torrentio'), const PlayPressPlayFrom('Torrentio'));
    });
  });

  group('Stremio Play', () {
    test('season packs get the season and episode of an IMDb series id', () {
      expect(stremioEpisodeOf(const StremioRef('series', 'tt0944947:1:5')), (season: 1, number: 5));
      expect(stremioEpisodeOf(const StremioRef('movie', 'tt0111161')), isNull);
      expect(stremioEpisodeOf(const StremioRef('series', 'kitsu:1:5')), isNull);
    });

    test('the IMDb id of a Stremio title for OpenSubtitles', () {
      expect(MediaPlayback.imdbFromStremioUrl('stremio://movie/tt0111161'), 'tt0111161');
      expect(MediaPlayback.imdbFromStremioUrl('stremio://series/kitsu:1'), isNull);
    });
  });
}
