/// Stream ordering for autoplay and failover (port of `MediaCore/StreamRanker.swift`).
library;

import 'media_language.dart';
import 'media_models.dart';
import 'media_text.dart';
import 'sub_dub_choice.dart';

class StreamPreferences {
  const StreamPreferences({
    this.kind,
    this.audioLang,
    this.rememberedLabel,
    this.quality,
    required this.supportsMkv,
  });

  final StreamKind? kind;
  final String? audioLang;

  /// The stream label the user last picked for this title.
  final String? rememberedLabel;

  /// Preferred height in pixels (720, 1080 …).
  final int? quality;

  /// Whether the playback engine can open MKV. media_kit (libmpv) can, so the Flutter app passes true.
  final bool supportsMkv;

  @override
  bool operator ==(Object other) =>
      other is StreamPreferences &&
      other.kind == kind &&
      other.audioLang == audioLang &&
      other.rememberedLabel == rememberedLabel &&
      other.quality == quality &&
      other.supportsMkv == supportsMkv;

  @override
  int get hashCode => Object.hash(kind, audioLang, rememberedLabel, quality, supportsMkv);
}

class RankedStream {
  const RankedStream({required this.stream, required this.supported});

  final MediaStream stream;
  final bool supported;

  @override
  bool operator ==(Object other) => other is RankedStream && other.stream == stream && other.supported == supported;

  @override
  int get hashCode => Object.hash(stream, supported);
}

/// Orders streams. Keys, most important first: engine support, preferred kind (the title's Sub / Dub choice beats a
/// remembered server of the other kind), remembered label, preferred audio language, quality, container (HLS, MP4,
/// MKV, unknown), then source order.
abstract final class StreamRanker {
  static bool isSupported(StreamContainer container, {required bool supportsMkv}) =>
      container != StreamContainer.mkv || supportsMkv;

  /// Height from a quality label ("1080p", "720", "4K", "2160p HDR"); null for "auto" and unreadable labels.
  static int? qualityHeight(String? quality) {
    if (quality == null) return null;
    final lower = quality.toLowerCase();
    if (lower.contains('4k')) return 2160;
    var digits = '';
    for (final ch in codePoints(lower)) {
      final c = ch.codeUnitAt(0);
      if (ch.length == 1 && isAsciiDigit(c)) {
        digits += ch;
      } else if (digits.length >= 3 && digits.length <= 4) {
        break;
      } else {
        digits = '';
      }
    }
    return (digits.length >= 3 && digits.length <= 4) ? int.parse(digits) : null;
  }

  /// Adaptive streams ("auto", "adaptive", "multi").
  static bool isAuto(String? quality) {
    if (quality == null) return false;
    final lower = quality.toLowerCase();
    return lower.contains('auto') || lower.contains('adaptive') || lower.contains('multi');
  }

  static List<RankedStream> rank(List<MediaStream> streams, StreamPreferences prefs) {
    final keyed = <(List<int>, MediaStream)>[
      for (var i = 0; i < streams.length; i++) ([...sortKey(streams[i], prefs), i], streams[i]),
    ];
    keyed.sort((a, b) => compareIntLists(a.$1, b.$1));
    return [
      for (final (_, stream) in keyed)
        RankedStream(stream: stream, supported: isSupported(stream.container, supportsMkv: prefs.supportsMkv)),
    ];
  }

  static List<int> sortKey(MediaStream stream, StreamPreferences prefs) {
    final supported = isSupported(stream.container, supportsMkv: prefs.supportsMkv);
    final remembered = prefs.rememberedLabel != null && stream.label == prefs.rememberedLabel;
    final kind = SubDubChoice.matchRank(stream, prefs.kind == StreamKind.raw ? null : prefs.kind);
    final raw = prefs.kind == StreamKind.raw && stream.kind != StreamKind.raw ? 1 : 0;
    final lang = prefs.audioLang != null && MediaLanguage.matches(stream.audioLang, prefs.audioLang);
    final containerRank = switch (stream.container) {
      StreamContainer.hls => 0,
      StreamContainer.mp4 => 1,
      StreamContainer.mkv => 2,
      StreamContainer.unknown => 3,
    };
    return [
      supported ? 0 : 1,
      kind,
      raw,
      remembered ? 0 : 1,
      lang ? 0 : 1,
      ...qualityKey(stream.quality, prefs.quality),
      containerRank,
    ];
  }

  /// Without a preference: auto first, then higher first, unknown last. With one: closest first (higher wins a
  /// tie), auto right after an exact match, unknown last.
  static List<int> qualityKey(String? quality, int? preferred) {
    final auto = isAuto(quality);
    final height = qualityHeight(quality);
    if (preferred == null) {
      if (auto) return const [0, 0, 0];
      if (height != null) return [0, 1, -height];
      return const [0, 2, 0];
    }
    if (height != null && !auto) return [(height - preferred).abs(), 0, -height];
    if (auto) return const [0, 1, 0];
    return const [mediaIntMax, 2, 0];
  }
}
