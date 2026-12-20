import { api } from '$lib/api';
import { fallbackPace, paceFrom, paceLabel, paceSeconds, type ReadingPace } from './readingPace';

/** The personal reading pace, read from the reading history (iOS `ReadingPaceStore`). */
class PaceStore {
  pace = $state<ReadingPace>(fallbackPace);

  /** Reads the history again; a failure keeps the pace as it was. */
  async refresh() {
    try {
      this.pace = paceFrom(await api.readingPaceSamples());
    } catch {
      // The estimates are a nicety; leave them as they were.
    }
  }

  /** "~6 min" for a chapter of `pages` pages, or null. */
  label(pages: number | null): string | null {
    const s = paceSeconds(this.pace, pages);
    return s === null ? null : paceLabel(s);
  }
}

export const readingPace = new PaceStore();
