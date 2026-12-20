<script lang="ts">
  import { goto } from '$app/navigation';
  import Button from '$lib/ds/components/Button.svelte';
  import ProgressRing from '$lib/ds/components/ProgressRing.svelte';
  import Sheet from '$lib/ds/components/Sheet.svelte';
  import Toggle from '$lib/ds/components/Toggle.svelte';
  import { clock } from '$lib/manga/format';
  import { readerHref } from '$lib/manga/stores.svelte';
  import type { StatsInput } from './data';
  import { timeOn } from './data';
  import { addDays, dayKey, duration, plural, startOfDay } from './dates';
  import { GOAL_RANGE, habits } from './habits.svelte';
  import { habitSummary, heatLevel, heatmapWeeks } from './habits';
  import Panel from './Panel.svelte';
  import VBars from './VBars.svelte';

  /** The habit cards: today and the streak, the reading calendar (a day opens its chapters) and time per day. */
  let { input, now = new Date() }: { input: StatsInput; now?: Date } = $props();

  const WEEKS = 26;
  const CHART_DAYS = 14;
  const summary = $derived(
    habitSummary(
      input.finishes.map((f) => f.finishedAt),
      now,
      habits.goal,
    ),
  );
  const weeks = $derived(heatmapWeeks(WEEKS, now));
  const today = $derived(startOfDay(now));
  const levelOf = (d: Date) => heatLevel(summary.perDay.get(d.getTime()) ?? 0);
  const monthLabels = $derived(
    weeks.map((w, i) => {
      const first = w[0];
      const prev = weeks[i - 1]?.[0];
      return first && (!prev || prev.getMonth() !== first.getMonth())
        ? first.toLocaleDateString('en-GB', { month: 'short' })
        : '';
    }),
  );
  const days14 = $derived(
    Array.from({ length: CHART_DAYS }, (_, i) => {
      const d = addDays(today, -(CHART_DAYS - 1 - i));
      const min = timeOn(input.times, d) / 60_000;
      return {
        label: String(d.getDate()),
        value: min,
        title: `${d.toLocaleDateString('en-GB', { day: 'numeric', month: 'short' })}: ${duration(min * 60_000)}`,
      };
    }),
  );
  const progress = $derived(summary.goal ? Math.min(summary.today / summary.goal, 1) : 0);

  let openDay = $state<Date | null>(null);
  let sheet = $state(false);
  const groups = $derived.by(() => {
    if (!openDay) return [];
    const start = openDay.getTime();
    const end = addDays(openDay, 1).getTime();
    // A local accumulator inside the derived, not reactive state.
    // eslint-disable-next-line svelte/prefer-svelte-reactivity
    const per = new Map<number, { mangaId: number; title: string; chapters: typeof input.finishes }>();
    for (const f of input.finishes) {
      if (f.finishedAt < start || f.finishedAt >= end) continue;
      const g = per.get(f.mangaId) ?? { mangaId: f.mangaId, title: f.mangaTitle, chapters: [] };
      g.chapters.push(f);
      per.set(f.mangaId, g);
    }
    return [...per.values()];
  });
  function show(d: Date) {
    openDay = d;
    sheet = true;
  }
</script>

<Panel title="Reading today" icon="flame">
  <div class="today">
    <ProgressRing
      value={summary.goal ? progress : summary.today > 0 ? 1 : 0}
      size={64}
      stroke={6}
      label="Today's progress"
    >
      <span class="num">{summary.today}</span>
    </ProgressRing>
    <div class="facts">
      <strong>{plural(summary.today, 'chapter')} today</strong>
      <span class="t-2">
        {#if summary.goal}
          {summary.today >= summary.goal
            ? 'Goal reached'
            : `${summary.goal - summary.today} left to your goal of ${summary.goal}`}
        {:else}
          No daily goal set
        {/if}
      </span>
    </div>
    <dl>
      <div>
        <dt class="t-caption t-2">Streak</dt>
        <dd>{plural(summary.readStreak, 'day')}</dd>
      </div>
      <div>
        <dt class="t-caption t-2">Best</dt>
        <dd>{plural(summary.bestStreak, 'day')}</dd>
      </div>
      {#if summary.goal}<div>
          <dt class="t-caption t-2">Goal streak</dt>
          <dd>{plural(summary.goalStreak, 'day')}</dd>
        </div>{/if}
    </dl>
  </div>
  <div class="goal">
    <Toggle
      checked={habits.value.goalEnabled}
      label="Daily goal"
      onchange={(v: boolean) => habits.setGoal(v)}
    />
    <span>Daily goal</span>
    {#if habits.value.goalEnabled}
      <input
        type="number"
        min={GOAL_RANGE[0]}
        max={GOAL_RANGE[1]}
        value={habits.value.dailyGoal}
        aria-label="Chapters a day"
        onchange={(e) => habits.setGoal(true, Number(e.currentTarget.value) || habits.value.dailyGoal)}
      />
      <span class="t-2">chapters a day</span>
    {/if}
  </div>
</Panel>

<Panel title="Reading calendar" icon="calendar">
  {#snippet actions()}
    <Button
      size="sm"
      variant="ghost"
      icon="sparkles"
      onclick={() => goto(`/stats/year/${now.getFullYear()}`)}
    >
      Year in review
    </Button>
  {/snippet}
  <div class="heat">
    <div class="months">
      {#each monthLabels as m, i (i)}<span class="t-caption">{m}</span>{/each}
    </div>
    <div class="grid">
      {#each weeks as w, i (i)}
        <div class="week">
          {#each w as d (d.getTime())}
            <button
              class="cell l{levelOf(d)}"
              class:today={d.getTime() === today.getTime()}
              title="{d.toLocaleDateString('en-GB', {
                day: 'numeric',
                month: 'short',
                year: 'numeric',
              })}: {plural(summary.perDay.get(d.getTime()) ?? 0, 'chapter')}"
              aria-label="{dayKey(d)}, {plural(summary.perDay.get(d.getTime()) ?? 0, 'chapter')}"
              onclick={() => show(d)}
            ></button>
          {/each}
        </div>
      {/each}
    </div>
    <div class="legend t-caption t-2">
      Less
      {#each [0, 1, 2, 3, 4] as l (l)}<span class="cell static l{l}"></span>{/each}
      More
    </div>
  </div>
</Panel>

<Panel title="Reading time" icon="clock">
  <div class="time">
    <div class="tnow">
      <strong>{duration(timeOn(input.times, today))}</strong><span class="t-2">today</span>
    </div>
    <VBars bars={days14} height={110} every={2} label="Minutes read per day, last {CHART_DAYS} days" />
    <p class="t-caption t-2">Time with pages turning; pauses over two minutes and time away don't count.</p>
  </div>
</Panel>

<Sheet bind:open={sheet} label="Chapters read" width={460}>
  <div class="sheet">
    <h3 class="t-title3">
      {openDay?.toLocaleDateString('en-GB', { weekday: 'long', day: 'numeric', month: 'long' })}
    </h3>
    <p class="t-2">
      {plural(summary.perDay.get(openDay?.getTime() ?? 0) ?? 0, 'chapter')}{openDay
        ? ` · ${duration(timeOn(input.times, openDay))} reading`
        : ''}
    </p>
    {#each groups as g (g.mangaId)}
      <div class="group">
        <strong>{g.title}</strong>
        {#each g.chapters as c (c.chapterId)}
          <button class="row" onclick={() => goto(readerHref(c.mangaId, c.chapterId))}>
            <span>{c.chapterName}</span><span class="t-2">{clock(c.finishedAt)}</span>
          </button>
        {/each}
      </div>
    {:else}
      <p class="t-2">Nothing finished on this day.</p>
    {/each}
  </div>
</Sheet>

<style>
  .today {
    display: flex;
    align-items: center;
    gap: 16px;
    flex-wrap: wrap;
  }
  .num {
    font-size: 18px;
    font-weight: 700;
    font-variant-numeric: tabular-nums;
  }
  .facts {
    display: flex;
    flex-direction: column;
    gap: 2px;
    flex: 1;
    min-width: 160px;
  }
  dl {
    display: flex;
    gap: 20px;
    margin: 0;
  }
  dd {
    margin: 0;
    font-weight: 600;
    font-variant-numeric: tabular-nums;
  }
  .goal {
    display: flex;
    align-items: center;
    gap: 10px;
    margin-top: 14px;
    padding-top: 12px;
    border-top: 0.5px solid var(--color-separator);
    font-size: 13px;
  }
  .goal input {
    width: 56px;
    padding: 4px 6px;
    border-radius: var(--radius-md);
    background: var(--color-fill);
    border: 0;
    color: var(--color-text);
    font: inherit;
  }
  .heat {
    display: flex;
    flex-direction: column;
    gap: 8px;
    overflow-x: auto;
  }
  .months,
  .grid {
    display: flex;
    gap: 3px;
  }
  .months span {
    width: 13px;
    flex: none;
    white-space: nowrap;
    overflow: visible;
    color: var(--color-text-3);
    font-size: 10px;
  }
  .week {
    display: flex;
    flex-direction: column;
    gap: 3px;
  }
  .cell {
    width: 13px;
    height: 13px;
    border-radius: 3px;
    border: 0;
    padding: 0;
    background: var(--color-fill);
    cursor: pointer;
    flex: none;
  }
  .cell.static {
    width: 10px;
    height: 10px;
    cursor: default;
    display: inline-block;
    margin: 0 1px;
  }
  .cell.l1 {
    background: color-mix(in srgb, var(--color-primary) 30%, transparent);
  }
  .cell.l2 {
    background: color-mix(in srgb, var(--color-primary) 50%, transparent);
  }
  .cell.l3 {
    background: color-mix(in srgb, var(--color-primary) 75%, transparent);
  }
  .cell.l4 {
    background: var(--color-primary);
  }
  .cell.today {
    box-shadow: 0 0 0 1px var(--color-text-2);
  }
  .cell:hover {
    outline: 1.5px solid var(--color-focus);
  }
  .legend {
    display: flex;
    align-items: center;
    gap: 4px;
  }
  .time {
    display: flex;
    flex-direction: column;
    gap: 10px;
  }
  .tnow {
    display: flex;
    align-items: baseline;
    gap: 6px;
    font-size: 20px;
  }
  .sheet {
    display: flex;
    flex-direction: column;
    gap: 10px;
    max-height: 60vh;
    overflow-y: auto;
  }
  .group {
    display: flex;
    flex-direction: column;
    gap: 2px;
  }
  .row {
    display: flex;
    justify-content: space-between;
    gap: 12px;
    padding: 6px 8px;
    border: 0;
    border-radius: var(--radius-md);
    background: transparent;
    color: inherit;
    font: inherit;
    cursor: pointer;
    text-align: left;
  }
  .row:hover {
    background: var(--color-hover);
  }
</style>
