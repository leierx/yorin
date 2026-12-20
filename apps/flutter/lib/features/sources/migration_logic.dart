/// Migration without a screen (iOS `MigrationConfirm.swift`, `AppDatabase+Migration`, `BatchMigration.swift`): the
/// title match, the options, the database move and the batch queue.
library;

import 'dart:math' as math;

import '../../data/db/providers.dart';
import '../../data/db/records.dart';
import '../../data/db/repositories/manga_repository.dart' show MigrationOptions;
import '../../domain/manga.dart';
import '../../sources/manga_source.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../l10n/l10n.dart';

/// How a search result's title is compared with the series being migrated, after Mihon's `BaseSmartSearchEngine`:
/// normalised Levenshtein similarity on cleaned titles, with 0.4 as the lowest acceptable score.
abstract final class MigrationTitleMatch {
  static const threshold = 0.4;

  /// Lowercased, text in brackets dropped, punctuation turned into spaces, spaces collapsed.
  static String clean(String title) {
    final lowered = title.toLowerCase();
    var depth = 0;
    final kept = StringBuffer();
    for (final rune in lowered.runes) {
      final c = String.fromCharCode(rune);
      if ('([{<'.contains(c)) {
        depth++;
      } else if (')]}>'.contains(c)) {
        depth = math.max(0, depth - 1);
      } else if (depth == 0) {
        kept.write(c);
      }
    }
    // A title that is mostly brackets ("[Oneshot] (x)") keeps its text instead.
    final base = kept.toString().trim().runes.length <= 2 ? lowered : kept.toString();
    final spaced = String.fromCharCodes([
      for (final rune in base.runes) _isLetterOrDigit(rune) ? rune : 0x20,
    ]);
    return spaced.split(' ').where((s) => s.isNotEmpty).join(' ');
  }

  static bool _isLetterOrDigit(int rune) {
    final s = String.fromCharCode(rune);
    return s.toLowerCase() != s.toUpperCase() || RegExp(r'\d').hasMatch(s) || rune > 0x2FF && !RegExp(r'[\s\p{P}\p{S}]', unicode: true).hasMatch(s);
  }

  /// 1 for equal strings, 0 for nothing in common.
  static double similarity(String lhs, String rhs) {
    final left = lhs.runes.toList();
    final right = rhs.runes.toList();
    final longest = math.max(left.length, right.length);
    if (longest == 0) return 1;
    return 1 - _levenshtein(left, right) / longest;
  }

  /// The better of the raw and cleaned comparisons.
  static double score(String title, String candidate) {
    final raw = similarity(title.toLowerCase(), candidate.toLowerCase());
    final cleaned = similarity(clean(title), clean(candidate));
    return math.max(raw, cleaned);
  }

  /// The best-scoring candidate at or above the threshold; ties keep the source's order.
  static T? best<T>(String title, Iterable<T> candidates, String Function(T) candidateTitle) {
    T? best;
    var bestScore = -1.0;
    for (final candidate in candidates) {
      final value = score(title, candidateTitle(candidate));
      if (value >= threshold && value > bestScore) {
        best = candidate;
        bestScore = value;
      }
    }
    return best;
  }

  static int _levenshtein(List<int> a, List<int> b) {
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;
    var previous = List<int>.generate(b.length + 1, (i) => i);
    var current = List<int>.filled(b.length + 1, 0);
    for (var row = 0; row < a.length; row++) {
      current[0] = row + 1;
      for (var column = 0; column < b.length; column++) {
        current[column + 1] = math.min(
          math.min(previous[column + 1] + 1, current[column] + 1),
          previous[column] + (a[row] == b[column] ? 0 : 1),
        );
      }
      final swap = previous;
      previous = current;
      current = swap;
    }
    return previous[b.length];
  }
}

/// What a migration carries over (J2K's `MigrationFlags`): bit 0 chapters, 1 categories, 2 tracking.
class MigrationFlags {
  const MigrationFlags(this.flags);

  static const chapters = 1;
  static const categories = 2;
  static const tracking = 4;
  static const all = MigrationFlags(7);

  final int flags;

  bool has(int option) => flags & option != 0;
  MigrationFlags toggled(int option, bool on) => MigrationFlags(on ? flags | option : flags & ~option);

  /// The repository's options.
  MigrationOptions toOptions() => MigrationOptions(chapters: has(chapters), categories: has(categories), tracking: has(tracking));
}

/// A manga on another source that a series could move to.
class MigrationTarget {
  const MigrationTarget({required this.source, required this.manga, this.chapters});
  final MangaSource source;
  final SourceManga manga;

  /// How many chapters it has, once counted.
  final int? chapters;

  MigrationTarget withChapters(int count) => MigrationTarget(source: source, manga: manga, chapters: count);
}

/// Moves or copies one library entry onto another manga (J2K's `MigrationProcessAdapter`).
class MigrationRunner {
  MigrationRunner(this.ref);
  final Ref ref;

  /// Fetches the target's details and chapters, stores them, then carries over what [options] say. Returns the
  /// target's id.
  Future<int> migrate({
    required MangaRecord from,
    required MigrationTarget to,
    required MigrationFlags options,
    required bool replace,
  }) async {
    final oldId = from.id;
    if (oldId == null) throw StateError(currentL10n().browseSeriesNotInLibrary);
    final repo = ref.read(mangaRepositoryProvider);
    final chapterRepo = ref.read(chapterRepositoryProvider);
    var target = repo.networkToLocal(to.manga, to.source.id);
    final targetId = target.id!;
    // The new entry needs its details and chapters before read state can carry over.
    final details = await to.source.details(to.manga);
    final fetched = await to.source.chapters(details);
    target = repo.save(MangaRecord(
      id: targetId,
      source: target.source,
      url: target.url,
      title: details.title.isEmpty ? target.title : details.title,
      artist: details.artist ?? target.artist,
      author: details.author ?? target.author,
      description: details.description ?? target.description,
      genre: details.genres.isEmpty ? target.genre : details.genres.join(', '),
      status: details.status.code,
      thumbnailUrl: details.thumbnailUrl ?? target.thumbnailUrl,
      favorite: target.favorite,
      lastUpdate: target.lastUpdate,
      initialized: true,
      viewerFlags: target.viewerFlags,
      hideTitle: target.hideTitle,
      chapterFlags: target.chapterFlags,
      dateAdded: target.dateAdded,
      filteredScanlators: target.filteredScanlators,
      updateStrategy: target.updateStrategy,
      memo: target.memo,
    ));
    final known = {for (final c in chapterRepo.chaptersOf(targetId)) c.url};
    final now = nowMillis();
    final fresh = [
      for (var i = 0; i < fetched.length; i++)
        if (!known.contains(fetched[i].url))
          ChapterRecord(
            mangaId: targetId,
            url: fetched[i].url,
            name: fetched[i].name,
            scanlator: fetched[i].scanlator,
            chapterNumber: fetched[i].chapterNumber,
            sourceOrder: i,
            dateFetch: now,
            dateUpload: fetched[i].dateUpload,
          ),
    ];
    if (fresh.isNotEmpty) chapterRepo.insertAll(fresh);
    repo.migrate(oldId, targetId, options: options.toOptions(), replace: replace);
    return targetId;
  }
}

final migrationRunnerProvider = Provider<MigrationRunner>(MigrationRunner.new);
