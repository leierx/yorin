import { dayKey } from './dates';

/**
 * Active reading time in the reader (iOS `ReadingClock`). Time counts between page turns, at most `IDLE_LIMIT` after
 * the last one (put down, the window left open), and not while paused (the window away). Kept per local day, split at
 * midnight, until taken for saving.
 */
export const IDLE_LIMIT = 120_000;

export class ReadingClock {
  #last: number | null = null;
  #pending = new Map<string, number>();

  get lastActivity() {
    return this.#last;
  }

  /** A page turn: counts the time since the last one. */
  activity(now: number) {
    this.#accrue(now);
    this.#last = now;
  }

  /** The window went away or the reader closed: counts up to now and stops. */
  pause(now: number) {
    this.#accrue(now);
    this.#last = null;
  }

  /** The reader is back in front: counting starts again from now. */
  resume(now: number) {
    this.#last = now;
  }

  /** The time counted so far, by day, cleared. */
  take(): { day: string; timeRead: number }[] {
    const out = [...this.#pending].map(([day, timeRead]) => ({ day, timeRead }));
    this.#pending.clear();
    return out;
  }

  #accrue(now: number) {
    const last = this.#last;
    if (last == null || now <= last) return;
    let start = last;
    const end = Math.min(now, last + IDLE_LIMIT);
    while (start < end) {
      const d = new Date(start);
      const midnight = new Date(d.getFullYear(), d.getMonth(), d.getDate() + 1).getTime();
      const stop = Math.min(end, midnight);
      const key = dayKey(d);
      this.#pending.set(key, (this.#pending.get(key) ?? 0) + (stop - start));
      start = stop;
    }
  }
}
