<script lang="ts">
  import { goto } from '$app/navigation';
  import type { LibraryEntry } from '$lib/api/types';
  import Button from '$lib/ds/components/Button.svelte';
  import Sheet from '$lib/ds/components/Sheet.svelte';
  import { libraryTitle } from '$lib/tracking/titles';
  import Cover from '../Cover.svelte';
  import { mangaHref } from '../stores.svelte';

  /**
   * "Already in your library" (iOS `DuplicateMangaDialog`): the series with the same title the library has, on this or
   * another source, with Add anyway.
   */
  let {
    open = $bindable(false),
    title,
    matches,
    onproceed,
  }: { open?: boolean; title: string; matches: LibraryEntry[]; onproceed: () => void } = $props();
</script>

<Sheet bind:open label="Already in your library" width={440}>
  <div class="c">
    <h2 class="t-title3">Already in your library</h2>
    <p class="t-2">
      “{title}” looks like {matches.length === 1 ? 'a series' : 'series'} you already have. Add it anyway?
    </p>
    <div class="list">
      {#each matches as m (m.id)}
        <button
          type="button"
          class="match"
          onclick={() => {
            open = false;
            void goto(mangaHref(m.id));
          }}
        >
          <span class="art"><Cover src={m.thumbnailUrl} title={m.title} ratio="2 / 3" /></span>
          <span class="text">
            <span class="name">{libraryTitle(m.title, 'manga')}</span>
            <span class="sub">{m.sourceName}</span>
          </span>
        </button>
      {/each}
    </div>
    <div class="row">
      <Button variant="ghost" onclick={() => (open = false)}>Cancel</Button>
      <Button
        variant="primary"
        data-autofocus
        onclick={() => {
          open = false;
          onproceed();
        }}
      >
        Add anyway
      </Button>
    </div>
  </div>
</Sheet>

<style>
  .c {
    display: flex;
    flex-direction: column;
    gap: 12px;
  }
  .c h2,
  .c p {
    margin: 0;
  }
  .list {
    display: flex;
    flex-direction: column;
    max-height: 260px;
    overflow-y: auto;
  }
  .match {
    display: flex;
    align-items: center;
    gap: 12px;
    padding: 6px 8px;
    border: none;
    background: none;
    text-align: left;
    color: inherit;
    border-radius: var(--radius-sm);
  }
  .match:hover {
    background: var(--color-hover);
  }
  .art {
    width: 36px;
    flex: none;
    border-radius: var(--radius-xs);
    overflow: hidden;
  }
  .text {
    display: flex;
    flex-direction: column;
    gap: 2px;
    min-width: 0;
  }
  .name {
    font-size: 14px;
    font-weight: 600;
  }
  .sub {
    font-size: 12px;
    color: var(--color-text-2);
  }
  .row {
    display: flex;
    justify-content: flex-end;
    gap: 8px;
  }
</style>
