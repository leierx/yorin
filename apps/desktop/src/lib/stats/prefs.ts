/**
 * Reading habit settings (iOS `HabitSettings`). The whole group is device storage in the desktop settings file; the
 * synced parts reach folder sync under the phones' own keys (`habits_*`, `personal_binge_daily_counts`) through
 * `src-tauri/src/desktop_settings.rs`, so it is not exported as `desktop.habits`.
 */
export const GOAL_RANGE = [1, 50] as const;

export type GoalMode = 'number' | 'queue';

export type HabitPrefs = {
  /** `habits_daily_goal_enabled`. */
  goalEnabled: boolean;
  /** `habits_daily_goal`: chapters a day. */
  dailyGoal: number;
  /** `habits_reader_toast`: the reader's "Chapter 7 today" note. */
  readerToast: boolean;
  /** `habits_pick_up_again`: Home's row of series left a while. */
  pickUpAgain: boolean;
  /** `habits_goal_mode`. */
  goalMode: GoalMode;
  /** `habits_reading_lock`. */
  readingLock: boolean;
  /** `habits_met_days`: local dates the goal was met; only grows, sorted. */
  metDays: string[];
  /** Device-only: the lock is open until this instant (`habits_lock_unlocked_until`). */
  unlockedUntil: number | null;
  /** Device-only: when "Forgot PIN" was asked (`habits_lock_reset_requested_at`). */
  resetRequestedAt: number | null;
  /** Device-only: catch-up banners hidden, by manga id, at the last read they were hidden at. */
  catchUpHidden: Record<string, number>;
  /** Device-only: the one-time move of the old localStorage goal has been done. */
  migrated: boolean;
};

export const habitDefaults: HabitPrefs = {
  goalEnabled: false,
  dailyGoal: 5,
  readerToast: true,
  pickUpAgain: true,
  goalMode: 'number',
  readingLock: false,
  metDays: [],
  unlockedUntil: null,
  resetRequestedAt: null,
  catchUpHidden: {},
  migrated: false,
};

const num = (v: unknown): number | null => (typeof v === 'number' && Number.isFinite(v) ? v : null);

export function sanitizeHabits(raw: unknown): HabitPrefs {
  const out: HabitPrefs = structuredClone(habitDefaults);
  if (typeof raw !== 'object' || raw === null) return out;
  const v = raw as Record<string, unknown>;
  if (typeof v.goalEnabled === 'boolean') out.goalEnabled = v.goalEnabled;
  const goal = num(v.dailyGoal);
  if (goal != null && goal >= GOAL_RANGE[0] && goal <= GOAL_RANGE[1]) out.dailyGoal = Math.round(goal);
  if (typeof v.readerToast === 'boolean') out.readerToast = v.readerToast;
  if (typeof v.pickUpAgain === 'boolean') out.pickUpAgain = v.pickUpAgain;
  out.goalMode = v.goalMode === 'queue' ? 'queue' : 'number';
  if (typeof v.readingLock === 'boolean') out.readingLock = v.readingLock;
  if (Array.isArray(v.metDays)) {
    out.metDays = [
      ...new Set(
        v.metDays.filter((d): d is string => typeof d === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(d)),
      ),
    ].sort();
  }
  out.unlockedUntil = num(v.unlockedUntil);
  out.resetRequestedAt = num(v.resetRequestedAt);
  if (typeof v.catchUpHidden === 'object' && v.catchUpHidden !== null) {
    for (const [k, t] of Object.entries(v.catchUpHidden as Record<string, unknown>)) {
      const n = num(t);
      if (n != null) out.catchUpHidden[k] = n;
    }
  }
  if (typeof v.migrated === 'boolean') out.migrated = v.migrated;
  return out;
}

/** The daily goal when it is on. */
export const activeGoal = (h: HabitPrefs): number | null => (h.goalEnabled ? h.dailyGoal : null);
/** The goal is the Binge queue's plan. */
export const queueMode = (h: HabitPrefs): boolean => h.goalEnabled && h.goalMode === 'queue';
/** The lock is on and has a goal to wait for. */
export const lockActive = (h: HabitPrefs): boolean => h.goalEnabled && h.readingLock;
/** Nothing of the reading plan is in use. */
export const allOff = (h: HabitPrefs): boolean => !h.goalEnabled && !h.readingLock;

/** `metDays` with `day` added (a union; the list only grows), or the same list when it was there. */
export const withMetDay = (days: string[], day: string): string[] =>
  days.includes(day) ? days : [...days, day].sort();
