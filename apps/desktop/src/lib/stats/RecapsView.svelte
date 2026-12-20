<script lang="ts">
  import { goto } from '$app/navigation';
  import { api, errorText } from '$lib/api';
  import Page from '$lib/components/Page.svelte';
  import Card from '$lib/ds/components/Card.svelte';
  import EmptyState from '$lib/ds/components/EmptyState.svelte';
  import Icon from '$lib/ds/components/Icon.svelte';
  import Segmented from '$lib/ds/components/Segmented.svelte';
  import Skeleton from '$lib/ds/components/Skeleton.svelte';
  import { shapeStats } from './data';
  import { duration, plural } from './dates';
  import { RecapLibrary, periodRelativeTitle, type PeriodKind } from './recap';

  /** Recaps: a card for every week and month with reading, newest first (iOS Recaps). */
  let library = $state<RecapLibrary | null>(null);
  let error = $state<string | null>(null);
  let kind = $state<PeriodKind>('week');

  $effect(() => {
    void (async () => {
      try {
        const input = shapeStats(await api.stats());
        library = new RecapLibrary(input.entries, input.series);
      } catch (e) {
        error = errorText(e);
      }
    })();
  });

  const now = new Date();
  const rows = $derived(
    library
      ? library.periods(kind).map((p) => {
          const r = library!.recap(p, now);
          return { p, r };
        })
      : [],
  );
</script>

<Page
  title="Recaps"
  eyebrow="Statistics"
  subtitle="Your reading, week by week and month by month. Save any recap as a picture."
>
  {#snippet actions()}
    <Segmented
      label="Period"
      bind:value={kind}
      options={[
        { value: 'week', label: 'Weeks' },
        { value: 'month', label: 'Months' },
      ]}
    />
  {/snippet}
  {#if error}
    <EmptyState icon="circle-alert" title="Couldn't load your recaps" message={error} />
  {:else if !library}
    <Skeleton height="320px" />
  {:else if library.isEmpty}
    <EmptyState
      icon="book"
      title="No recaps yet"
      message="Read a few chapters and your first weekly recap shows up here."
    />
  {:else}
    <div class="list">
      {#each rows as { p, r } (p.key)}
        <button class="row" onclick={() => goto(`/recaps/${p.key}`)}>
          <Card padding={14} interactive>
            <div class="line">
              <div class="what">
                <strong>{periodRelativeTitle(p, now)}</strong>
                <span class="t-2">{r.headlines[0]?.text}</span>
              </div>
              <div class="nums">
                <span>
                  <b>{r.totals.chapters}</b>
                  <i class="t-2">{r.totals.chapters === 1 ? 'chapter' : 'chapters'}</i>
                </span>
                <span><b>{duration(r.totals.time)}</b> <i class="t-2">read</i></span>
                <span><b>{r.totals.series}</b> <i class="t-2">series</i></span>
              </div>
              <Icon name="forward" size={16} />
            </div>
            {#if r.inProgress}<span class="t-caption t-2">
                In progress · {plural(r.days.filter((d) => d.chapters > 0).length, 'day')} read so far
              </span>{/if}
          </Card>
        </button>
      {/each}
    </div>
  {/if}
</Page>

<style>
  .list {
    display: flex;
    flex-direction: column;
    gap: 10px;
  }
  .row {
    border: 0;
    padding: 0;
    background: none;
    color: inherit;
    font: inherit;
    text-align: left;
    cursor: pointer;
  }
  .line {
    display: flex;
    align-items: center;
    gap: 16px;
  }
  .what {
    display: flex;
    flex-direction: column;
    gap: 2px;
    flex: 1;
    min-width: 0;
  }
  .nums {
    display: flex;
    gap: 20px;
    font-variant-numeric: tabular-nums;
  }
  .nums i {
    font-style: normal;
    font-size: 12px;
  }
</style>
