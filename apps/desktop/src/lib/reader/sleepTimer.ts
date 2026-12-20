/**
 * The reader's sleep timer, after iOS `SleepTimerState`: off, or set for some minutes with a deadline; once the
 * deadline passes it fires once, until the reader says they are still reading (which starts the same timer
 * again) or turns it off. "After this chapter" fires when a chapter's end is reached instead of on a clock.
 * Pure: the caller passes `now` (ms).
 */
export const SLEEP_CHOICES = [0, 15, 30, 45, 60] as const;
/** "Stop after this chapter". */
export const SLEEP_CHAPTER_END = -1;

export type SleepTimer = {
  /** 0 off, -1 after this chapter, else minutes. */
  minutes: number;
  deadline: number | null;
  /** Fired and waiting for the reader ("Still reading?"). */
  fired: boolean;
};

export const sleepOff = (): SleepTimer => ({ minutes: 0, deadline: null, fired: false });

export const sleepIsOn = (t: SleepTimer) => t.minutes !== 0;
export const sleepUntilChapterEnd = (t: SleepTimer) => t.minutes === SLEEP_CHAPTER_END;

export function sleepSet(minutes: number, now: number): SleepTimer {
  const m = minutes === SLEEP_CHAPTER_END ? minutes : Math.max(Math.round(minutes), 0);
  return { minutes: m, fired: false, deadline: m > 0 ? now + m * 60_000 : null };
}

/** Seconds left, null when off or fired. */
export function sleepRemaining(t: SleepTimer, now: number): number | null {
  return t.deadline === null ? null : Math.max(0, (t.deadline - now) / 1000);
}

export function sleepIsDue(t: SleepTimer, now: number): boolean {
  return !t.fired && t.deadline !== null && now >= t.deadline;
}

/** Fires when due; returns the new state or null when nothing happened. */
export function sleepFire(t: SleepTimer, now: number): SleepTimer | null {
  return sleepIsDue(t, now) ? { ...t, fired: true, deadline: null } : null;
}

/** Fires the "after this chapter" timer when a chapter's end is reached. */
export function sleepFireAtChapterEnd(t: SleepTimer): SleepTimer | null {
  return sleepUntilChapterEnd(t) && !t.fired ? { ...t, fired: true } : null;
}

/** Still reading: the same timer starts again; "after this chapter" turns off (the next chapter is the reader's choice). */
export function sleepResume(t: SleepTimer, now: number): SleepTimer {
  return sleepSet(sleepUntilChapterEnd(t) ? 0 : t.minutes, now);
}

export function sleepTitle(minutes: number): string {
  return minutes === SLEEP_CHAPTER_END ? 'After this chapter' : minutes > 0 ? `${minutes} min` : 'Off';
}

/** "12 min left", "Less than a minute left", "Stops after this chapter", or the choice's title when not running. */
export function sleepStatus(t: SleepTimer, now: number): string {
  if (sleepUntilChapterEnd(t) && !t.fired) return 'Stops after this chapter';
  const remaining = sleepRemaining(t, now);
  if (remaining === null) return sleepTitle(t.minutes);
  return remaining < 60 ? 'Less than a minute left' : `${Math.ceil(remaining / 60)} min left`;
}
