import type { LibraryEntry } from '$lib/api/types';

/**
 * How often a series gets chapters, inferred from its chapters' upload dates (or when they were found), and the week
 * ahead built from it. A port of iOS `ReleaseRhythm`, `ReleaseRhythmLogic` and `UpcomingLogic`
 * (`App/Library/ReleaseRhythm.swift`, `ReleaseRhythmViews.swift`), days in the user's time zone.
 */
export type Rhythm =
  /** Every week on `weekday` (0 is Sunday, as `Date.getDay`). */
  | { kind: 'weekly'; weekday: number; confidence: number }
  /** Every `days` days, not tied to a weekday. */
  | { kind: 'everyNDays'; days: number; confidence: number }
  /** No steady pattern; `averageDays` apart on average. */
  | { kind: 'irregular'; averageDays: number }
  /** No release for over three times the usual interval. */
  | { kind: 'hiatus'; usualDays: number; sinceDays: number }
  /** Too few releases to tell. */
  | { kind: 'unknown' };

const DAY = 86_400_000;
/** Fewer distinct release days than this tell nothing. */
export const MINIMUM_RELEASES = 4;
/** Only the latest releases count: a series' pace changes over the years. */
export const WINDOW = 12;

const weekdays = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
export const weekdayName = (weekday: number) => weekdays[((weekday % 7) + 7) % 7]!;

/** The line the details page shows, or null when there is nothing to say. */
export function rhythmSummary(r: Rhythm): string | null {
  switch (r.kind) {
    case 'weekly':
      return `Usually updates on ${weekdayName(r.weekday)}s`;
    case 'everyNDays':
      if (r.days === 1) return 'Usually updates daily';
      if (r.days === 14) return 'Usually updates every 2 weeks';
      if (r.days >= 28 && r.days <= 31) return 'Usually updates monthly';
      return `Usually updates every ${r.days} days`;
    case 'irregular':
      return r.averageDays >= 1.5
        ? `Updates irregularly, about every ${Math.round(r.averageDays)} days`
        : 'Updates irregularly';
    case 'hiatus':
      return `Likely on hiatus: no new chapter in ${r.sinceDays} days`;
    case 'unknown':
      return null;
  }
}

/** The start of the local day of `ms`. */
export function startOfDay(ms: number): number {
  const d = new Date(ms);
  d.setHours(0, 0, 0, 0);
  return d.getTime();
}

/** `ms` moved by whole local calendar days (DST-safe). */
export function addDays(ms: number, days: number): number {
  const d = new Date(ms);
  d.setDate(d.getDate() + days);
  return d.getTime();
}

const dayGap = (later: number, earlier: number) => Math.round((later - earlier) / DAY);

function median(values: number[]): number {
  const sorted = [...values].sort((a, b) => a - b);
  const mid = Math.floor(sorted.length / 2);
  return sorted.length % 2 === 0 ? (sorted[mid - 1]! + sorted[mid]!) / 2 : sorted[mid]!;
}

/** The rhythm of a series from its release dates (ms). Chapters out on the same day are one release. */
export function inferRhythm(dates: number[], now: number): Rhythm {
  const days = [...new Set(dates.filter((d) => d > 0).map(startOfDay))].sort((a, b) => a - b).slice(-WINDOW);
  const last = days[days.length - 1];
  if (days.length < MINIMUM_RELEASES || last === undefined) return { kind: 'unknown' };
  const intervals = days.slice(1).map((later, i) => Math.max(1, dayGap(later, days[i]!)));
  const usual = median(intervals);
  const since = Math.floor((now - last) / DAY);
  if (since > 3 * Math.max(usual, 1) && since > 7)
    return { kind: 'hiatus', usualDays: usual, sinceDays: since };
  const tolerance = Math.max(1, usual * 0.25);
  const steady = intervals.filter((i) => Math.abs(i - usual) <= tolerance).length / intervals.length;
  if (steady < 0.6) {
    return { kind: 'irregular', averageDays: intervals.reduce((a, b) => a + b, 0) / intervals.length };
  }
  if (usual >= 6 && usual <= 8) {
    const counts = new Map<number, number>();
    for (const d of days) counts.set(new Date(d).getDay(), (counts.get(new Date(d).getDay()) ?? 0) + 1);
    let best: [number, number] | null = null;
    for (const [wd, n] of counts) if (!best || n > best[1]) best = [wd, n];
    if (best) {
      const share = best[1] / days.length;
      if (share >= 0.6) return { kind: 'weekly', weekday: best[0], confidence: Math.min(steady, share) };
    }
  }
  return { kind: 'everyNDays', days: Math.trunc(usual), confidence: steady };
}

/** `start + n × interval` days that fall in `[today, end)`: a missed release keeps the series on its schedule. */
function stepping(start: number, interval: number, today: number, end: number): number[] {
  if (interval <= 0) return [];
  let next = addDays(start, interval);
  if (next < today) {
    const overdue = dayGap(today, next);
    next = addDays(next, Math.ceil(overdue / interval) * interval);
  }
  const out: number[] = [];
  while (next < end) {
    out.push(next);
    next = addDays(next, interval);
  }
  return out;
}

/** A series likely to release on a day: the start of that day and how sure the guess is. */
export type Expected = { day: number; confidence: number };

/** The days in `[today, today + days)` a series with `rhythm` is likely to release on; `last` is its latest release. */
export function expectedReleases(rhythm: Rhythm, last: number, now: number, days = 7): Expected[] {
  const today = startOfDay(now);
  const end = addDays(today, days);
  const lastDay = startOfDay(last);
  switch (rhythm.kind) {
    case 'weekly':
      return Array.from({ length: days }, (_, i) => addDays(today, i))
        .filter((d) => new Date(d).getDay() === rhythm.weekday && d > lastDay)
        .map((day) => ({ day, confidence: rhythm.confidence }));
    case 'everyNDays':
      return stepping(lastDay, rhythm.days, today, end).map((day) => ({
        day,
        confidence: rhythm.confidence,
      }));
    case 'irregular':
      // A rough guess: the average gap after the last release, once.
      return stepping(lastDay, Math.max(1, Math.round(rhythm.averageDays)), today, end)
        .slice(0, 1)
        .map((day) => ({ day, confidence: 0.3 }));
    default:
      return [];
  }
}

export function confidenceTitle(confidence: number): string {
  return confidence >= 0.8 ? 'Very likely' : confidence >= 0.6 ? 'Likely' : 'Maybe';
}

/** Completed, finished or cancelled at the source: nothing more is coming. */
export const isFinished = (status: number) => [2, 4, 5].includes(status);

export type UpcomingEntry = { entry: LibraryEntry; rhythm: Rhythm; confidence: number };
export type UpcomingDay = { day: number; entries: UpcomingEntry[] };

/** Today and the next `count - 1` days, each with the series likely to release then, most likely first. */
export function upcomingDays(
  library: LibraryEntry[],
  dates: Map<number, number[]>,
  now: number,
  count = 7,
): UpcomingDay[] {
  const today = startOfDay(now);
  const days: UpcomingDay[] = Array.from({ length: count }, (_, i) => ({
    day: addDays(today, i),
    entries: [],
  }));
  for (const entry of library) {
    if (isFinished(entry.status)) continue;
    const own = dates.get(entry.id) ?? [];
    if (!own.length) continue;
    const rhythm = inferRhythm(own, now);
    for (const guess of expectedReleases(rhythm, Math.max(...own), now, count)) {
      days.find((d) => d.day === guess.day)?.entries.push({ entry, rhythm, confidence: guess.confidence });
    }
  }
  for (const d of days) {
    d.entries.sort((a, b) =>
      a.confidence !== b.confidence
        ? b.confidence - a.confidence
        : a.entry.title.localeCompare(b.entry.title),
    );
  }
  return days;
}
