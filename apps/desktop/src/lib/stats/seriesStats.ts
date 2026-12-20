import { startOfDay } from './dates';

/** One series' reading stats for its details page (iOS `SeriesReadingStats`). */
export type SeriesStats = {
  /** Active reading time, ms. */
  timeRead: number;
  chaptersFinished: number;
  started: number | null;
  lastRead: number | null;
  /** Days with at least one chapter of the series finished. */
  readingDays: number;
  /** Chapters finished per day from the first read to the latest; null before any finish. */
  chaptersPerDay: number | null;
  unread: number;
  /** Days left at that pace: 0 when caught up, null without a pace. */
  daysToFinish: number | null;
};

const dayNumber = (ms: number) => {
  const d = new Date(ms);
  return Math.round(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()) / 86_400_000);
};

/** Chapters a day over the local days from `start` to `end`, both counted. */
export function chaptersPerDay(finished: number, start: number, end: number): number | null {
  if (finished <= 0) return null;
  const days = Math.abs(dayNumber(end) - dayNumber(start)) + 1;
  return finished / Math.max(days, 1);
}

/** Whole days to read `unread` chapters at `perDay`, rounded up. */
export function daysToFinish(unread: number, perDay: number | null): number | null {
  if (unread <= 0) return 0;
  if (perDay == null || perDay <= 0) return null;
  return Math.ceil(unread / perDay);
}

export function seriesStats(
  record: { timeRead: number; finishTimes: number[]; firstRead: number | null; lastRead: number | null },
  unread: number,
): SeriesStats {
  const perDay =
    record.firstRead != null && record.lastRead != null
      ? chaptersPerDay(record.finishTimes.length, record.firstRead, record.lastRead)
      : null;
  return {
    timeRead: record.timeRead,
    chaptersFinished: record.finishTimes.length,
    started: record.firstRead,
    lastRead: record.lastRead,
    readingDays: new Set(record.finishTimes.map((t) => startOfDay(new Date(t)).getTime())).size,
    chaptersPerDay: perDay,
    unread,
    daysToFinish: daysToFinish(unread, perDay),
  };
}

/** "3h 20m", "45m", "Under a minute". */
export function durationText(ms: number): string {
  const minutes = Math.floor(ms / 60_000);
  if (minutes <= 0) return 'Under a minute';
  const hours = Math.floor(minutes / 60);
  if (hours === 0) return `${minutes}m`;
  return minutes % 60 === 0 ? `${hours}h` : `${hours}h ${minutes % 60}m`;
}

/** "2.5", "1", "0.3": one decimal, none when whole. */
export function rateText(perDay: number): string {
  const r = Math.round(perDay * 10) / 10;
  return Number.isInteger(r) ? String(r) : r.toFixed(1);
}

export function paceText(days: number | null): string {
  if (days === 0) return "You're caught up";
  if (days === 1) return "At your pace you'll finish in 1 day";
  if (days != null) return `At your pace you'll finish in ${days} days`;
  return 'Finish a chapter to get an estimate';
}

/** The details page's one line: "3h 20m read · 2.5 chapters a day". */
export function summaryText(s: SeriesStats): string {
  const parts = [`${durationText(s.timeRead)} read`];
  if (s.chaptersPerDay != null) {
    const rate = rateText(s.chaptersPerDay);
    parts.push(rate === '1' ? '1 chapter a day' : `${rate} chapters a day`);
  }
  return parts.join(' · ');
}
