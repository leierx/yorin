<script lang="ts">
  import { api, errorText } from '$lib/api';
  import type { LibraryEntry } from '$lib/api/types';
  import Page from '$lib/components/Page.svelte';
  import Button from '$lib/ds/components/Button.svelte';
  import EmptyState from '$lib/ds/components/EmptyState.svelte';
  import Skeleton from '$lib/ds/components/Skeleton.svelte';
  import StatusChip from '$lib/manga/extras/StatusChip.svelte';
  import TitleRow from '$lib/manga/extras/TitleRow.svelte';
  import {
    confidenceTitle,
    rhythmSummary,
    startOfDay,
    upcomingDays,
    type UpcomingDay,
  } from '$lib/manga/rhythm';
  import { libraryTitle } from '$lib/tracking/titles';

  /** The week ahead (iOS `UpcomingView`): library series likely to get a chapter on each of the next seven days. */
  let days = $state<UpcomingDay[] | null>(null);
  let error = $state<string | null>(null);

  async function load() {
    try {
      const [library, dates] = await Promise.all([api.library(), api.releaseDates()]);
      days = upcomingDays(
        library as LibraryEntry[],
        new Map(dates.map((d) => [d.mangaId, d.dates])),
        Date.now(),
      );
      error = null;
    } catch (e) {
      error = errorText(e);
    }
  }
  $effect(() => void load());

  function title(day: number): string {
    const today = startOfDay(Date.now());
    const gap = Math.round((day - today) / 86_400_000);
    if (gap === 0) return 'Today';
    if (gap === 1) return 'Tomorrow';
    return new Date(day).toLocaleDateString('en-GB', { weekday: 'long', day: 'numeric', month: 'long' });
  }
  const tone = (c: number) => (c >= 0.8 ? 'success' : c >= 0.6 ? 'info' : 'warning');
</script>

<Page title="Upcoming" eyebrow="Library" subtitle="Series likely to get a chapter this week" width="narrow">
  {#if error}
    <EmptyState icon="alert" title="Couldn't read the library" message={error}>
      {#snippet actions()}<Button onclick={() => void load()}>Try again</Button>{/snippet}
    </EmptyState>
  {:else if !days}
    <div class="list"><Skeleton height="64px" /><Skeleton height="64px" /></div>
  {:else}
    {#each days as day (day.day)}
      <section class="group">
        <h2 class="head">{title(day.day)}</h2>
        <div class="card">
          {#each day.entries as e (e.entry.id)}
            <TitleRow
              id={e.entry.id}
              title={libraryTitle(e.entry.title, 'manga')}
              cover={e.entry.thumbnailUrl}
              subtitle={rhythmSummary(e.rhythm) ?? undefined}
            >
              {#snippet trailing()}
                <StatusChip title={confidenceTitle(e.confidence)} tone={tone(e.confidence)} />
              {/snippet}
            </TitleRow>
          {:else}
            <p class="none">Nothing expected</p>
          {/each}
        </div>
      </section>
    {/each}
    <p class="foot">
      Guessed from when each series' chapters came out. Finished series, ones on hiatus and ones with only a
      few chapters aren't shown.
    </p>
  {/if}
</Page>

<style>
  .group {
    display: flex;
    flex-direction: column;
    gap: 8px;
  }
  .head {
    margin: 0;
    padding-left: 4px;
    font-size: 15px;
    font-weight: 700;
    color: var(--color-text-2);
  }
  .card {
    background: var(--color-card);
    border-radius: var(--radius-lg);
    overflow: hidden;
    box-shadow: inset 0 0 0 1px var(--color-hairline);
  }
  .list {
    display: flex;
    flex-direction: column;
    gap: 8px;
  }
  .none {
    margin: 0;
    padding: 14px 18px;
    color: var(--color-text-2);
    font-size: 14px;
  }
  .foot {
    padding: 0 4px;
    font-size: 12px;
    color: var(--color-text-2);
  }
</style>
