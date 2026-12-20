<script lang="ts">
  import { duration, plural } from './dates';
  import HBars from './HBars.svelte';
  import { hourLabel, weekdayName, type Insights } from './insights';
  import Panel from './Panel.svelte';
  import StatTile from './StatTile.svelte';
  import VBars from './VBars.svelte';

  /** Reading insights: habits, favourite genres, busiest hours and days, chapters per week, most-read series. */
  let { insights }: { insights: Insights } = $props();

  const bingeDetail = $derived.by(() => {
    const b = insights.longestBinge;
    if (!b) return null;
    const when = new Date(b.start).toLocaleDateString('en-GB', {
      day: 'numeric',
      month: 'short',
      year: 'numeric',
    });
    const len = b.end > b.start ? ` · ${duration(b.end - b.start)}` : '';
    return `${when}${len}`;
  });
  const trend = $derived(insights.weeklyTrend);
</script>

{#if insights.chapterCount === 0}
  <Panel title="Reading insights" icon="sparkles">
    <p class="t-2">Read a few chapters and your habits show up here.</p>
  </Panel>
{:else}
  <Panel title="Reading habits" icon="sparkles">
    <div class="tiles">
      <StatTile
        title="Longest binge"
        value={insights.longestBinge ? plural(insights.longestBinge.chapters, 'chapter') : '—'}
        icon="flame"
        color="var(--color-warning)"
        detail={bingeDetail}
      />
      <StatTile
        title="Average session"
        value={insights.averageSession != null ? duration(insights.averageSession) : '—'}
        icon="clock"
        color="var(--color-secondary)"
        detail={plural(insights.sessionCount, 'session')}
      />
      <StatTile
        title="Busiest hour"
        value={insights.busiestHour ? hourLabel(insights.busiestHour.value) : '—'}
        icon="sun"
        color="var(--color-primary)"
        detail={insights.busiestHour ? plural(insights.busiestHour.chapters, 'chapter') : null}
      />
      <StatTile
        title="Busiest day"
        value={insights.busiestWeekday ? weekdayName(insights.busiestWeekday.value) : '—'}
        icon="calendar"
        color="var(--color-success)"
        detail={trend != null
          ? `${trend >= 0 ? '+' : '−'}${Math.round(Math.abs(trend) * 100)}% vs the 4 weeks before`
          : null}
      />
    </div>
  </Panel>

  {#if insights.genres.length}
    <Panel title="Favourite genres" icon="tag">
      <HBars
        rows={insights.genres.map((g) => ({
          name: g.name,
          value: insights.genresByTime ? g.time : g.chapters,
          label: insights.genresByTime ? duration(g.time) : String(g.chapters),
        }))}
      />
    </Panel>
  {/if}

  <Panel title="When you read" icon="clock">
    <div class="two">
      <div>
        <h3 class="t-caption t-2">By hour</h3>
        <VBars
          bars={insights.hours.map((h) => ({
            label: h.value % 6 === 0 ? hourLabel(h.value) : '',
            value: h.chapters,
            title: `${hourLabel(h.value)}: ${plural(h.chapters, 'chapter')}`,
          }))}
          label="Chapters finished by hour of day"
        />
      </div>
      <div>
        <h3 class="t-caption t-2">By day of the week</h3>
        <VBars
          bars={insights.weekdays.map((d) => ({
            label: weekdayName(d.value),
            value: d.chapters,
            title: `${weekdayName(d.value)}: ${plural(d.chapters, 'chapter')}`,
          }))}
          label="Chapters finished by day of the week"
        />
      </div>
    </div>
  </Panel>

  <Panel title="Chapters per week" icon="trending">
    <VBars
      bars={insights.weeks.map((w) => ({
        label: w.start.toLocaleDateString('en-GB', { day: 'numeric', month: 'short' }),
        value: w.chapters,
        title: `Week of ${w.start.toLocaleDateString('en-GB', { day: 'numeric', month: 'short' })}: ${plural(w.chapters, 'chapter')}`,
      }))}
      every={2}
      label="Chapters per week, last 12 weeks"
    />
  </Panel>

  {#if insights.topSeries.length}
    <Panel title="Most read" icon="library">
      <HBars
        rows={insights.topSeries.map((s) => ({
          name: s.title,
          value: s.chapters,
          label: `${s.chapters} ch`,
        }))}
      />
    </Panel>
  {/if}
{/if}

<style>
  .tiles {
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(210px, 1fr));
    gap: 12px;
  }
  .two {
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(280px, 1fr));
    gap: 20px;
  }
  h3 {
    margin: 0 0 8px;
  }
</style>
