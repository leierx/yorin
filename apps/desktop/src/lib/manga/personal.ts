import type { LibraryEntry } from '$lib/api/types';

/**
 * Personal data: the reader's own 1-10 scores and notes, the binge queue and top lists (iOS
 * `App/Personal/PersonalStore.swift`, `BingeQueueLogic`). Series are named by `source\nurl` (`SyncMangaKey.stored`), which
 * means the same on every device where row ids don't. Kept in the desktop settings (`personal`), so folder sync and
 * backups carry them to other desktops; the phones keep theirs under their own settings keys, which desktop sync
 * does not read.
 */

/** A series as personal data names it. */
export type SeriesKey = string;
export const seriesKey = (e: Pick<LibraryEntry, 'sourceId' | 'url'>): SeriesKey => `${e.sourceId}\n${e.url}`;
export const parseSeriesKey = (key: SeriesKey): { source: string; url: string } | null => {
  const at = key.indexOf('\n');
  return at < 0 ? null : { source: key.slice(0, at), url: key.slice(at + 1) };
};

export const SCORES = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10] as const;
export const NOTE_LIMIT = 500;

export type PersonalRating = { score: number | null; note: string };
export type TopList = { id: string; name: string; series: SeriesKey[] };

export type PersonalData = {
  ratings: Record<SeriesKey, PersonalRating>;
  queue: SeriesKey[];
  lists: TopList[];
  /** Chapters a day per queued series (1 to 20), the reading plan's; kept as the phones write it. */
  dailyCounts: Record<SeriesKey, number>;
};

export const personalDefaults: PersonalData = { ratings: {}, queue: [], lists: [], dailyCounts: {} };

const isRating = (v: unknown): v is PersonalRating => {
  if (typeof v !== 'object' || v === null) return false;
  const r = v as Record<string, unknown>;
  return (
    (r.score === null || (typeof r.score === 'number' && SCORES.includes(r.score as never))) &&
    typeof r.note === 'string'
  );
};

const uniqueKeys = (v: unknown): SeriesKey[] =>
  Array.isArray(v)
    ? [...new Set(v.filter((k): k is string => typeof k === 'string' && k.includes('\n')))]
    : [];

/** Keeps what validates, field by field. */
export function sanitizePersonal(raw: unknown): PersonalData {
  const out: PersonalData = structuredClone(personalDefaults);
  if (typeof raw !== 'object' || raw === null) return out;
  const v = raw as Record<string, unknown>;
  if (typeof v.ratings === 'object' && v.ratings !== null) {
    for (const [k, r] of Object.entries(v.ratings as Record<string, unknown>)) {
      if (isRating(r) && !ratingEmpty(r))
        out.ratings[k] = { score: r.score, note: r.note.slice(0, NOTE_LIMIT) };
    }
  }
  out.queue = uniqueKeys(v.queue);
  if (Array.isArray(v.lists)) {
    for (const l of v.lists) {
      if (typeof l !== 'object' || l === null) continue;
      const o = l as Record<string, unknown>;
      if (typeof o.id === 'string' && typeof o.name === 'string' && o.name.trim()) {
        out.lists.push({ id: o.id, name: o.name.trim(), series: uniqueKeys(o.series) });
      }
    }
  }
  if (typeof v.dailyCounts === 'object' && v.dailyCounts !== null) {
    for (const [k, n] of Object.entries(v.dailyCounts as Record<string, unknown>)) {
      if (k.includes('\n') && typeof n === 'number' && Number.isInteger(n) && n >= 1 && n <= 20)
        out.dailyCounts[k] = n;
    }
  }
  return out;
}

export const ratingEmpty = (r: PersonalRating) => r.score === null && !r.note.trim();
export const ratingOf = (p: PersonalData, key: SeriesKey): PersonalRating =>
  p.ratings[key] ?? { score: null, note: '' };

export function withRating(p: PersonalData, key: SeriesKey, rating: PersonalRating): PersonalData {
  const ratings = { ...p.ratings };
  const next = { score: rating.score, note: rating.note.slice(0, NOTE_LIMIT) };
  if (ratingEmpty(next)) delete ratings[key];
  else ratings[key] = next;
  return { ...p, ratings };
}

// ── The binge queue and ordered lists ────────────────────────────────────────────────────────

/** `key` once, at the end. */
export const adding = <K>(list: K[], key: K): K[] => (list.includes(key) ? list : [...list, key]);
export const removing = <K>(list: K[], key: K): K[] => list.filter((k) => k !== key);
/** The item at `from` moved to index `to`. */
export function moving<K>(list: K[], from: number, to: number): K[] {
  if (from === to || from < 0 || from >= list.length) return list;
  const out = [...list];
  const [item] = out.splice(from, 1);
  out.splice(Math.max(0, Math.min(to, out.length)), 0, item!);
  return out;
}

/**
 * The series to offer after finishing `current`: the first one after it in the queue with chapters left, wrapping
 * around to the start; the first with chapters left when `current` isn't queued. Never `current` itself.
 */
export function nextInQueue<K>(current: K, queue: K[], hasChaptersLeft: (k: K) => boolean): K | null {
  const at = queue.indexOf(current);
  const start = at < 0 ? 0 : at + 1;
  const ordered = [...queue.slice(start), ...queue.slice(0, start)];
  return ordered.find((k) => k !== current && hasChaptersLeft(k)) ?? null;
}

export const withQueue = (p: PersonalData, queue: SeriesKey[]): PersonalData => ({ ...p, queue });

// ── Top lists ────────────────────────────────────────────────────────────────────────────────

export function newList(name: string, series: SeriesKey[] = []): TopList {
  return { id: crypto.randomUUID(), name: name.trim(), series };
}

/** Adds `list`, or replaces the one with its id. */
export function savedList(p: PersonalData, list: TopList): PersonalData {
  const exists = p.lists.some((l) => l.id === list.id);
  return { ...p, lists: exists ? p.lists.map((l) => (l.id === list.id ? list : l)) : [...p.lists, list] };
}

export const deletedList = (p: PersonalData, id: string): PersonalData => ({
  ...p,
  lists: p.lists.filter((l) => l.id !== id),
});

/** Puts the series on the list, or takes it off when it is already there. */
export function toggledInList(p: PersonalData, listId: string, key: SeriesKey): PersonalData {
  const list = p.lists.find((l) => l.id === listId);
  if (!list) return p;
  return savedList(p, {
    ...list,
    series: list.series.includes(key) ? removing(list.series, key) : adding(list.series, key),
  });
}

/** Library entries by series key (the first when two share one). */
export function byKey(entries: LibraryEntry[]): Map<SeriesKey, LibraryEntry> {
  const m = new Map<SeriesKey, LibraryEntry>();
  for (const e of entries) {
    const k = seriesKey(e);
    if (!m.has(k)) m.set(k, e);
  }
  return m;
}
