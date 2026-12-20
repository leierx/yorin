import type { LibraryEntry, UpdatePreviewEntry } from '$lib/api/types';
import { trackStatusFrom } from './smart';

/**
 * "What gets updated" (iOS `LibraryUpdatePreview`): the titles a full library update checks, and the rest grouped by why
 * they are skipped, each with the setting behind it. The core decides (`yorin_core::library_update`); this groups and
 * words it.
 */

/** In precedence order: a title skipped for several reasons is listed under the first. */
export const skipReasons = [
  'excludedCategory',
  'notIncluded',
  'onlyFetchOnce',
  'completed',
  'trackerFinished',
  'hasUnread',
  'notStarted',
  'outsideRelease',
] as const;
export type SkipReason = (typeof skipReasons)[number];

export const reasonTitle: Record<SkipReason, string> = {
  excludedCategory: 'Excluded category',
  notIncluded: 'Not in included categories',
  onlyFetchOnce: 'Never updated',
  completed: 'Completed',
  trackerFinished: 'Completed or dropped on a tracker',
  hasUnread: 'Has unread chapters',
  notStarted: 'Not started',
  outsideRelease: 'No release expected today',
};

export const reasonExplanation: Record<SkipReason, string> = {
  excludedCategory: 'In a category excluded from library updates. Exclusions win over inclusions.',
  notIncluded: 'Library updates only check the categories you included, and these are in none of them.',
  onlyFetchOnce: 'Set to never update. Use "Always update" on a series to check it again.',
  completed: 'The source lists these as completed, so no new chapters are expected.',
  trackerFinished: 'You marked these completed or dropped on a tracker.',
  hasUnread: 'These still have unread chapters.',
  notStarted: "You haven't started reading these.",
  outsideRelease: 'Predict next release time is on, and none of these is expected to release today.',
};

/** The settings page that causes a skip (Settings › Library), if one does. */
export const reasonSetting: Record<SkipReason, { title: string; href: string } | null> = {
  excludedCategory: { title: 'Categories to update', href: '/settings/library' },
  notIncluded: { title: 'Categories to update', href: '/settings/library' },
  onlyFetchOnce: null,
  completed: { title: 'Library update settings', href: '/settings/library' },
  trackerFinished: { title: 'Library update settings', href: '/settings/library' },
  hasUnread: { title: 'Library update settings', href: '/settings/library' },
  notStarted: { title: 'Library update settings', href: '/settings/library' },
  outsideRelease: { title: 'Library update settings', href: '/settings/library' },
};

export type PreviewGroup = { reason: SkipReason; entries: UpdatePreviewEntry[] };
export type Preview = { willUpdate: UpdatePreviewEntry[]; skipped: PreviewGroup[] };

const byTitle = (a: UpdatePreviewEntry, b: UpdatePreviewEntry) =>
  a.entry.title.localeCompare(b.entry.title, undefined, { numeric: true, sensitivity: 'base' });

const isReason = (s: string | null): s is SkipReason => !!s && (skipReasons as readonly string[]).includes(s);

export function buildPreview(rows: UpdatePreviewEntry[]): Preview {
  const willUpdate: UpdatePreviewEntry[] = [];
  const groups = new Map<SkipReason, UpdatePreviewEntry[]>();
  for (const row of rows) {
    if (!isReason(row.skip)) willUpdate.push(row);
    else groups.set(row.skip, [...(groups.get(row.skip) ?? []), row]);
  }
  return {
    willUpdate: willUpdate.sort(byTitle),
    skipped: skipReasons
      .filter((r) => groups.has(r))
      .map((r) => ({ reason: r, entries: groups.get(r)!.sort(byTitle) })),
  };
}

export const skippedCount = (p: Preview) => p.skipped.reduce((n, g) => n + g.entries.length, 0);

/** "42 will be checked · 118 skipped". */
export const previewSummary = (p: Preview) =>
  `${p.willUpdate.length} will be checked · ${skippedCount(p)} skipped`;

const matches = (row: UpdatePreviewEntry, q: string) =>
  row.entry.title.toLowerCase().includes(q) || row.entry.sourceName.toLowerCase().includes(q);

/** Only rows whose title or source contains `query`, and the groups that still have some. */
export function matchingPreview(p: Preview, query: string): Preview {
  const q = query.trim().toLowerCase();
  if (!q) return p;
  return {
    willUpdate: p.willUpdate.filter((r) => matches(r, q)),
    skipped: p.skipped
      .map((g) => ({ reason: g.reason, entries: g.entries.filter((r) => matches(r, q)) }))
      .filter((g) => g.entries.length),
  };
}

/** The most settled tracker status of a title (iOS `TrackStatusBadge.summary`), or null. */
export function trackSummary(entry: Pick<LibraryEntry, 'tracks'>): number | null {
  let best: number | null = null;
  for (const t of entry.tracks ?? []) {
    const b = trackStatusFrom(t.syncId, t.status);
    if (b !== null && (best === null || b > best)) best = b;
  }
  return best;
}
