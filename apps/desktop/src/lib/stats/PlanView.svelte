<script lang="ts">
  import { goto } from '$app/navigation';
  import { api, errorText } from '$lib/api';
  import type { PlanSeries } from '$lib/api/types';
  import Page from '$lib/components/Page.svelte';
  import Button from '$lib/ds/components/Button.svelte';
  import Card from '$lib/ds/components/Card.svelte';
  import EmptyState from '$lib/ds/components/EmptyState.svelte';
  import Icon from '$lib/ds/components/Icon.svelte';
  import ProgressBar from '$lib/ds/components/ProgressBar.svelte';
  import Cover from '$lib/manga/Cover.svelte';
  import { readerHref } from '$lib/manga/stores.svelte';
  import { personal } from '$lib/manga/personal.svelte';
  import { habits } from './habits.svelte';
  import { dailyCount } from './plan';
  import { queueKeys, todayState } from './today.svelte';

  /** Today's reading plan (iOS Binge queue as today's list): each queued series with its chapters a day. */
  let series = $state<PlanSeries[]>([]);
  let loaded = $state(false);
  let error = $state<string | null>(null);
  const keys = $derived(queueKeys());

  $effect(() => {
    const ks = keys;
    void (async () => {
      try {
        series = await api.planSeries(ks);
        await todayState.refresh();
      } catch (e) {
        error = errorText(e);
      } finally {
        loaded = true;
      }
    })();
  });

  const ordered = $derived(
    keys.map((k) => series.find((s) => s.key === k)).filter((s): s is PlanSeries => !!s),
  );
  const rowOf = (key: string) => todayState.row(key);

  function setCount(key: string, count: number) {
    personal.setDailyCount(key, count);
    void todayState.refresh();
  }

  function open(s: PlanSeries) {
    if (s.nextChapterId != null) void goto(readerHref(s.mangaId, s.nextChapterId));
  }
</script>

<Page
  title="Today's plan"
  eyebrow="Reading habits"
  subtitle="Chapters a day for each series in your Binge queue."
>
  {#snippet actions()}
    <Button icon="settings" onclick={() => goto('/settings/habits')}>Settings</Button>
  {/snippet}
  {#if error}
    <EmptyState icon="circle-alert" title="Couldn't load your plan" message={error} />
  {:else if !loaded}
    <p class="t-2">Loading…</p>
  {:else}
    {#if !habits.queueMode}
      <Card padding={14}>
        <div class="note">
          <Icon name="info" size={18} />
          <span>The goal counts a number of chapters. Choose "From my queue" to use this plan.</span>
          <Button
            size="sm"
            variant="primary"
            onclick={() => habits.patch({ goalEnabled: true, goalMode: 'queue' })}
          >
            Use the plan
          </Button>
        </div>
      </Card>
    {:else}
      <Card padding={16}>
        <div class="today">
          <strong>Today {todayState.done} / {todayState.target}</strong>
          <span class="t-2">
            <Icon name="flame" size={14} />
            {todayState.streak.current}
            {todayState.streak.current === 1 ? 'day' : 'days'} (best {todayState.streak.longest})
          </span>
        </div>
        <ProgressBar value={todayState.fraction} label="Today's progress" />
      </Card>
    {/if}

    {#if ordered.length === 0}
      <EmptyState
        icon="list-checks"
        title="Your Binge queue is empty"
        message="Add series to the queue from their pages, then set how many chapters a day you want from each."
      />
    {:else}
      <ul class="rows">
        {#each ordered as s, i (s.key)}
          {@const row = rowOf(s.key)}
          {@const count = dailyCount(personal.data.dailyCounts[s.key])}
          <li>
            <Card padding={10}>
              <div class="row">
                <span class="n t-caption t-2">{i + 1}</span>
                <span class="cover"><Cover src={s.thumbnailUrl} title={s.title} /></span>
                <button
                  class="what"
                  onclick={() => open(s)}
                  disabled={s.nextChapterId == null}
                  title={s.nextChapterId == null ? 'Nothing left to read' : 'Read the next chapter'}
                >
                  <strong>{s.title}</strong>
                  <span class="t-caption t-2">{s.unread} unread</span>
                </button>
                {#if row}
                  <span class="prog" class:done={row.done >= row.target}>
                    {row.done} / {row.target}{row.done >= row.target ? ' ✓' : ''}
                  </span>
                {:else if count != null && todayState.skipped.includes(s.key)}
                  <span class="t-caption t-2">Nothing left</span>
                {/if}
                <span class="stepper" aria-label="Chapters a day">
                  <Button
                    size="sm"
                    variant="secondary"
                    disabled={count == null}
                    onclick={() => setCount(s.key, (count ?? 1) - 1)}
                    aria-label="Fewer chapters a day"
                  >
                    −
                  </Button>
                  <b>{count ?? '–'}</b>
                  <Button
                    size="sm"
                    variant="secondary"
                    disabled={count != null && count >= 20}
                    onclick={() => setCount(s.key, (count ?? 0) + 1)}
                    aria-label="More chapters a day"
                  >
                    +
                  </Button>
                </span>
              </div>
            </Card>
          </li>
        {/each}
      </ul>
    {/if}
  {/if}
</Page>

<style>
  .note {
    display: flex;
    align-items: center;
    gap: 10px;
  }
  .note span {
    flex: 1;
  }
  .today {
    display: flex;
    align-items: baseline;
    justify-content: space-between;
    margin-bottom: 10px;
    font-size: 17px;
  }
  .rows {
    list-style: none;
    margin: 0;
    padding: 0;
    display: flex;
    flex-direction: column;
    gap: 8px;
  }
  .row {
    display: flex;
    align-items: center;
    gap: 12px;
  }
  .n {
    width: 18px;
    text-align: center;
  }
  .cover {
    width: 38px;
    flex: none;
  }
  .what {
    flex: 1;
    min-width: 0;
    display: flex;
    flex-direction: column;
    align-items: flex-start;
    gap: 2px;
    border: 0;
    background: none;
    color: inherit;
    font: inherit;
    cursor: pointer;
    text-align: left;
  }
  .what:disabled {
    cursor: default;
  }
  .what strong {
    max-width: 100%;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .prog {
    font-variant-numeric: tabular-nums;
    color: var(--color-text-2);
  }
  .prog.done {
    color: var(--color-success);
    font-weight: 600;
  }
  .stepper {
    display: inline-flex;
    align-items: center;
    gap: 8px;
    min-width: 96px;
    justify-content: flex-end;
    font-variant-numeric: tabular-nums;
  }
</style>
