import type { Chapter } from '$lib/api/types';

/**
 * A personal reading pace from the reading history, after iOS `ReadingPace`: seconds per page as the median over
 * the most recent chapters (a median, so a chapter left open overnight or skipped through barely moves it), a
 * per-chapter median besides, and a default until there is enough history.
 */
export type PaceSample = { timeRead: number; lastPageRead: number; pagesLeft: number; read: boolean };

export type ReadingPace = { secondsPerPage: number; secondsPerChapter: number | null; isPersonal: boolean };

export const DEFAULT_SECONDS_PER_PAGE = 6;
export const RECENT_CHAPTERS = 30;
export const MINIMUM_SAMPLES = 3;
const PER_PAGE: [number, number] = [0.5, 120];
const PER_CHAPTER: [number, number] = [20, 3 * 3600];

export const fallbackPace: ReadingPace = {
  secondsPerPage: DEFAULT_SECONDS_PER_PAGE,
  secondsPerChapter: null,
  isPersonal: false,
};

export function median(values: number[]): number | null {
  if (!values.length) return null;
  const sorted = [...values].sort((a, b) => a - b);
  const mid = Math.floor(sorted.length / 2);
  return sorted.length % 2 === 0 ? (sorted[mid - 1]! + sorted[mid]!) / 2 : sorted[mid]!;
}

const within = (v: number, [lo, hi]: [number, number]) => v >= lo && v <= hi;

/** The pace from history samples, newest first (`timeRead` in ms). */
export function paceFrom(samples: PaceSample[]): ReadingPace {
  const recent = samples.slice(0, RECENT_CHAPTERS);
  const rates: number[] = [];
  for (const s of recent) {
    if (s.lastPageRead < 1 || s.timeRead <= 0) continue;
    const rate = s.timeRead / 1000 / (s.lastPageRead + 1);
    if (within(rate, PER_PAGE)) rates.push(rate);
  }
  const chapters = recent
    .filter((s) => s.read)
    .map((s) => s.timeRead / 1000)
    .filter((t) => within(t, PER_CHAPTER));
  const perPage = rates.length >= MINIMUM_SAMPLES ? median(rates) : null;
  return {
    secondsPerPage: perPage ?? DEFAULT_SECONDS_PER_PAGE,
    secondsPerChapter: chapters.length >= MINIMUM_SAMPLES ? median(chapters) : null,
    isPersonal: perPage !== null,
  };
}

/** Seconds to read `pages` pages; without a page count, the median chapter's time if known. */
export function paceSeconds(pace: ReadingPace, pages: number | null): number | null {
  if (pages === null) return pace.secondsPerChapter;
  return pages > 0 ? pages * pace.secondsPerPage : null;
}

/** "~6 min", "<1 min", "~1 h 10 min". */
export function paceLabel(seconds: number): string {
  const minutes = Math.round(seconds / 60);
  if (minutes < 1) return '<1 min';
  if (minutes < 60) return `~${minutes} min`;
  const hours = Math.floor(minutes / 60);
  const rest = minutes % 60;
  return rest === 0 ? `~${hours} h` : `~${hours} h ${rest} min`;
}

/** A chapter's page count from its progress, once it has been opened. */
export function knownPages(c: Pick<Chapter, 'lastPageRead' | 'pagesLeft'>): number | null {
  return c.lastPageRead > 0 || c.pagesLeft > 0 ? c.lastPageRead + 1 + c.pagesLeft : null;
}

/** The series' median page count, from the chapters that have one. */
export function medianPages(chapters: Pick<Chapter, 'lastPageRead' | 'pagesLeft'>[]): number | null {
  const m = median(chapters.map(knownPages).filter((n): n is number => n !== null && n > 0));
  return m === null ? null : Math.round(m);
}

/** The estimate for each unread chapter that has one, by chapter id: "~6 min", or "~3 min left" once started. */
export function chapterEstimates(
  chapters: Pick<Chapter, 'id' | 'read' | 'lastPageRead' | 'pagesLeft'>[],
  pace: ReadingPace,
): Map<string, string> {
  const median = medianPages(chapters);
  const out = new Map<string, string>();
  for (const c of chapters) {
    if (c.read) continue;
    const started = c.lastPageRead > 0;
    const pages = started ? c.pagesLeft : (knownPages(c) ?? median);
    if (pages === null || pages <= 0) continue;
    const seconds = paceSeconds(pace, pages);
    if (seconds === null) continue;
    const label = paceLabel(seconds);
    out.set(String(c.id), started ? `${label} left` : label);
  }
  return out;
}
