<script lang="ts">
  import { goto } from '$app/navigation';
  import { api, errorText } from '$lib/api';
  import Page from '$lib/components/Page.svelte';
  import Button from '$lib/ds/components/Button.svelte';
  import EmptyState from '$lib/ds/components/EmptyState.svelte';
  import Icon from '$lib/ds/components/Icon.svelte';
  import Skeleton from '$lib/ds/components/Skeleton.svelte';
  import Cover from '$lib/manga/Cover.svelte';
  import { nextToRead } from '$lib/manga/chapters';
  import { libraryPrefs, mangaHref, readerHref } from '$lib/manga/stores.svelte';
  import {
    pickSurprise,
    reasonIcon,
    reasonTitle,
    surpriseCandidates,
    waiting,
    type SurpriseCandidate,
  } from '$lib/manga/surprise';
  import { libraryTitle } from '$lib/tracking/titles';

  /** "Surprise me" (iOS `SurpriseMeView`): a random series worth starting or getting back to, with Read and Another one. */
  let candidates = $state<SurpriseCandidate[]>([]);
  let current = $state<SurpriseCandidate | null>(null);
  let seen = $state<number[]>([]);
  let loaded = $state(false);
  let error = $state<string | null>(null);

  async function load() {
    try {
      candidates = surpriseCandidates(await api.library(), libraryPrefs().stalledDays, Date.now());
      loaded = true;
      another();
    } catch (e) {
      error = errorText(e);
    }
  }
  $effect(() => void load());

  function another() {
    let used = seen;
    if (used.length >= candidates.length) used = current ? [current.entry.id] : [];
    const next = pickSurprise(candidates, new Set(used));
    current = next;
    seen = next ? [...used, next.entry.id] : used;
  }

  async function read(c: SurpriseCandidate) {
    try {
      const next = nextToRead(await api.chapters(c.entry.id));
      void goto(next ? readerHref(c.entry.id, next.chapter.id) : mangaHref(c.entry.id));
    } catch {
      void goto(mangaHref(c.entry.id));
    }
  }
</script>

<Page title="Surprise me" eyebrow="Library" width="narrow">
  {#if error}
    <EmptyState icon="alert" title="Couldn't read the library" message={error}>
      {#snippet actions()}<Button onclick={() => void load()}>Try again</Button>{/snippet}
    </EmptyState>
  {:else if !loaded}
    <div class="wait"><Skeleton width="180px" ratio="2 / 3" /></div>
  {:else if current}
    {@const c = current}
    {#key c.entry.id}
      <div class="card">
        <button
          type="button"
          class="cover"
          aria-label="Open {c.entry.title}"
          onclick={() => void goto(mangaHref(c.entry.id))}
        >
          <Cover src={c.entry.thumbnailUrl} title={c.entry.title} ratio="2 / 3" />
        </button>
        <h2 class="t-title2">{libraryTitle(c.entry.title, 'manga')}</h2>
        <p class="why"><Icon name={reasonIcon(c.reason)} size={16} stroke={2} />{reasonTitle(c.reason)}</p>
        <p class="t-2">{waiting(c.entry.unread)}</p>
        <div class="buttons">
          <Button variant="primary" size="lg" icon="book" onclick={() => void read(c)}>Read</Button>
          <Button size="lg" icon="dice" disabled={candidates.length < 2} onclick={another}>
            Another one
          </Button>
        </div>
      </div>
    {/key}
  {:else}
    <EmptyState
      icon="dice"
      title="Nothing to pick from"
      message="Series you plan to read, haven't started or left for a while show up here."
    />
  {/if}
</Page>

<style>
  .card {
    align-self: center;
    width: min(420px, 100%);
    display: flex;
    flex-direction: column;
    align-items: center;
    gap: 10px;
    padding: 28px;
    text-align: center;
    background: var(--color-card);
    border-radius: var(--radius-xl);
    box-shadow: inset 0 0 0 1px var(--color-hairline);
  }
  .cover {
    width: 180px;
    border: none;
    padding: 0;
    background: none;
    border-radius: var(--radius-md);
    overflow: hidden;
    margin-bottom: 8px;
  }
  .card h2 {
    margin: 0;
  }
  .card p {
    margin: 0;
  }
  .why {
    display: inline-flex;
    align-items: center;
    gap: 6px;
    font-weight: 600;
    color: var(--color-accent-text);
  }
  .buttons {
    display: flex;
    gap: 12px;
    margin-top: 8px;
    width: 100%;
    justify-content: center;
  }
  .wait {
    display: grid;
    place-items: center;
  }
</style>
