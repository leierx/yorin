import { addDays, dayKey, dayOf, daysBetween, startOfDay, startOfWeek } from './dates';

/** A chapter's first finish with its series (iOS `ChapterFinish`). */
export type Finish = {
  chapterId: number;
  mangaId: number;
  mangaTitle: string;
  finishedAt: number;
  chapterName: string;
  chapterNumber: number;
};

/** Consecutive days with reading ending today, or yesterday while today is still open. */
export function streak(readDays: Set<number>, today: Date): number {
  let day = startOfDay(today);
  if (!readDays.has(day.getTime())) {
    const y = addDays(day, -1);
    if (!readDays.has(y.getTime())) return 0;
    day = y;
  }
  let n = 0;
  while (readDays.has(day.getTime())) {
    n++;
    day = addDays(day, -1);
  }
  return n;
}

export type HabitSummary = {
  perDay: Map<number, number>;
  today: number;
  goal: number | null;
  goalStreak: number;
  /** Plain reading streak (any chapter counts). */
  readStreak: number;
  bestStreak: number;
};

export function longestRun(readDays: Set<number>): number {
  const sorted = [...readDays].sort((a, b) => a - b);
  let best = 0;
  let run = 0;
  let prev: Date | null = null;
  for (const t of sorted) {
    const d = new Date(t);
    run = prev && addDays(prev, 1).getTime() === t ? run + 1 : 1;
    best = Math.max(best, run);
    prev = d;
  }
  return best;
}

export function habitSummary(finishTimes: number[], now: Date, goal: number | null): HabitSummary {
  const perDay = new Map<number, number>();
  for (const t of finishTimes) {
    const k = dayOf(t).getTime();
    perDay.set(k, (perDay.get(k) ?? 0) + 1);
  }
  const day = startOfDay(now);
  const g = goal == null ? null : Math.max(goal, 1);
  const all = new Set(perDay.keys());
  const met = g == null ? new Set<number>() : new Set([...perDay].filter(([, n]) => n >= g).map(([k]) => k));
  return {
    perDay,
    today: perDay.get(day.getTime()) ?? 0,
    goal: g,
    goalStreak: g == null ? 0 : streak(met, day),
    readStreak: streak(all, day),
    bestStreak: longestRun(all),
  };
}

/** Columns of up to seven days, oldest first, the last holding today, starting on Monday; no future days. */
export function heatmapWeeks(count: number, today: Date): Date[][] {
  const day = startOfDay(today);
  const thisWeek = startOfWeek(day);
  return Array.from({ length: count }, (_, i) => {
    const start = addDays(thisWeek, -7 * (count - 1 - i));
    return Array.from({ length: 7 }, (_, j) => addDays(start, j)).filter((d) => d <= day);
  });
}

/** 0 for nothing read, then 1 to 4 by how many chapters. */
export function heatLevel(chapters: number): 0 | 1 | 2 | 3 | 4 {
  if (chapters < 1) return 0;
  if (chapters === 1) return 1;
  if (chapters <= 3) return 2;
  if (chapters <= 6) return 3;
  return 4;
}

export type DayTotal = { date: Date; chapters: number; time: number };

export function longestStreak(days: DayTotal[]): number {
  let best = 0;
  let run = 0;
  for (const d of days) {
    run = d.chapters > 0 ? run + 1 : 0;
    best = Math.max(best, run);
  }
  return best;
}

export function busiestDay(days: DayTotal[]): DayTotal | null {
  let best: DayTotal | null = null;
  for (const d of days) if (d.chapters > 0 && (!best || d.chapters > best.chapters)) best = d;
  return best;
}

export type YearReview = {
  year: number;
  chapters: number;
  time: number;
  seriesCount: number;
  topSeries: { mangaId: number; title: string; chapters: number }[];
  longestStreak: number;
  activeDays: number;
  busiestDay: DayTotal | null;
};

/** Chapters, active time (falling back to the history's), top series, longest run and busiest day of a year. */
export function yearReview(
  year: number,
  finishes: Finish[],
  times: Map<string, number>,
  historyTime: number,
): YearReview {
  const inYear = finishes.filter((f) => new Date(f.finishedAt).getFullYear() === year);
  const prefix = `${String(year).padStart(4, '0')}-`;
  let measured = 0;
  for (const [k, v] of times) if (k.startsWith(prefix)) measured += v;
  const per = new Map<number, { mangaId: number; title: string; chapters: number }>();
  const perDay = new Map<number, number>();
  for (const f of inYear) {
    const s = per.get(f.mangaId) ?? { mangaId: f.mangaId, title: f.mangaTitle, chapters: 0 };
    s.chapters++;
    per.set(f.mangaId, s);
    const k = dayOf(f.finishedAt).getTime();
    perDay.set(k, (perDay.get(k) ?? 0) + 1);
  }
  const days = daysBetween(new Date(year, 0, 1), new Date(year + 1, 0, 1)).map((date) => ({
    date,
    chapters: perDay.get(date.getTime()) ?? 0,
    time: times.get(dayKey(date)) ?? 0,
  }));
  return {
    year,
    chapters: inYear.length,
    time: measured > 0 ? measured : historyTime,
    seriesCount: per.size,
    topSeries: [...per.values()]
      .sort((a, b) => b.chapters - a.chapters || a.title.localeCompare(b.title, undefined, { numeric: true }))
      .slice(0, 5),
    longestStreak: longestStreak(days),
    activeDays: perDay.size,
    busiestDay: busiestDay(days),
  };
}

/** The reader's note after a chapter: "Chapter 7 today · 3 left to goal". */
export function toastText(today: number, goal: number | null): string {
  const count = `Chapter ${today} today`;
  if (goal == null) return count;
  if (today < goal) return `${count} · ${goal - today} left to goal`;
  return today === goal ? `${count} · Goal reached` : count;
}
