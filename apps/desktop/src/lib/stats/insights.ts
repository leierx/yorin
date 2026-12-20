import { addDays, dayOf, startOfDay, startOfWeek } from './dates';

/** One history entry with its series (iOS `ReadingSessionEntry`). */
export type SessionEntry = {
  mangaId: number;
  title: string;
  genre: string | null;
  lastRead: number;
  timeRead: number;
};

export type Genre = { name: string; chapters: number; time: number };
export type Bucket = { value: number; chapters: number };
export type Week = { start: Date; chapters: number };
export type SeriesTotal = { mangaId: number; title: string; chapters: number; time: number };
export type Session = { start: number; end: number; chapters: number };

/** Chapters closer together than this belong to one session. */
export const BINGE_GAP = 30 * 60_000;
export const WEEKS_SHOWN = 12;

export function genres(entries: SessionEntry[], limit = 6): { genres: Genre[]; byTime: boolean } {
  const totals = new Map<string, Genre>();
  for (const e of entries) {
    const names = new Map<string, string>();
    for (const raw of (e.genre ?? '').split(',')) {
      const n = raw.trim();
      if (n) names.set(n.toLowerCase(), n);
    }
    for (const [key, name] of names) {
      const g = totals.get(key) ?? { name, chapters: 0, time: 0 };
      g.chapters += 1;
      g.time += Math.max(e.timeRead, 0);
      totals.set(key, g);
    }
  }
  const all = [...totals.values()];
  const byTime = all.some((g) => g.time > 0);
  all.sort(
    (a, b) =>
      (byTime && a.time !== b.time ? b.time - a.time : 0) ||
      b.chapters - a.chapters ||
      a.name.localeCompare(b.name, undefined, { numeric: true }),
  );
  return { genres: all.slice(0, limit), byTime };
}

export function hours(entries: SessionEntry[]): Bucket[] {
  const counts = Array<number>(24).fill(0);
  for (const e of entries) counts[new Date(e.lastRead).getHours()]! += 1;
  return counts.map((chapters, value) => ({ value, chapters }));
}

/** Monday first; `value` is the JS weekday (0 = Sunday). */
export function weekdays(entries: SessionEntry[]): Bucket[] {
  const counts = Array<number>(7).fill(0);
  for (const e of entries) counts[new Date(e.lastRead).getDay()]! += 1;
  return [1, 2, 3, 4, 5, 6, 0].map((value) => ({ value, chapters: counts[value] ?? 0 }));
}

export function weeks(entries: SessionEntry[], now: Date): Week[] {
  const thisWeek = startOfWeek(now);
  const counts = new Map<number, number>();
  for (const e of entries) {
    const k = startOfWeek(new Date(e.lastRead)).getTime();
    counts.set(k, (counts.get(k) ?? 0) + 1);
  }
  return Array.from({ length: WEEKS_SHOWN }, (_, i) => {
    const start = addDays(thisWeek, -7 * (WEEKS_SHOWN - 1 - i));
    return { start, chapters: counts.get(start.getTime()) ?? 0 };
  });
}

export function topSeries(entries: SessionEntry[], limit = 5): SeriesTotal[] {
  const totals = new Map<number, SeriesTotal>();
  for (const e of entries) {
    const s = totals.get(e.mangaId) ?? { mangaId: e.mangaId, title: e.title, chapters: 0, time: 0 };
    s.chapters += 1;
    s.time += Math.max(e.timeRead, 0);
    totals.set(e.mangaId, s);
  }
  return [...totals.values()]
    .sort(
      (a, b) =>
        b.chapters - a.chapters ||
        b.time - a.time ||
        a.title.localeCompare(b.title, undefined, { numeric: true }),
    )
    .slice(0, limit);
}

/** Runs of chapters joined while the gap after the previous one ends is under `gap`; oldest first. */
export function sessions(entries: SessionEntry[], gap = BINGE_GAP): Session[] {
  const spans = entries
    .map((e) => ({ start: e.lastRead - Math.max(e.timeRead, 0), end: e.lastRead }))
    .sort((a, b) => a.start - b.start);
  const out: Session[] = [];
  for (const s of spans) {
    const open = out[out.length - 1];
    if (open && s.start - open.end < gap) {
      open.end = Math.max(open.end, s.end);
      open.chapters += 1;
    } else out.push({ ...s, chapters: 1 });
  }
  return out;
}

export function longest(list: Session[]): Session | null {
  let best: Session | null = null;
  for (const s of list) {
    if (
      !best ||
      s.chapters > best.chapters ||
      (s.chapters === best.chapters &&
        (s.end - s.start > best.end - best.start ||
          (s.end - s.start === best.end - best.start && s.start >= best.start)))
    )
      best = s;
  }
  return best;
}

export type Insights = {
  genres: Genre[];
  genresByTime: boolean;
  hours: Bucket[];
  weekdays: Bucket[];
  weeks: Week[];
  topSeries: SeriesTotal[];
  longestBinge: Session | null;
  /** Mean length (ms) of sessions that lasted any time at all. */
  averageSession: number | null;
  sessionCount: number;
  chapterCount: number;
  busiestHour: Bucket | null;
  busiestWeekday: Bucket | null;
  /** The last four weeks against the four before, as a fraction (0.25 = 25% more). */
  weeklyTrend: number | null;
};

export function makeInsights(all: SessionEntry[], now: Date): Insights {
  const entries = all.filter((e) => e.lastRead > 0);
  const g = genres(entries);
  const ses = sessions(entries);
  const timed = ses.filter((s) => s.end > s.start);
  const hs = hours(entries);
  const ws = weekdays(entries);
  const wk = weeks(entries, now);
  const recent = wk.slice(-4).reduce((a, w) => a + w.chapters, 0);
  const before = wk.slice(-8, -4).reduce((a, w) => a + w.chapters, 0);
  /** The first bucket with the most chapters. */
  const busiest = (b: Bucket[]) => {
    let best: Bucket | null = null;
    for (const x of b) if (x.chapters > 0 && (!best || x.chapters > best.chapters)) best = x;
    return best;
  };
  return {
    genres: g.genres,
    genresByTime: g.byTime,
    hours: hs,
    weekdays: ws,
    weeks: wk,
    topSeries: topSeries(entries),
    longestBinge: longest(ses),
    averageSession: timed.length ? timed.reduce((a, s) => a + (s.end - s.start), 0) / timed.length : null,
    sessionCount: ses.length,
    chapterCount: entries.length,
    busiestHour: busiest(hs),
    busiestWeekday: busiest(ws),
    weeklyTrend: before > 0 ? (recent - before) / before : null,
  };
}

export const weekdayName = (value: number) => ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'][value] ?? '';
export const hourLabel = (h: number) => `${h % 12 === 0 ? 12 : h % 12} ${h < 12 ? 'AM' : 'PM'}`;
export { dayOf, startOfDay };
