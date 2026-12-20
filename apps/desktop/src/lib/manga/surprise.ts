import type { LibraryEntry } from '$lib/api/types';
import { DAY } from './smart';
import { trackSummary } from './updatePreview';

/**
 * "Surprise me" (iOS `SurpriseLogic`): a random series worth starting or getting back to, favouring ones with more
 * chapters waiting.
 */
export type SurpriseReason =
  | { kind: 'planToRead' }
  /** Read before, then left for `days`. */
  | { kind: 'stalled'; days: number }
  | { kind: 'notStarted' };

export type SurpriseCandidate = { entry: LibraryEntry; reason: SurpriseReason };

export function reasonTitle(r: SurpriseReason): string {
  switch (r.kind) {
    case 'planToRead':
      return 'On your plan-to-read list';
    case 'stalled':
      return r.days >= 60
        ? `You stopped reading ${Math.floor(r.days / 30)} months ago`
        : `You haven't read it in ${r.days} days`;
    case 'notStarted':
      return 'In your library, never started';
  }
}

export const reasonIcon = (r: SurpriseReason) =>
  r.kind === 'planToRead' ? 'bookmark' : r.kind === 'stalled' ? 'clock' : 'sparkles';

/** More unread chapters, more likely; the boost levels off so huge series don't always win. */
export const weight = (c: SurpriseCandidate) => 1 + Math.sqrt(Math.min(c.entry.unread, 200)) * 3;

export const waiting = (unread: number) =>
  unread === 1 ? '1 chapter waiting' : `${unread} chapters waiting`;

/** Read before but not for `days`, with chapters still unread. Never-started series are not stalled. */
export function isStalled(e: Pick<LibraryEntry, 'lastRead' | 'unread'>, days: number, now: number): boolean {
  return days > 0 && e.lastRead > 0 && e.unread > 0 && now - e.lastRead >= days * DAY;
}

const COMPLETED = 4;
const DROPPED = 3;
const PLAN = 0;

/** Series with unread chapters that are planned on a tracker, stalled, or never started. */
export function surpriseCandidates(
  library: LibraryEntry[],
  stalledDays: number,
  now: number,
): SurpriseCandidate[] {
  const out: SurpriseCandidate[] = [];
  for (const entry of library) {
    if (entry.unread <= 0) continue;
    const status = trackSummary(entry);
    if (status === PLAN) {
      out.push({ entry, reason: { kind: 'planToRead' } });
      continue;
    }
    // Given up on, or done with on the tracker: not a good surprise.
    if (status === DROPPED || status === COMPLETED) continue;
    if (isStalled(entry, stalledDays, now)) {
      out.push({ entry, reason: { kind: 'stalled', days: Math.floor((now - entry.lastRead) / DAY) } });
    } else if (entry.readCount === 0 && entry.lastRead === 0) {
      out.push({ entry, reason: { kind: 'notStarted' } });
    }
  }
  return out;
}

/** A weighted random pick, skipping `excluding` unless nothing else is left. `random` is in [0, 1). */
export function pickSurprise(
  candidates: SurpriseCandidate[],
  excluding: ReadonlySet<number> = new Set(),
  random: () => number = Math.random,
): SurpriseCandidate | null {
  const fresh = candidates.filter((c) => !excluding.has(c.entry.id));
  const pool = fresh.length ? fresh : candidates;
  const total = pool.reduce((n, c) => n + weight(c), 0);
  if (total <= 0) return null;
  let target = random() * total;
  for (const c of pool) {
    target -= weight(c);
    if (target < 0) return c;
  }
  return pool[pool.length - 1] ?? null;
}
