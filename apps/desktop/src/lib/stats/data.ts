import type { Category, LibraryEntry, ReadingStatsData } from '$lib/api/types';
import { dayKey } from './dates';
import type { Finish } from './habits';
import type { SessionEntry } from './insights';
import type { SeriesInfo } from './recap';

/** The reading history shaped for the pure stats code. */
export type StatsInput = {
  entries: SessionEntry[];
  finishes: Finish[];
  times: Map<string, number>;
  series: Map<number, SeriesInfo>;
  /** Total history reading time, the year in review's fallback for years before time was measured. */
  historyTime: number;
};

export function shapeStats(data: ReadingStatsData): StatsInput {
  const info = new Map(data.series.map((s) => [s.id, s]));
  const entries: SessionEntry[] = data.sessions.map((s) => ({
    mangaId: s.mangaId,
    title: info.get(s.mangaId)?.title ?? '',
    genre: info.get(s.mangaId)?.genre ?? null,
    lastRead: s.lastRead,
    timeRead: s.timeRead,
  }));
  return {
    entries,
    finishes: data.finishes.map((f) => ({
      chapterId: f.chapterId,
      mangaId: f.mangaId,
      mangaTitle: info.get(f.mangaId)?.title ?? '',
      finishedAt: f.finishedAt,
      chapterName: f.chapterName,
      chapterNumber: f.chapterNumber,
    })),
    times: new Map(data.days.map((d) => [d.day, d.timeRead])),
    series: new Map(
      data.series.map((s) => [
        s.id,
        { id: s.id, title: s.title, status: s.status, caughtUp: s.caughtUp, thumbnailUrl: s.thumbnailUrl },
      ]),
    ),
    historyTime: data.sessions.reduce((a, s) => a + Math.max(s.timeRead, 0), 0),
  };
}

export const timeOn = (times: Map<string, number>, d: Date) => times.get(dayKey(d)) ?? 0;

// MARK: library numbers (iOS `LibraryStatsSummary`)

export type Slice = { name: string; count: number };

export type LibrarySummary = {
  series: number;
  chapters: number;
  read: number;
  unread: number;
  completedSeries: number;
  inProgressSeries: number;
  notStartedSeries: number;
  readFraction: number;
  byStatus: Slice[];
  bySource: Slice[];
  byCategory: Slice[];
  byTracker: Slice[];
};

export const STATUS_NAMES = [
  'Unknown',
  'Ongoing',
  'Completed',
  'Licensed',
  'Publishing finished',
  'Cancelled',
  'On hiatus',
];

/** Largest first, ties by name, so charts are stable. */
const slices = (pairs: Iterable<[string, number]>): Slice[] =>
  [...pairs]
    .map(([name, count]) => ({ name, count }))
    .sort((a, b) => b.count - a.count || a.name.localeCompare(b.name));

function tally<T>(items: T[], key: (x: T) => string[]): Map<string, number> {
  const m = new Map<string, number>();
  for (const i of items) for (const k of key(i)) m.set(k, (m.get(k) ?? 0) + 1);
  return m;
}

export function librarySummary(
  library: LibraryEntry[],
  categories: Category[],
  trackerName: (syncId: number) => string,
): LibrarySummary {
  let chapters = 0;
  let read = 0;
  let unread = 0;
  let completed = 0;
  let inProgress = 0;
  let notStarted = 0;
  for (const e of library) {
    chapters += e.total;
    read += e.readCount;
    unread += e.unread;
    if (e.total > 0 && e.readCount >= e.total) completed++;
    else if (e.readCount > 0) inProgress++;
    else notStarted++;
  }
  const names = new Map(categories.map((c) => [c.id, c.name]));
  return {
    series: library.length,
    chapters,
    read,
    unread,
    completedSeries: completed,
    inProgressSeries: inProgress,
    notStartedSeries: notStarted,
    readFraction: chapters > 0 ? read / chapters : 0,
    byStatus: slices(tally(library, (e) => [STATUS_NAMES[e.status] ?? 'Other'])),
    bySource: slices(tally(library, (e) => [e.sourceName])),
    byCategory: slices(
      tally(library, (e) => {
        const known = e.categoryIds.filter((id) => names.has(id));
        return known.length ? known.map((id) => names.get(id)!) : ['Default'];
      }),
    ),
    byTracker: slices(tally(library, (e) => [...new Set(e.tracks.map((t) => trackerName(t.syncId)))])),
  };
}
