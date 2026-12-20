<script lang="ts">
  import { api } from '$lib/api';
  import { shortDate } from '$lib/manga/format';
  import Panel from './Panel.svelte';
  import {
    paceText,
    seriesStats,
    summaryText,
    durationText,
    rateText,
    type SeriesStats,
  } from './seriesStats';
  import StatTile from './StatTile.svelte';

  /** A series' reading stats on its details page: time, chapters, days, pace and when it would be finished. */
  let { mangaId, unread }: { mangaId: number; unread: number } = $props();
  let stats = $state<SeriesStats | null>(null);

  $effect(() => {
    const id = mangaId;
    const left = unread;
    void api.seriesReading(id).then(
      (r) => (stats = r.lastRead != null ? seriesStats(r, left) : null),
      () => (stats = null),
    );
  });
</script>

{#if stats}
  <Panel title="Your reading" icon="trending">
    <p class="line">{summaryText(stats)}</p>
    <div class="tiles">
      <StatTile
        title="Reading time"
        value={durationText(stats.timeRead)}
        icon="clock"
        color="var(--color-secondary)"
      />
      <StatTile
        title="Chapters finished"
        value={String(stats.chaptersFinished)}
        icon="check-circle"
        color="var(--color-success)"
        detail="on {stats.readingDays} {stats.readingDays === 1 ? 'day' : 'days'}"
      />
      <StatTile
        title="Pace"
        value={stats.chaptersPerDay != null ? `${rateText(stats.chaptersPerDay)} a day` : '—'}
        icon="gauge"
        color="var(--color-warning)"
        detail={paceText(stats.daysToFinish)}
      />
      <StatTile
        title="Started"
        value={stats.started ? shortDate(stats.started) : '—'}
        icon="calendar"
        color="var(--color-primary)"
        detail={stats.lastRead ? `Last read ${shortDate(stats.lastRead)}` : null}
      />
    </div>
  </Panel>
{/if}

<style>
  .line {
    margin: 0 0 12px;
    color: var(--color-text-2);
  }
  .tiles {
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(210px, 1fr));
    gap: 12px;
  }
</style>
