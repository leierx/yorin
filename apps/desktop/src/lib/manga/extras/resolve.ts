import { api } from '$lib/api';
import type { LibraryEntry } from '$lib/api/types';
import { nextToRead } from '../chapters';
import { byKey, nextInQueue, seriesKey } from '../personal';

/**
 * The titles for series keys (iOS `ResolvedSeries.load`): the library's first, then stored titles outside it (added
 * from browsing, or since taken out of the library). Keys that match nothing are left out.
 */
export async function resolveSeries(
  library: LibraryEntry[],
  keys: string[],
): Promise<Map<string, LibraryEntry>> {
  const found = byKey(library);
  const missing = [...new Set(keys)].filter((k) => !found.has(k));
  if (missing.length) {
    for (const [k, e] of byKey(await api.storedSeries(missing))) found.set(k, e);
  }
  return found;
}

export type QueueOffer = { entry: LibraryEntry; chapterId: number };

/**
 * What to offer when the reader reaches the end of `mangaId` (iOS `QueueNextOffer.load`): the next queued series
 * with chapters left, at its next chapter. Null when nothing else is queued or none has chapters left.
 */
export async function queueNextOffer(mangaId: number, queue: string[]): Promise<QueueOffer | null> {
  if (!queue.length) return null;
  const [me, library] = await Promise.all([api.manga(mangaId), api.library()]);
  const current = seriesKey({ sourceId: me.sourceId, url: me.url });
  if (!queue.some((k) => k !== current)) return null;
  const found = await resolveSeries(library, queue);
  const chapters = new Map<string, { entry: LibraryEntry; chapterId: number }>();
  for (const key of queue) {
    const entry = found.get(key);
    if (key === current || !entry) continue;
    const next = nextToRead(await api.chapters(entry.id));
    if (next && next.kind !== 'again') chapters.set(key, { entry, chapterId: next.chapter.id });
  }
  const key = nextInQueue(current, queue, (k) => chapters.has(k));
  return key ? (chapters.get(key) ?? null) : null;
}
