import { api } from '$lib/api';
import { habits } from './habits.svelte';
import { lockState, pinReset, unlockUntil, type LockState } from './plan';
import { todayState } from './today.svelte';

/** Where the reading lock stands right now (iOS `ReadingLock`): open, locked, or unlocked for the rest of the day. */
export async function currentLock(now = Date.now()): Promise<LockState> {
  if (!habits.lockActive) return 'open';
  await todayState.refresh(now);
  return lockState({
    now,
    lockOn: habits.lockActive,
    goalMet: todayState.goalMet,
    unlockedUntil: habits.value.unlockedUntil,
    inChapter: false,
  });
}

/** A correct PIN opens reading until the next local midnight. */
export async function unlockWithPin(pin: string, now = Date.now()): Promise<boolean> {
  if (!(await api.pin.check(pin))) return false;
  habits.patch({ unlockedUntil: unlockUntil(now) });
  return true;
}

/** "Forgot PIN": starts the 24-hour wait, or finishes it (the lock turns off, PIN and reset cleared). */
export async function requestReset(now = Date.now()): Promise<{ ready: boolean; remainingMs: number }> {
  const asked = habits.value.resetRequestedAt;
  if (asked == null) {
    habits.patch({ resetRequestedAt: now });
    return { ready: false, remainingMs: pinReset(now, now).remainingMs };
  }
  const reset = pinReset(asked, now);
  if (reset.ready) {
    await api.pin.clear();
    habits.patch({ readingLock: false, unlockedUntil: null, resetRequestedAt: null });
  }
  return reset;
}

export const cancelReset = () => habits.patch({ resetRequestedAt: null });
