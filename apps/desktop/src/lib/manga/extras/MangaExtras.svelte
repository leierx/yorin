<script lang="ts">
  import { api, errorText } from '$lib/api';
  import type { Chapter, MangaDetails } from '$lib/api/types';
  import Button from '$lib/ds/components/Button.svelte';
  import Icon from '$lib/ds/components/Icon.svelte';
  import { menuState, type MenuItem } from '$lib/ds/components/contextmenu.svelte';
  import { ui } from '$lib/stores/ui.svelte';
  import DiscoverPoster from '$lib/tracking/DiscoverPoster.svelte';
  import type { DiscoverCard } from '$lib/tracking/types';
  import { SCORES, seriesKey } from '../personal';
  import { personal } from '../personal.svelte';
  import { inferRhythm, isFinished, rhythmSummary } from '../rhythm';
  import ListNameSheet from './ListNameSheet.svelte';
  import NoteSheet from './NoteSheet.svelte';

  /**
   * What sits under a manga page's header (iOS `ReleaseRhythmRow`, `PersonalDetailsRows`, `MoreLikeThisSection`): how
   * often it gets chapters, your score and note, the binge queue and top lists, and AniList's "More like this".
   */
  let { manga, chapters }: { manga: MangaDetails; chapters: Chapter[] } = $props();

  const key = $derived(seriesKey(manga));
  const rating = $derived(personal.rating(key));
  const queued = $derived(personal.isQueued(key));

  // Release rhythm: finished series and ones with too few chapters show nothing.
  const rhythm = $derived.by(() => {
    if (isFinished(manga.status)) return null;
    const dates = chapters.map((c) => (c.dateUpload > 0 ? c.dateUpload : c.dateFetch)).filter((d) => d > 0);
    return rhythmSummary(inferRhythm(dates, Date.now()));
  });

  function scoreMenu(ev: MouseEvent) {
    const at = (ev.currentTarget as HTMLElement).getBoundingClientRect();
    menuState.show(
      [
        ...[...SCORES].reverse().map((n): MenuItem => ({
          label: `${n}${n === rating.score ? '  ✓' : ''}`,
          icon: n === rating.score ? 'check' : 'star',
          run: () => personal.setRating(key, { ...rating, score: n }),
        })),
        { separator: true },
        {
          label: 'No score',
          icon: 'circle-x',
          disabled: rating.score === null,
          run: () => personal.setRating(key, { ...rating, score: null }),
        },
      ],
      at.left,
      at.bottom + 4,
    );
  }

  let noteOpen = $state(false);
  let naming = $state(false);
  function listsMenu(ev: MouseEvent) {
    const at = (ev.currentTarget as HTMLElement).getBoundingClientRect();
    menuState.show(
      [
        ...personal.lists.map((l): MenuItem => ({
          label: l.name,
          icon: l.series.includes(key) ? 'check' : 'list-ordered',
          run: () => personal.toggleInList(l.id, key),
        })),
        ...(personal.lists.length ? [{ separator: true } as MenuItem] : []),
        { label: 'New list…', icon: 'plus', run: () => (naming = true) },
      ],
      at.left,
      at.bottom + 4,
    );
  }

  // More like this: AniList is only asked once the row is expanded, and the choice is remembered for every series.
  const EXPANDED = 'yorin.moreLikeThis.expanded';
  let expanded = $state(typeof localStorage === 'undefined' ? true : localStorage.getItem(EXPANDED) !== '0');
  let phase = $state<'idle' | 'loading' | 'loaded' | 'empty' | 'failed'>('idle');
  let items = $state<DiscoverCard[]>([]);
  let loadedFor: number | null = null;

  function toggle() {
    expanded = !expanded;
    localStorage.setItem(EXPANDED, expanded ? '1' : '0');
  }

  async function load() {
    loadedFor = manga.id;
    phase = 'loading';
    try {
      items = await api.recommendations(manga.id, manga.title);
      phase = items.length ? 'loaded' : 'empty';
    } catch (e) {
      loadedFor = null;
      phase = 'failed';
      console.warn('recommendations:', errorText(e));
    }
  }
  $effect(() => {
    if (expanded && loadedFor !== manga.id) void load();
  });
</script>

<div class="extras">
  {#if rhythm}
    <p class="rhythm"><Icon name="calendar" size={15} stroke={2} />{rhythm}</p>
  {/if}

  <div class="personal">
    <Button size="sm" icon="star" onclick={scoreMenu} aria-label="Your score">
      {rating.score ? `${rating.score}/10` : 'Rate'}
    </Button>
    <Button size="sm" icon="note" onclick={() => (noteOpen = true)}>
      {rating.note ? 'Edit note' : 'Add note'}
    </Button>
    <Button
      size="sm"
      icon="list-start"
      aria-pressed={queued}
      onclick={() => {
        personal.toggleQueued(key);
        ui.toast({
          title: queued ? 'Taken out of the binge queue' : 'Added to the binge queue',
          tone: 'success',
        });
      }}
    >
      {queued ? 'Queued' : 'Binge queue'}
    </Button>
    <Button size="sm" icon="list-ordered" onclick={listsMenu}>Top lists</Button>
  </div>
  {#if rating.note}
    <button
      type="button"
      class="note"
      onclick={() => (noteOpen = true)}
      aria-label="Your note: {rating.note}"
    >
      {rating.note}
    </button>
  {/if}

  <section class="more" aria-label="More like this">
    <button type="button" class="head" aria-expanded={expanded} onclick={toggle}>
      <h2 class="t-title3">More like this</h2>
      <span class="chev" class:open={expanded}><Icon name="forward" size={15} stroke={2.4} /></span>
    </button>
    {#if expanded}
      {#if phase === 'idle' || phase === 'loading'}
        <p class="msg">Loading recommendations…</p>
      {:else if phase === 'loaded'}
        <div class="row" role="list">
          {#each items as item (item.url + item.title)}
            <DiscoverPoster {item} width={104} />
          {/each}
        </div>
      {:else if phase === 'empty'}
        <p class="msg">No recommendations on AniList</p>
      {:else}
        <p class="msg">
          Couldn't load recommendations
          <Button size="sm" variant="ghost" onclick={() => void load()}>Retry</Button>
        </p>
      {/if}
    {/if}
  </section>
</div>

<NoteSheet
  bind:open={noteOpen}
  title={manga.title}
  note={rating.note}
  onsave={(note) => personal.setRating(key, { ...rating, note })}
/>
<ListNameSheet
  bind:open={naming}
  title="New top list"
  onsave={(name) => {
    personal.createList(name, [key]);
    ui.toast({ title: `Added to ${name}`, tone: 'success' });
  }}
/>

<style>
  .extras {
    display: flex;
    flex-direction: column;
    gap: 12px;
  }
  .rhythm {
    margin: 0;
    display: flex;
    align-items: center;
    gap: 8px;
    font-size: 13px;
    color: var(--color-text-2);
  }
  .personal {
    display: flex;
    flex-wrap: wrap;
    gap: 8px;
  }
  .note {
    border: none;
    background: var(--color-fill);
    border-radius: var(--radius-md);
    padding: 10px 14px;
    text-align: left;
    font-size: 13px;
    color: var(--color-text-2);
    max-width: 640px;
    white-space: pre-wrap;
    display: -webkit-box;
    -webkit-line-clamp: 4;
    line-clamp: 4;
    -webkit-box-orient: vertical;
    overflow: hidden;
  }
  .more {
    display: flex;
    flex-direction: column;
    gap: 10px;
  }
  .head {
    display: flex;
    align-items: center;
    gap: 8px;
    border: none;
    background: none;
    padding: 0;
    color: inherit;
    width: fit-content;
  }
  .head h2 {
    margin: 0;
  }
  .chev {
    display: grid;
    color: var(--color-text-2);
    transition: transform var(--dur-fast);
  }
  .chev.open {
    transform: rotate(90deg);
  }
  .row {
    display: flex;
    gap: 14px;
    overflow-x: auto;
    padding-bottom: 8px;
  }
  .msg {
    margin: 0;
    display: flex;
    align-items: center;
    gap: 8px;
    font-size: 13px;
    color: var(--color-text-2);
  }
</style>
