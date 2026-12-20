<script lang="ts">
  import { goto } from '$app/navigation';
  import { api, errorText } from '$lib/api';
  import Page from '$lib/components/Page.svelte';
  import Cover from '$lib/manga/Cover.svelte';
  import { mangaHref } from '$lib/manga/stores.svelte';
  import EmptyState from '$lib/ds/components/EmptyState.svelte';
  import Icon from '$lib/ds/components/Icon.svelte';
  import IconButton from '$lib/ds/components/IconButton.svelte';
  import Skeleton from '$lib/ds/components/Skeleton.svelte';
  import CardActions from './CardActions.svelte';
  import CardPreview from './CardPreview.svelte';
  import { loadCovers, type CardCover } from './cardImage';
  import { shapeStats } from './data';
  import { duration, plural } from './dates';
  import HBars from './HBars.svelte';
  import Panel from './Panel.svelte';
  import {
    RecapLibrary,
    badge,
    changeText,
    chaptersChange,
    periodFromKey,
    periodNext,
    periodPrevious,
    periodRelativeTitle,
    periodTitle,
    recapCard,
    seriesChange,
    timeChange,
    type Recap,
  } from './recap';
  import VBars from './VBars.svelte';

  /** One recap: headlines, totals against the period before, top series, genres, days and time of day. */
  let { periodKey }: { periodKey: string } = $props();
  let library = $state<RecapLibrary | null>(null);
  let error = $state<string | null>(null);
  const now = new Date();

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

  const period = $derived(periodFromKey(periodKey));
  const recap = $derived<Recap | null>(library && period ? library.recap(period, now) : null);
  let covers = $state<CardCover[]>([]);
  $effect(() => {
    const r = recap;
    if (!r) return;
    void loadCovers(
      r.topSeries.slice(0, 5).map((s) => ({ url: api.coverDataUrl(s.mangaId), label: `${s.chapters} ch` })),
    ).then((c) => (covers = c));
  });
  const spec = $derived(recap ? { ...recapCard(recap, now), covers } : null);
  const canNext = $derived(period ? periodNext(period).start <= now : false);
  const SLOT = { morning: 'Morning', afternoon: 'Afternoon', evening: 'Evening', night: 'Night' } as const;
</script>

{#snippet delta(c: number | null)}
  {#if recap && badge(recap, c) != null}<span class="delta" class:down={(c ?? 0) < 0}>
      {changeText(c)}
    </span>{/if}
{/snippet}

<Page
  title={period ? periodRelativeTitle(period, now) : 'Recap'}
  eyebrow={period ? `Recap · ${periodTitle(period, now)}` : 'Recaps'}
>
  {#snippet actions()}
    <IconButton icon="back" label="Recaps" onclick={() => goto('/recaps')} />
    {#if period}
      <IconButton
        icon="arrow-up"
        label="Earlier"
        onclick={() => goto(`/recaps/${periodPrevious(period).key}`)}
      />
      <IconButton
        icon="arrow-down"
        label="Later"
        disabled={!canNext}
        onclick={() => goto(`/recaps/${periodNext(period).key}`)}
      />
    {/if}
    {#if spec}<CardActions {spec} fileName="yorin-recap-{periodKey}.png" />{/if}
  {/snippet}
  {#if error || !period}
    <EmptyState icon="circle-alert" title="No such recap" message={error ?? 'This recap does not exist.'} />
  {:else if !recap}
    <Skeleton height="320px" />
  {:else if recap.totals.chapters === 0}
    <EmptyState
      icon="book"
      title="Nothing read"
      message="No chapters were finished in this {recap.period.kind}."
    />
  {:else}
    <div class="layout">
      <div class="main">
        <ul class="headlines">
          {#each recap.headlines as h (h.kind)}
            <li><Icon name={h.icon} size={16} />{h.text}</li>
          {/each}
        </ul>
        <div class="totals">
          <div>
            <b>{recap.totals.chapters}</b><span class="t-2">
              {recap.totals.chapters === 1 ? 'chapter' : 'chapters'}
            </span>{@render delta(chaptersChange(recap))}
          </div>
          <div>
            <b>{duration(recap.totals.time)}</b><span class="t-2">read</span>{@render delta(
              timeChange(recap),
            )}
          </div>
          <div>
            <b>{recap.totals.series}</b><span class="t-2">series</span>{@render delta(seriesChange(recap))}
          </div>
        </div>

        <Panel title="Top series" icon="star">
          <ul class="top">
            {#each recap.topSeries as s, i (s.mangaId)}
              {@const info = recap.series.get(s.mangaId)}
              <li>
                <button onclick={() => goto(mangaHref(s.mangaId))}>
                  <span class="cover"><Cover src={info?.thumbnailUrl} title={s.title} /></span>
                  <span class="name">{i + 1}. {s.title}</span>
                  <span class="t-2">{s.chapters} ch{s.time >= 60_000 ? ` · ${duration(s.time)}` : ''}</span>
                </button>
              </li>
            {/each}
          </ul>
        </Panel>

        {#if recap.newSeries.length}
          <Panel title="Started this {recap.period.kind}" icon="discover">
            <HBars
              rows={recap.newSeries
                .slice(0, 6)
                .map((s) => ({ name: s.title, value: s.chapters, label: `${s.chapters} ch` }))}
            />
          </Panel>
        {/if}

        {#if recap.genres.length}
          <Panel title="Genres" icon="tag">
            <HBars
              rows={recap.genres.map((g) => ({
                name: g.name,
                value: recap.genresByTime ? g.time : g.chapters,
                label: recap.genresByTime ? duration(g.time) : String(g.chapters),
              }))}
            />
          </Panel>
        {/if}

        <Panel title="Days" icon="calendar">
          <VBars
            bars={recap.days.map((d) => ({
              label:
                recap.period.kind === 'week'
                  ? d.date.toLocaleDateString('en-GB', { weekday: 'short' })
                  : String(d.date.getDate()),
              value: d.chapters,
              title: `${d.date.toLocaleDateString('en-GB', { day: 'numeric', month: 'short' })}: ${plural(d.chapters, 'chapter')}`,
            }))}
            every={recap.period.kind === 'week' ? 1 : 3}
            label="Chapters per day"
          />
          {#if recap.busiestDay}
            <p class="t-caption t-2">
              Busiest day: {recap.busiestDay.date.toLocaleDateString('en-GB', {
                weekday: 'long',
                day: 'numeric',
                month: 'long',
              })} with {plural(recap.busiestDay.chapters, 'chapter')}.
            </p>
          {/if}
        </Panel>

        <Panel title="Time of day" icon="sun">
          <HBars rows={recap.slots.map((s) => ({ name: SLOT[s.part], value: s.chapters }))} />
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
  aside {
    position: sticky;
    top: calc(var(--layout-titlebar) + 18px);
  }
  .headlines {
    list-style: none;
    margin: 0;
    padding: 0;
    display: flex;
    flex-direction: column;
    gap: 8px;
    font-size: 17px;
    font-weight: 600;
  }
  .headlines li {
    display: flex;
    align-items: center;
    gap: 10px;
    color: var(--color-primary);
  }
  .totals {
    display: grid;
    grid-template-columns: repeat(3, 1fr);
    gap: 12px;
  }
  .totals div {
    display: flex;
    flex-direction: column;
    gap: 2px;
    padding: 14px;
    border-radius: var(--radius-lg);
    background: var(--color-card);
    box-shadow: 0 0 0 0.5px var(--color-hairline);
  }
  .totals b {
    font-size: 26px;
    font-variant-numeric: tabular-nums;
  }
  .delta {
    font-size: 12px;
    font-weight: 700;
    color: var(--color-success);
  }
  .delta.down {
    color: var(--color-danger);
  }
  .top {
    list-style: none;
    margin: 0;
    padding: 0;
    display: flex;
    flex-direction: column;
    gap: 6px;
  }
  .top button {
    display: grid;
    grid-template-columns: 34px 1fr auto;
    align-items: center;
    gap: 12px;
    width: 100%;
    padding: 4px 6px;
    border: 0;
    border-radius: var(--radius-md);
    background: transparent;
    color: inherit;
    font: inherit;
    cursor: pointer;
    text-align: left;
  }
  .top button:hover {
    background: var(--color-hover);
  }
  .cover {
    width: 34px;
  }
  .name {
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  @media (max-width: 960px) {
    .layout {
      grid-template-columns: 1fr;
    }
  }
</style>
