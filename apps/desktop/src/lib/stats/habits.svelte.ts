import { settings } from '$lib/settings/settings.svelte';
import { activeGoal, GOAL_RANGE, lockActive, queueMode, withMetDay, type HabitPrefs } from './prefs';

export { GOAL_RANGE };

/** The old device-only goal (before habits synced): moved into the settings once. */
const LEGACY_KEY = 'yorin.habits.goal';

/** Reading habit settings (`settings.habits`) with the writes the screens make. */
export const habits = {
  get value(): HabitPrefs {
    return settings.value.habits;
  },
  get goal(): number | null {
    return activeGoal(settings.value.habits);
  },
  get queueMode() {
    return queueMode(settings.value.habits);
  },
  get lockActive() {
    return lockActive(settings.value.habits);
  },
  patch(patch: Partial<HabitPrefs>) {
    settings.set('habits', { ...settings.value.habits, ...patch });
  },
  setGoal(enabled: boolean, goal = settings.value.habits.dailyGoal) {
    habits.patch({
      goalEnabled: enabled,
      dailyGoal: Math.min(Math.max(Math.round(goal), GOAL_RANGE[0]), GOAL_RANGE[1]),
    });
  },
  /** Notes that the goal was met on `day`; true when that was new. */
  addMetDay(day: string): boolean {
    const days = settings.value.habits.metDays;
    if (days.includes(day)) return false;
    habits.patch({ metDays: withMetDay(days, day) });
    return true;
  },
  /** Moves the localStorage goal of the first stats release into the settings, once. */
  migrate() {
    const h = settings.value.habits;
    if (h.migrated) return;
    let patch: Partial<HabitPrefs> = { migrated: true };
    try {
      const raw = JSON.parse(localStorage.getItem(LEGACY_KEY) ?? 'null') as {
        enabled?: boolean;
        goal?: number;
      } | null;
      if (raw) {
        const goal =
          typeof raw.goal === 'number'
            ? Math.min(Math.max(Math.round(raw.goal), GOAL_RANGE[0]), GOAL_RANGE[1])
            : h.dailyGoal;
        patch = { ...patch, goalEnabled: raw.enabled === true, dailyGoal: goal };
      }
      localStorage.removeItem(LEGACY_KEY);
    } catch {
      /* no storage: nothing to move */
    }
    habits.patch(patch);
  },
};
