import { api } from '$lib/api';
import { personal } from '$lib/manga/personal.svelte';
import { addDays, dayKey, startOfDay } from './dates';
import { habits } from './habits.svelte';
import { habitSummary } from './habits';
import { dailyCount, localDay, planProgress, streak, type Streak } from './plan';
import { queueMode } from './prefs';

/** The Binge queue (`personal.queue`, kept by the library extras): series keys `source\nurl`, in order. */
export const queueKeys = (): string[] => personal.queue;

export type PlanRow = {
  key: string;
  mangaId: number;
  title: string;
  thumbnailUrl: string | null;
  done: number;
  target: number;
  nextChapterId: number | null;
};

/**
 * Today's reading plan and streak (iOS `HabitPlan`): worked out from the goal, the Binge queue, the chapters finished
 * today and the days met. Read again whenever a chapter is finished or a screen showing it appears.
 */
class TodayState {
  rows = $state<PlanRow[]>([]);
  skipped = $state<string[]>([]);
  done = $state(0);
  target = $state(0);
  goalMet = $state(false);
  streak = $state<Streak>({ current: 0, longest: 0 });
  /** Chapters finished today, whatever the plan. */
  today = $state(0);
  day = $state('');
  loaded = $state(false);
  /** Series the reader chose to keep reading today, so the nudge leaves them alone. */
  keptReading = $state<string[]>([]);

  get fraction() {
    return this.target > 0 ? Math.min(this.done / this.target, 1) : 0;
  }

  keepReading(key: string) {
    if (!this.keptReading.includes(key)) this.keptReading = [...this.keptReading, key];
  }

  row(key: string): PlanRow | undefined {
    return this.rows.find((r) => r.key === key);
  }

  /** The first row after `key` still short of its count, wrapping round; never `key` itself. */
  nextRow(key: string): PlanRow | null {
    const i = this.rows.findIndex((r) => r.key === key);
    const ordered = i < 0 ? this.rows : [...this.rows.slice(i + 1), ...this.rows.slice(0, i)];
    return ordered.find((r) => r.key !== key && r.done < r.target && r.nextChapterId != null) ?? null;
  }

  async refresh(now = Date.now()) {
    const h = habits.value;
    const day = localDay(now);
    if (this.day !== day) this.keptReading = [];
    if (!h.goalEnabled) {
      Object.assign(this, {
        rows: [],
        skipped: [],
        done: 0,
        target: 0,
        goalMet: false,
        streak: { current: 0, longest: 0 },
        day,
        loaded: true,
      });
      return;
    }
    const data = await api.stats();
    const times = data.finishes.map((f) => f.finishedAt);
    const summary = habitSummary(times, new Date(now), h.dailyGoal);
    this.today = summary.today;
    if (queueMode(h)) await this.#plan(now);
    else {
      this.rows = [];
      this.skipped = [];
      this.done = summary.today;
      this.target = summary.goal ?? 0;
      this.goalMet = summary.goal != null && summary.today >= summary.goal;
    }
    if (this.goalMet) habits.addMetDay(day);
    // A local accumulator, not reactive state.
    // eslint-disable-next-line svelte/prefer-svelte-reactivity
    const met = new Set(habits.value.metDays);
    if (!queueMode(h) && summary.goal != null) {
      // Number mode counts every day whose chapters reached the goal, as it always has.
      for (const [start, count] of summary.perDay)
        if (count >= summary.goal) met.add(dayKey(new Date(start)));
    }
    this.streak = streak(now, undefined, [...met]);
    this.day = day;
    this.loaded = true;
  }

  async #plan(now: number) {
    const counts = personal.data.dailyCounts;
    const keys = queueKeys().filter((k) => dailyCount(counts[k]) != null);
    const series = new Map((await api.planSeries(keys)).map((s) => [s.key, s]));
    const start = startOfDay(new Date(now));
    const finishes = await api.planFinishes(start.getTime(), addDays(start, 1).getTime());
    const progress = planProgress(
      keys.map((k) => ({ series: k, dailyCount: counts[k], left: series.get(k)?.unread ?? 0 })),
      finishes,
    );
    this.rows = progress.rows.flatMap((r) => {
      const s = series.get(r.series);
      return s
        ? [
            {
              key: r.series,
              mangaId: s.mangaId,
              title: s.title,
              thumbnailUrl: s.thumbnailUrl,
              done: r.done,
              target: r.target,
              nextChapterId: s.nextChapterId,
            },
          ]
        : [];
    });
    this.skipped = progress.skipped;
    this.done = progress.done;
    this.target = progress.target;
    this.goalMet = progress.met;
  }
}

export const todayState = new TodayState();
