/**
 * The reading plan's pure logic (`contracts/fixtures/reading-plan/README.md`, cases in `logic-cases.json`
 * › `readingPlan`): daily counts, plan progress, local days, the streak, the lock and the PIN rules. Times are
 * milliseconds; days are local dates (`YYYY-MM-DD`) in `timeZone` (the device's when omitted).
 */

export const DAY_MS = 86_400_000;

/** A stored count as read: below 1 or absent is not in today's plan, above 20 is 20. */
export function dailyCount(raw: number | null | undefined): number | null {
  if (raw == null || !Number.isFinite(raw) || raw < 1) return null;
  return Math.min(Math.trunc(raw), 20);
}

export type QueueEntry = { series: string; dailyCount?: number | null; left: number };
export type FinishedToday = { series: string; chapter: string };
export type PlanRowData = { series: string; done: number; target: number };
export type PlanProgress = {
  rows: PlanRowData[];
  skipped: string[];
  done: number;
  target: number;
  met: boolean;
};

export function planProgress(queue: QueueEntry[], finishedToday: FinishedToday[]): PlanProgress {
  const chapters = new Map<string, Set<string>>();
  for (const f of finishedToday) {
    const set = chapters.get(f.series) ?? new Set<string>();
    set.add(f.chapter);
    chapters.set(f.series, set);
  }
  const rows: PlanRowData[] = [];
  const skipped: string[] = [];
  for (const entry of queue) {
    const count = dailyCount(entry.dailyCount);
    if (count == null) continue;
    const read = chapters.get(entry.series)?.size ?? 0;
    const target = Math.min(count, read + Math.max(entry.left, 0));
    if (target === 0) {
      skipped.push(entry.series);
      continue;
    }
    rows.push({ series: entry.series, done: Math.min(read, target), target });
  }
  const done = rows.reduce((a, r) => a + r.done, 0);
  const target = rows.reduce((a, r) => a + r.target, 0);
  return { rows, skipped, done, target, met: target > 0 && rows.every((r) => r.done === r.target) };
}

const formatters = new Map<string, Intl.DateTimeFormat>();
function formatter(timeZone?: string) {
  const k = timeZone ?? '';
  let f = formatters.get(k);
  if (!f) {
    f = new Intl.DateTimeFormat('en-CA', { timeZone, year: 'numeric', month: '2-digit', day: '2-digit' });
    formatters.set(k, f);
  }
  return f;
}

/** The local date of an instant, `YYYY-MM-DD`. */
export function localDay(at: number, timeZone?: string): string {
  const parts = formatter(timeZone).formatToParts(new Date(at));
  const get = (t: string) => parts.find((p) => p.type === t)?.value ?? '';
  return `${get('year').padStart(4, '0')}-${get('month')}-${get('day')}`;
}

/** Whole days between two `YYYY-MM-DD` dates. */
function dayNumber(day: string): number {
  const [y, m, d] = day.split('-').map(Number);
  return Math.round(Date.UTC(y!, m! - 1, d!) / DAY_MS);
}

export type Streak = { current: number; longest: number };

export function streak(now: number, timeZone: string | undefined, metDays: string[]): Streak {
  const today = dayNumber(localDay(now, timeZone));
  const days = [...new Set(metDays)]
    .filter((d) => /^\d{4}-\d{2}-\d{2}$/.test(d))
    .map(dayNumber)
    .filter((n) => n <= today)
    .sort((a, b) => a - b);
  let longest = 0;
  let run = 0;
  let prev: number | null = null;
  for (const n of days) {
    run = prev !== null && n === prev + 1 ? run + 1 : 1;
    longest = Math.max(longest, run);
    prev = n;
  }
  const set = new Set(days);
  let day = set.has(today) ? today : set.has(today - 1) ? today - 1 : null;
  let current = 0;
  while (day !== null && set.has(day)) {
    current++;
    day--;
  }
  return { current, longest };
}

export type LockState = 'open' | 'locked' | 'unlocked';

export function lockState(input: {
  now: number;
  lockOn: boolean;
  goalMet: boolean;
  unlockedUntil: number | null;
  inChapter: boolean;
}): LockState {
  if (!input.lockOn || !input.goalMet) return 'open';
  if (input.unlockedUntil != null && input.now < input.unlockedUntil) return 'unlocked';
  return input.inChapter ? 'open' : 'locked';
}

/** The first instant whose local date is after today's (not `now + 24h`). */
export function unlockUntil(now: number, timeZone?: string): number {
  const today = localDay(now, timeZone);
  let lo = now;
  let hi = now + 49 * 3_600_000;
  while (hi - lo > 1) {
    const mid = Math.floor((lo + hi) / 2);
    if (localDay(mid, timeZone) > today) hi = mid;
    else lo = mid;
  }
  return hi;
}

export function pinReset(
  requestedAt: number,
  now: number,
): { readyAt: number; ready: boolean; remainingMs: number } {
  const readyAt = requestedAt + DAY_MS;
  return { readyAt, ready: now >= readyAt, remainingMs: Math.min(Math.max(readyAt - now, 0), DAY_MS) };
}

/** 4 to 6 ASCII digits. */
export const pinValid = (pin: string): boolean => /^[0-9]{4,6}$/.test(pin);

/** The series' counts as the settings key holds them: sorted keys, only series still in the queue. */
export function countsJson(counts: Record<string, number>, queue: string[]): string {
  const out: Record<string, number> = {};
  for (const k of [...queue].sort()) {
    const c = dailyCount(counts[k]);
    if (c != null) out[k] = c;
  }
  return JSON.stringify(out);
}

/** "You stopped at Ch. 84 · 23 new since": a series left for `days` or more that has unread chapters. */
export const CATCH_UP_DAYS = 30;
export function catchUpDue(input: {
  lastRead: number;
  unread: number;
  now: number;
  hiddenAt?: number | null;
}): boolean {
  if (input.unread <= 0 || input.lastRead <= 0) return false;
  if (input.hiddenAt === input.lastRead) return false;
  return input.now - input.lastRead >= CATCH_UP_DAYS * DAY_MS;
}
