<script lang="ts">
  import { goto } from '$app/navigation';
  import { api, errorText } from '$lib/api';
  import type { Category, LibraryEntry } from '$lib/api/types';
  import Page from '$lib/components/Page.svelte';
  import Button from '$lib/ds/components/Button.svelte';
  import Card from '$lib/ds/components/Card.svelte';
  import Icon from '$lib/ds/components/Icon.svelte';
  import EmptyState from '$lib/ds/components/EmptyState.svelte';
  import ProgressRing from '$lib/ds/components/ProgressRing.svelte';
  import Skeleton from '$lib/ds/components/Skeleton.svelte';
  import { trackerNames } from '$lib/manga/library';
  import { librarySummary, shapeStats, type LibrarySummary, type StatsInput } from './data';
  import { duration } from './dates';
  import { formatBytes } from './format';
  import HabitCards from './HabitCards.svelte';
  import HBars from './HBars.svelte';
  import InsightCards from './InsightCards.svelte';
  import { makeInsights } from './insights';
  import Panel from './Panel.svelte';
  import StatTile from './StatTile.svelte';

  /** Statistics: the library in numbers, reading habits and insights (iOS Settings › Statistics). */
  let library = $state<LibraryEntry[] | null>(null);
  let categories = $state<Category[]>([]);
  let input = $state<StatsInput | null>(null);
  let error = $state<string | null>(null);
  let downloaded = $state<number | null>(null);

  $effect(() => {
    void (async () => {
      try {
        [library, categories] = await Promise.all([api.library(), api.categories()]);
        input = shapeStats(await api.stats());
        downloaded = await api.downloadedBytes().catch(() => null);
      } catch (e) {
        error = errorText(e);
      }
    })();
  });

  const summary = $derived<LibrarySummary | null>(
    library ? librarySummary(library, categories, (id) => trackerNames[id] ?? `Tracker ${id}`) : null,
  );
  const insights = $derived(input ? makeInsights(input.entries, new Date()) : null);
  const readTime = $derived(input ? input.entries.reduce((a, e) => a + Math.max(e.timeRead, 0), 0) : 0);
  const empty = $derived(summary != null && summary.series === 0 && (insights?.chapterCount ?? 0) === 0);
  const statusColors = [
    'var(--color-primary)',
    'var(--color-warning)',
    'var(--color-success)',
    'var(--color-secondary)',
    'var(--color-danger)',
    'var(--color-text-3)',
    'var(--color-text-2)',
  ];
</script>

<Page
  title="Statistics"
  eyebrow="Home"
  subtitle="Your library and reading habits, worked out on this computer."
>
  {#snippet actions()}
    <Button icon="sparkles" onclick={() => goto('/recaps')}>Recaps</Button>
  {/snippet}
  {#if error}
    <EmptyState icon="circle-alert" title="Couldn't load your stats" message={error} />
  {:else if !summary || !input || !insights}
    <div class="skeletons">
      {#each [0, 1, 2, 3] as i (i)}<Skeleton height="96px" />{/each}
    </div>
  {:else if empty}
    <EmptyState
      icon="trending"
      title="No stats yet"
      message="Add manga to your library and read a few chapters to see stats about it."
    />
  {:else}
    <div class="stack">
      <div class="tiles">
        <StatTile
          title="In library"
          value={String(summary.series)}
          icon="library"
          color="var(--color-danger)"
        />
        <StatTile
          title="Chapters read"
          value={String(summary.read)}
          icon="check-circle"
          color="var(--color-success)"
          detail="of {summary.chapters}"
        />
        <StatTile
          title="Reading time"
          value={duration(readTime)}
          icon="clock"
          color="var(--color-secondary)"
        />
        <StatTile title="Unread" value={String(summary.unread)} icon="book" color="var(--color-warning)" />
        <StatTile
          title="Downloaded"
          value={downloaded == null ? '—' : formatBytes(downloaded)}
          icon="download"
          color="var(--color-secondary)"
        />
        <StatTile
          title="Tracked"
          value={String(library?.filter((e) => e.tracks.length).length ?? 0)}
          icon="refresh"
          color="var(--color-primary)"
        />
      </div>

      <Panel title="Reading progress" icon="gauge">
        <div class="progress">
          <ProgressRing value={summary.readFraction} size={96} stroke={10} label="Read">
            <span class="pct">{Math.round(summary.readFraction * 100)}%</span>
          </ProgressRing>
          <ul class="legend">
            <li><i style:background="var(--color-success)"></i>Finished<b>{summary.completedSeries}</b></li>
            <li><i style:background="var(--color-primary)"></i>Reading<b>{summary.inProgressSeries}</b></li>
            <li>
              <i style:background="var(--color-text-3)"></i>Not started<b>{summary.notStartedSeries}</b>
            </li>
          </ul>
        </div>
      </Panel>

      <div class="cols">
        {#if summary.byStatus.length}
          <Panel title="By status" icon="flag">
            <div class="strip" role="img" aria-label="Series by status">
              {#each summary.byStatus as s, i (s.name)}
                <span
                  style:flex={s.count}
                  style:background={statusColors[i % statusColors.length]}
                  title="{s.name}: {s.count}"
                ></span>
              {/each}
            </div>
            <ul class="legend">
              {#each summary.byStatus as s, i (s.name)}
                <li>
                  <i style:background={statusColors[i % statusColors.length]}></i>{s.name}<b>{s.count}</b>
                </li>
              {/each}
            </ul>
          </Panel>
        {/if}
        {#if summary.bySource.length}
          <Panel title="By source" icon="globe">
            <HBars rows={summary.bySource.slice(0, 8).map((s) => ({ name: s.name, value: s.count }))} />
          </Panel>
        {/if}
        {#if summary.byCategory.length > 1}
          <Panel title="By category" icon="folder">
            <HBars rows={summary.byCategory.slice(0, 8).map((s) => ({ name: s.name, value: s.count }))} />
          </Panel>
        {/if}
        {#if summary.byTracker.length}
          <Panel title="By tracker" icon="refresh">
            <HBars
              rows={summary.byTracker.map((s) => ({
                name: s.name,
                value: s.count,
                label: `${s.count} series`,
              }))}
            />
          </Panel>
        {/if}
      </div>

      {#if insights.chapterCount > 0}
        <button class="entry" onclick={() => goto('/recaps')}>
          <Card padding={12}>
            <div class="entry-row">
              <span class="entry-icon"><Icon name="sparkles" size={18} /></span>
              <span class="entry-text">
                <strong>Reading recaps</strong>
                <span class="t-caption t-2">Your weeks and months in review</span>
              </span>
              <Icon name="forward" size={16} />
            </div>
          </Card>
        </button>
      {/if}
      <HabitCards {input} />
      <InsightCards {insights} />
    </div>
  {/if}
</Page>

<style>
  .stack {
    display: flex;
    flex-direction: column;
    gap: 22px;
  }
  .tiles {
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(190px, 1fr));
    gap: 12px;
  }
  .cols {
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(340px, 1fr));
    gap: 22px;
    align-items: start;
  }
  .progress {
    display: flex;
    align-items: center;
    gap: 24px;
  }
  .pct {
    font-weight: 700;
    font-size: 18px;
    font-variant-numeric: tabular-nums;
  }
  .legend {
    list-style: none;
    margin: 0;
    padding: 0;
    display: flex;
    flex-direction: column;
    gap: 8px;
    flex: 1;
    font-size: 13px;
  }
  .legend li {
    display: flex;
    align-items: center;
    gap: 8px;
  }
  .legend b {
    margin-left: auto;
    font-variant-numeric: tabular-nums;
  }
  .legend i {
    width: 9px;
    height: 9px;
    border-radius: 50%;
    flex: none;
  }
  .strip {
    display: flex;
    height: 14px;
    border-radius: 7px;
    overflow: hidden;
    gap: 2px;
    margin-bottom: 14px;
  }
  .strip span {
    min-width: 4px;
  }
  .entry {
    border: 0;
    padding: 0;
    background: none;
    color: inherit;
    font: inherit;
    text-align: left;
    cursor: pointer;
  }
  .entry-row {
    display: flex;
    align-items: center;
    gap: 12px;
  }
  .entry-icon {
    display: grid;
    place-items: center;
    width: 40px;
    height: 40px;
    border-radius: var(--radius-md);
    background: var(--color-primary);
    color: var(--color-on-primary);
  }
  .entry-text {
    flex: 1;
    display: flex;
    flex-direction: column;
    gap: 2px;
  }
  .skeletons {
    display: grid;
    gap: 12px;
  }
</style>
