/** Local-calendar helpers shared by stats, habits and recaps (ports of the iOS `ReadingDay` / `Calendar` use). */

export const startOfDay = (d: Date): Date => new Date(d.getFullYear(), d.getMonth(), d.getDate());

export const addDays = (d: Date, n: number): Date => new Date(d.getFullYear(), d.getMonth(), d.getDate() + n);

const pad = (n: number, w = 2) => String(n).padStart(w, '0');

/** `YYYY-MM-DD` of a local day, as `reading_days` keys. */
export const dayKey = (d: Date): string =>
  `${pad(d.getFullYear(), 4)}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;

export const dayOf = (ms: number): Date => startOfDay(new Date(ms));

/** Monday of the week holding `d` (recaps use ISO weeks). */
export const startOfWeek = (d: Date): Date => addDays(startOfDay(d), -((d.getDay() + 6) % 7));

export const startOfMonth = (d: Date): Date => new Date(d.getFullYear(), d.getMonth(), 1);

/** ISO 8601 week-year and week number. */
export function isoWeek(d: Date): { year: number; week: number } {
  const thursday = addDays(startOfWeek(d), 3);
  const jan1 = new Date(thursday.getFullYear(), 0, 1);
  // Whole days (rounded, so a daylight saving hour never moves a week).
  const week = 1 + Math.floor(Math.round((thursday.getTime() - jan1.getTime()) / 86_400_000) / 7);
  return { year: thursday.getFullYear(), week };
}

/** Local midnights from `start` up to (not including) `end`. */
export function daysBetween(start: Date, end: Date): Date[] {
  const out: Date[] = [];
  for (let d = startOfDay(start); d < end; d = addDays(d, 1)) out.push(d);
  return out;
}

/** "1h 5m", "12m", "2d 3h": at most two units; under a minute reads "0m". */
export function duration(ms: number): string {
  if (ms < 60_000) return '0m';
  const minutes = Math.floor(ms / 60_000);
  const d = Math.floor(minutes / 1440);
  const h = Math.floor((minutes % 1440) / 60);
  const m = minutes % 60;
  const parts = [d && `${d}d`, h && `${h}h`, m && `${m}m`].filter(Boolean) as string[];
  return parts.slice(0, 2).join(' ');
}

export const plural = (n: number, one: string, many = `${one}s`) => `${n} ${n === 1 ? one : many}`;
