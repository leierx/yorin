import type { CardSpec } from './cardImage';
import {
  addDays,
  daysBetween,
  duration,
  isoWeek,
  plural,
  startOfDay,
  startOfMonth,
  startOfWeek,
} from './dates';
import { busiestDay, longestStreak, type DayTotal } from './habits';
import {
  genres as genresOf,
  topSeries as topSeriesOf,
  type Genre,
  type SeriesTotal,
  type SessionEntry,
} from './insights';

export type PeriodKind = 'week' | 'month';

/** An ISO week (Monday to Sunday) or a calendar month in local time: `start ..< end`. */
export type RecapPeriod = { kind: PeriodKind; start: Date; end: Date; key: string };

const MONTHS = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];
const SHORT = MONTHS.map((m) => m.slice(0, 3));

export function periodContaining(kind: PeriodKind, date: Date): RecapPeriod {
  if (kind === 'week') {
    const start = startOfWeek(date);
    const { year, week } = isoWeek(start);
    return {
      kind,
      start,
      end: addDays(start, 7),
      key: `week-${String(year).padStart(4, '0')}-W${String(week).padStart(2, '0')}`,
    };
  }
  const start = startOfMonth(date);
  return {
    kind,
    start,
    end: new Date(start.getFullYear(), start.getMonth() + 1, 1),
    key: `month-${String(start.getFullYear()).padStart(4, '0')}-${String(start.getMonth() + 1).padStart(2, '0')}`,
  };
}

export const periodPrevious = (p: RecapPeriod) => periodContaining(p.kind, addDays(p.start, -1));
export const periodNext = (p: RecapPeriod) => periodContaining(p.kind, p.end);
export const periodHasEnded = (p: RecapPeriod, now: Date) => now >= p.end;
export const periodDays = (p: RecapPeriod) => daysBetween(p.start, p.end);
const contains = (p: RecapPeriod, ms: number) => ms >= p.start.getTime() && ms < p.end.getTime();

/** "Nov 3 – 9", "Dec 29 – Jan 4", "November"; with the year when it isn't `now`'s. */
export function periodTitle(p: RecapPeriod, now = new Date()): string {
  if (p.kind === 'month') {
    const y = p.start.getFullYear();
    return y === now.getFullYear() ? MONTHS[p.start.getMonth()]! : `${MONTHS[p.start.getMonth()]} ${y}`;
  }
  const last = addDays(p.end, -1);
  const same = p.start.getMonth() === last.getMonth();
  const first = `${SHORT[p.start.getMonth()]} ${p.start.getDate()}`;
  let second = same ? `${last.getDate()}` : `${SHORT[last.getMonth()]} ${last.getDate()}`;
  if (last.getFullYear() !== now.getFullYear()) second += `, ${last.getFullYear()}`;
  return `${first} – ${second}`;
}

/** "This week", "Last month", or the title. */
export function periodRelativeTitle(p: RecapPeriod, now = new Date()): string {
  const current = periodContaining(p.kind, now);
  if (current.key === p.key) return `This ${p.kind}`;
  if (periodPrevious(current).key === p.key) return `Last ${p.kind}`;
  return periodTitle(p, now);
}

export type Totals = { chapters: number; time: number; series: number };
const empty = (): Totals => ({ chapters: 0, time: 0, series: 0 });

export type TimeOfDay = 'morning' | 'afternoon' | 'evening' | 'night';
export const timeOfDay = (hour: number): TimeOfDay =>
  hour >= 5 && hour < 12
    ? 'morning'
    : hour >= 12 && hour < 17
      ? 'afternoon'
      : hour >= 17 && hour < 22
        ? 'evening'
        : 'night';
export const TIMES_OF_DAY: TimeOfDay[] = ['morning', 'afternoon', 'evening', 'night'];

export type SeriesInfo = {
  id: number;
  title: string;
  status: number;
  caughtUp: boolean;
  thumbnailUrl: string | null;
};

export type HeadlineKind =
  | 'record'
  | 'nightOwl'
  | 'earlyBird'
  | 'hooked'
  | 'streak'
  | 'finisher'
  | 'explorer'
  | 'weekend'
  | 'change'
  | 'summary';
export type Headline = { kind: HeadlineKind; text: string; icon: string };

export type Recap = {
  period: RecapPeriod;
  totals: Totals;
  previous: Totals;
  topSeries: SeriesTotal[];
  newSeries: SeriesTotal[];
  finished: { mangaId: number; title: string; completed: boolean }[];
  genres: Genre[];
  genresByTime: boolean;
  days: DayTotal[];
  longestStreak: number;
  slots: { part: TimeOfDay; chapters: number }[];
  afterMidnight: number;
  beforeNine: number;
  weekend: number;
  inProgress: boolean;
  headlines: Headline[];
  busiestDay: DayTotal | null;
  /** Series mentioned, for covers. */
  series: Map<number, SeriesInfo>;
};

export const change = (current: number, previous: number): number | null =>
  previous > 0 ? (current - previous) / previous : null;

/** The change as a badge shows it: a period still in progress only shows a rise. */
export function badge(r: Pick<Recap, 'inProgress'>, c: number | null): number | null {
  return c == null || (r.inProgress && c <= 0) ? null : c;
}
export const chaptersChange = (r: Recap) => change(r.totals.chapters, r.previous.chapters);
export const timeChange = (r: Recap) =>
  r.totals.time >= 60_000 ? change(r.totals.time, r.previous.time) : null;
export const seriesChange = (r: Recap) => change(r.totals.series, r.previous.series);

/** The whole reading history indexed for recaps (iOS `RecapLibrary`). */
export class RecapLibrary {
  readonly entries: SessionEntry[];
  private firstRead = new Map<number, number>();
  private lastRead = new Map<number, number>();
  private totalsMap: Record<PeriodKind, Map<number, Totals>> = { week: new Map(), month: new Map() };

  constructor(
    entries: SessionEntry[],
    readonly series: Map<number, SeriesInfo>,
  ) {
    this.entries = entries.filter((e) => e.lastRead > 0).sort((a, b) => a.lastRead - b.lastRead);
    const per: Record<PeriodKind, Map<number, Set<number>>> = { week: new Map(), month: new Map() };
    for (const e of this.entries) {
      this.firstRead.set(e.mangaId, Math.min(this.firstRead.get(e.mangaId) ?? Infinity, e.lastRead));
      this.lastRead.set(e.mangaId, Math.max(this.lastRead.get(e.mangaId) ?? 0, e.lastRead));
      for (const kind of ['week', 'month'] as const) {
        const start = periodContaining(kind, new Date(e.lastRead)).start.getTime();
        const t = this.totalsMap[kind].get(start) ?? empty();
        t.chapters++;
        t.time += Math.max(e.timeRead, 0);
        this.totalsMap[kind].set(start, t);
        const set = per[kind].get(start) ?? new Set();
        set.add(e.mangaId);
        per[kind].set(start, set);
      }
    }
    for (const kind of ['week', 'month'] as const)
      for (const [start, ids] of per[kind]) this.totalsMap[kind].get(start)!.series = ids.size;
  }

  get isEmpty() {
    return this.entries.length === 0;
  }

  /** The periods of `kind` with reading, newest first. */
  periods(kind: PeriodKind): RecapPeriod[] {
    return [...this.totalsMap[kind].keys()]
      .sort((a, b) => b - a)
      .map((t) => periodContaining(kind, new Date(t)));
  }

  totals(p: RecapPeriod): Totals {
    return this.totalsMap[p.kind].get(p.start.getTime()) ?? empty();
  }

  recap(p: RecapPeriod, now: Date): Recap {
    const inPeriod = this.entries.filter((e) => contains(p, e.lastRead));
    const started = new Set([...this.firstRead].filter(([, t]) => contains(p, t)).map(([id]) => id));
    const g = genresOf(inPeriod, 5);
    const perDay = new Map<number, DayTotal>();
    const slots = new Map<TimeOfDay, number>();
    let afterMidnight = 0;
    let beforeNine = 0;
    let weekend = 0;
    for (const e of inPeriod) {
      const d = new Date(e.lastRead);
      const day = startOfDay(d);
      const t = perDay.get(day.getTime()) ?? { date: day, chapters: 0, time: 0 };
      t.chapters++;
      t.time += Math.max(e.timeRead, 0);
      perDay.set(day.getTime(), t);
      const hour = d.getHours();
      slots.set(timeOfDay(hour), (slots.get(timeOfDay(hour)) ?? 0) + 1);
      if (hour < 5) afterMidnight++;
      else if (hour < 9) beforeNine++;
      if (d.getDay() === 0 || d.getDay() === 6) weekend++;
    }
    const days = periodDays(p).map((date) => perDay.get(date.getTime()) ?? { date, chapters: 0, time: 0 });
    const finished = [...this.lastRead]
      .filter(([, t]) => contains(p, t))
      .flatMap(([id]) => {
        const info = this.series.get(id);
        return info?.caughtUp
          ? [{ mangaId: id, title: info.title, completed: info.status === 2 || info.status === 4 }]
          : [];
      })
      .sort((a, b) => a.title.localeCompare(b.title, undefined, { numeric: true }));
    const recap: Recap = {
      period: p,
      totals: this.totals(p),
      previous: this.totals(periodPrevious(p)),
      topSeries: topSeriesOf(inPeriod, 5),
      newSeries: topSeriesOf(
        inPeriod.filter((e) => started.has(e.mangaId)),
        Infinity,
      ),
      finished,
      genres: g.genres,
      genresByTime: g.byTime,
      days,
      longestStreak: longestStreak(days),
      slots: TIMES_OF_DAY.map((part) => ({ part, chapters: slots.get(part) ?? 0 })),
      afterMidnight,
      beforeNine,
      weekend,
      inProgress: !periodHasEnded(p, now),
      headlines: [],
      busiestDay: busiestDay(days),
      series: new Map(),
    };
    for (const id of new Set(
      [...recap.topSeries, ...recap.newSeries].map((s) => s.mangaId).concat(finished.map((f) => f.mangaId)),
    )) {
      const info = this.series.get(id);
      if (info) recap.series.set(id, info);
    }
    const earlier = this.periods(p.kind)
      .filter((q) => q.start < p.start)
      .map((q) => ({ period: q, totals: this.totals(q) }));
    recap.headlines = makeHeadlines(recap, earlier, now);
    return recap;
  }
}

// MARK: headlines

export const HEADLINE_LIMIT = 3;
const MIN_CHAPTERS = 5;
const HABIT_SHARE = 0.4;
const WEEKEND_SHARE = 0.7;
const BIG_CHANGE = 0.5;

function share(count: number, r: Recap, atLeast: number): number | null {
  if (r.totals.chapters < MIN_CHAPTERS) return null;
  const s = count / r.totals.chapters;
  return s >= atLeast ? Math.round(s * 100) : null;
}

function monthsBetween(a: Date, b: Date) {
  return (b.getFullYear() - a.getFullYear()) * 12 + b.getMonth() - a.getMonth();
}

export function makeHeadlines(
  r: Recap,
  earlier: { period: RecapPeriod; totals: Totals }[],
  now: Date,
): Headline[] {
  if (r.totals.chapters === 0) return [];
  const noun = r.period.kind;
  const rules: (Headline | null)[] = [
    (() => {
      if (r.totals.chapters < MIN_CHAPTERS || earlier.length < 3) return null;
      const bigger = earlier.find((e) => e.totals.chapters >= r.totals.chapters);
      if (!bigger) return { kind: 'record', text: `Your biggest ${noun} yet`, icon: 'star' };
      const back =
        noun === 'week'
          ? Math.round((r.period.start.getTime() - bigger.period.start.getTime()) / (7 * 86_400_000))
          : monthsBetween(bigger.period.start, r.period.start);
      if (back < (noun === 'week' ? 4 : 3)) return null;
      const m = MONTHS[bigger.period.start.getMonth()];
      const y = bigger.period.start.getFullYear();
      return {
        kind: 'record',
        text: `Your biggest ${noun} since ${y === now.getFullYear() ? m : `${m} ${y}`}`,
        icon: 'trending',
      };
    })(),
    (() => {
      const s = share(r.afterMidnight, r, HABIT_SHARE);
      return s == null ? null : { kind: 'nightOwl', text: `Night owl: ${s}% after midnight`, icon: 'moon' };
    })(),
    (() => {
      const s = share(r.beforeNine, r, HABIT_SHARE);
      return s == null ? null : { kind: 'earlyBird', text: `Early bird: ${s}% before 9 AM`, icon: 'sun' };
    })(),
    (() => {
      const top = r.topSeries[0];
      return top && top.chapters >= 10 && top.chapters / r.totals.chapters >= 0.5
        ? { kind: 'hooked', text: `Hooked on ${top.title}: ${top.chapters} chapters`, icon: 'heart' }
        : null;
    })(),
    (() => {
      const d = r.longestStreak;
      if (noun === 'week' && d === 7)
        return { kind: 'streak', text: 'Seven for seven: you read every day', icon: 'flame' };
      return d >= (noun === 'week' ? 4 : 7)
        ? { kind: 'streak', text: `${d} days in a row`, icon: 'flame' }
        : null;
    })(),
    (() => {
      const f = r.finished[0];
      if (!f) return null;
      if (r.finished.length > 1)
        return { kind: 'finisher', text: `Caught up on ${r.finished.length} series`, icon: 'check-circle' };
      return {
        kind: 'finisher',
        text: f.completed ? `Finished ${f.title}` : `All caught up on ${f.title}`,
        icon: 'check-circle',
      };
    })(),
    r.newSeries.length >= 3
      ? { kind: 'explorer', text: `Explorer: ${r.newSeries.length} new series`, icon: 'discover' }
      : null,
    (() => {
      if (noun !== 'week') return null;
      const s = share(r.weekend, r, WEEKEND_SHARE);
      return s == null
        ? null
        : { kind: 'weekend', text: `Weekend reader: ${s}% on Sat & Sun`, icon: 'calendar' };
    })(),
    (() => {
      const c = chaptersChange(r);
      if (c == null || !(r.totals.chapters >= MIN_CHAPTERS || r.previous.chapters >= MIN_CHAPTERS))
        return null;
      const pct = Math.round(Math.abs(c) * 100);
      if (c >= BIG_CHANGE) return { kind: 'change', text: `Up ${pct}% on last ${noun}`, icon: 'trending' };
      if (c <= -BIG_CHANGE && !r.inProgress)
        return { kind: 'change', text: `A quieter ${noun}: ${pct}% fewer chapters`, icon: 'sparkles' };
      return null;
    })(),
  ];
  const picked = rules.filter((x): x is Headline => x != null).slice(0, HEADLINE_LIMIT);
  return picked.length
    ? picked
    : [
        {
          kind: 'summary',
          text: `${plural(r.totals.chapters, 'chapter')} across ${r.totals.series} series`,
          icon: 'library',
        },
      ];
}

// MARK: share card

/** "+25%" / "−10%" as the recap numbers show a change. */
export const changeText = (c: number | null): string | undefined =>
  c == null ? undefined : `${c >= 0 ? '+' : '−'}${Math.round(Math.abs(c) * 100)}%`;

export function recapCard(r: Recap, now = new Date()): CardSpec {
  return {
    kicker: r.period.kind === 'week' ? 'My week in manga' : 'My month in manga',
    title: periodTitle(r.period, now),
    headline: r.headlines[0]?.text,
    numbers: [
      {
        value: String(r.totals.chapters),
        unit: r.totals.chapters === 1 ? 'chapter' : 'chapters',
        change: changeText(badge(r, chaptersChange(r))),
      },
      { value: duration(r.totals.time), unit: 'read', change: changeText(badge(r, timeChange(r))) },
      { value: String(r.totals.series), unit: 'series', change: changeText(badge(r, seriesChange(r))) },
    ],
    list: r.topSeries.map((s) => ({ name: s.title, value: `${s.chapters} ch` })),
    bars: r.days.map((d) => d.chapters),
    chips: r.genres.slice(0, 3).map((g) => g.name),
  };
}

/** The period a key names ("week-2026-W46", "month-2026-11"), or null. */
export function periodFromKey(key: string): RecapPeriod | null {
  let m = /^week-(\d{4})-W(\d{2})$/.exec(key);
  if (m) {
    // Jan 4 is always in ISO week 1.
    const week1 = startOfWeek(new Date(Number(m[1]), 0, 4));
    return periodContaining('week', addDays(week1, (Number(m[2]) - 1) * 7));
  }
  m = /^month-(\d{4})-(\d{2})$/.exec(key);
  return m ? periodContaining('month', new Date(Number(m[1]), Number(m[2]) - 1, 1)) : null;
}

// MARK: recap reminder (iOS `RecapReminder`)

/** How long after a month ends its card may still appear. */
export const MONTH_WINDOW_DAYS = 7;
export const SEEN_LIMIT = 24;

/**
 * The recap Home offers: once a week or month with reading has ended, until it is opened or dismissed (remembered per
 * period). Last month comes first in the week after it ends; otherwise last week.
 */
export function recapReady(readTimes: number[], now: Date, seen: Set<string>): RecapPeriod | null {
  const candidates: RecapPeriod[] = [];
  const month = periodPrevious(periodContaining('month', now));
  if (now < addDays(month.end, MONTH_WINDOW_DAYS)) candidates.push(month);
  candidates.push(periodPrevious(periodContaining('week', now)));
  return candidates.find((p) => !seen.has(p.key) && readTimes.some((t) => t > 0 && contains(p, t))) ?? null;
}

const SEEN_KEY = 'yorin.recaps.seen';

export function seenRecaps(): Set<string> {
  try {
    return new Set(
      (JSON.parse(localStorage.getItem(SEEN_KEY) ?? '[]') as unknown[]).filter(
        (k): k is string => typeof k === 'string',
      ),
    );
  } catch {
    return new Set();
  }
}

export function markRecapSeen(key: string) {
  try {
    const keys = [...seenRecaps()];
    if (keys.includes(key)) return;
    localStorage.setItem(SEEN_KEY, JSON.stringify([...keys, key].slice(-SEEN_LIMIT)));
  } catch {
    /* no storage: the card shows again */
  }
}
