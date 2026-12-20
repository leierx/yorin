<script lang="ts">
  import { goto } from '$app/navigation';
  import { api, errorText } from '$lib/api';
  import Page from '$lib/components/Page.svelte';
  import EmptyState from '$lib/ds/components/EmptyState.svelte';
  import IconButton from '$lib/ds/components/IconButton.svelte';
  import Skeleton from '$lib/ds/components/Skeleton.svelte';
  import CardActions from './CardActions.svelte';
  import CardPreview from './CardPreview.svelte';
  import { loadCovers, type CardCover, type CardSpec } from './cardImage';
  import { shapeStats } from './data';
  import { duration, plural } from './dates';
  import HBars from './HBars.svelte';
  import { yearReview, type YearReview } from './habits';
  import Panel from './Panel.svelte';
  import StatTile from './StatTile.svelte';
  import VBars from './VBars.svelte';

  /** A year of reading: chapters, time, top series, longest run and busiest day (iOS YearInReview). */
  let { year }: { year: number } = $props();
  let review = $state<YearReview | null>(null);
  let months = $state<number[]>([]);
  let error = $state<string | null>(null);

  $effect(() => {
    const y = year;
    review = null;
    void (async () => {
      try {
        const input = shapeStats(await api.stats());
        review = yearReview(y, input.finishes, input.times, input.historyTime);
        const per = Array<number>(12).fill(0);
        for (const f of input.finishes) {
          const d = new Date(f.finishedAt);
          if (d.getFullYear() === y) per[d.getMonth()]! += 1;
        }
        months = per;
      } catch (e) {
        error = errorText(e);
      }
    })();
  });

  const MONTH = ['J', 'F', 'M', 'A', 'M', 'J', 'J', 'A', 'S', 'O', 'N', 'D'];
  const dayText = (d: Date) => d.toLocaleDateString('en-GB', { day: 'numeric', month: 'long' });
  let covers = $state<CardCover[]>([]);
  $effect(() => {
    const r = review;
    if (!r) return;
    void loadCovers(
      r.topSeries.slice(0, 5).map((s) => ({ url: api.coverDataUrl(s.mangaId), label: `${s.chapters} ch` })),
    ).then((c) => (covers = c));
  });
  const spec = $derived<CardSpec | null>(
    review && review.chapters > 0
      ? {
          kicker: 'My year in manga',
          title: String(review.year),
          headline: `${plural(review.chapters, 'chapter')} across ${review.seriesCount} series`,
          numbers: [
            { value: String(review.chapters), unit: 'chapters' },
            { value: duration(review.time), unit: 'read' },
            { value: String(review.longestStreak), unit: 'day run' },
          ],
          list: review.topSeries.map((s) => ({ name: s.title, value: `${s.chapters} ch` })),
          bars: months,
          chips: [],
          covers,
        }
      : null,
  );
</script>

<Page title="{year} in review" eyebrow="Statistics">
  {#snippet actions()}
    <IconButton icon="back" label="Previous year" onclick={() => goto(`/stats/year/${year - 1}`)} />
    <IconButton
      icon="forward"
      label="Next year"
      disabled={year >= new Date().getFullYear()}
      onclick={() => goto(`/stats/year/${year + 1}`)}
    />
    {#if spec}<CardActions {spec} fileName="yorin-{year}-in-review.png" />{/if}
  {/snippet}
  {#if error}
    <EmptyState icon="circle-alert" title="Couldn't load your year" message={error} />
  {:else if !review}
    <Skeleton height="240px" />
  {:else if review.chapters === 0}
    <EmptyState icon="book" title="Nothing read" message="No chapters were finished in {year}." />
  {:else}
    <div class="layout">
      <div class="main">
        <div class="tiles">
          <StatTile
            title="Chapters"
            value={String(review.chapters)}
            icon="check-circle"
            color="var(--color-success)"
            detail="across {plural(review.seriesCount, 'series', 'series')}"
          />
          <StatTile
            title="Reading time"
            value={duration(review.time)}
            icon="clock"
            color="var(--color-secondary)"
          />
          <StatTile
            title="Longest run"
            value={plural(review.longestStreak, 'day')}
            icon="flame"
            color="var(--color-warning)"
            detail="in a row"
          />
          <StatTile
            title="Active days"
            value={String(review.activeDays)}
            icon="calendar"
            color="var(--color-primary)"
            detail={review.busiestDay
              ? `Busiest: ${dayText(review.busiestDay.date)} (${review.busiestDay.chapters})`
              : null}
          />
        </div>
        <Panel title="Top series" icon="star">
          <HBars
            rows={review.topSeries.map((s) => ({
              name: s.title,
              value: s.chapters,
              label: `${s.chapters} ch`,
            }))}
          />
        </Panel>
        <Panel title="Chapters by month" icon="trending">
          <VBars
            bars={months.map((v, i) => ({ label: MONTH[i]!, value: v, title: `${plural(v, 'chapter')}` }))}
            label="Chapters finished per month"
          />
        </Panel>
      </div>
      {#if spec}<aside><CardPreview {spec} /></aside>{/if}
    </div>
  {/if}
</Page>

<style>
  .layout {
    display: grid;
    grid-template-columns: minmax(0, 1fr) 320px;
    gap: 24px;
    align-items: start;
  }
  .main {
    display: flex;
    flex-direction: column;
    gap: 22px;
  }
  .tiles {
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(200px, 1fr));
    gap: 12px;
  }
  aside {
    position: sticky;
    top: calc(var(--layout-titlebar) + 18px);
  }
  @media (max-width: 960px) {
    .layout {
      grid-template-columns: 1fr;
    }
  }
</style>
