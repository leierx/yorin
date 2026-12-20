<script lang="ts">
  import { goto } from '$app/navigation';
  import { api, errorText } from '$lib/api';
  import type { LibraryEntry } from '$lib/api/types';
  import Page from '$lib/components/Page.svelte';
  import Button from '$lib/ds/components/Button.svelte';
  import EmptyState from '$lib/ds/components/EmptyState.svelte';
  import IconButton from '$lib/ds/components/IconButton.svelte';
  import type { MenuItem } from '$lib/ds/components/contextmenu.svelte';
  import { resolveSeries } from '$lib/manga/extras/resolve';
  import { personal } from '$lib/manga/personal.svelte';
  import TitleRow from '$lib/manga/extras/TitleRow.svelte';
  import { libraryTitle } from '$lib/tracking/titles';

  /**
   * The binge queue (iOS `BingeQueueView`): series lined up to read next, in the reader's order. Reorder with the arrows
   * or the right-click menu, take one out; finishing a series offers the next one with chapters left.
   */
  let library = $state<LibraryEntry[] | null>(null);
  let error = $state<string | null>(null);
  $effect(() => {
    api
      .library()
      .then((l) => (library = l))
      .catch((e) => (error = errorText(e)));
  });
  // Library titles, and stored ones outside it for the rest of the keys.
  let found = $state(new Map<string, LibraryEntry>());
  $effect(() => {
    if (!library) return;
    const keys = [...personal.queue];
    void resolveSeries(library, keys).then((m) => (found = m));
  });
  const unread = (e: LibraryEntry) =>
    e.unread === 0 ? 'All caught up' : e.unread === 1 ? '1 unread' : `${e.unread} unread`;

  function menu(key: string, i: number): MenuItem[] {
    const last = personal.queue.length - 1;
    return [
      { label: 'Move up', icon: 'arrow-up', disabled: i === 0, run: () => personal.moveQueue(i, i - 1) },
      {
        label: 'Move down',
        icon: 'arrow-down',
        disabled: i === last,
        run: () => personal.moveQueue(i, i + 1),
      },
      { label: 'Move to top', icon: 'arrow-up', disabled: i === 0, run: () => personal.moveQueue(i, 0) },
      { separator: true },
      { label: 'Take out of queue', icon: 'trash', danger: true, run: () => personal.removeFromQueue(key) },
    ];
  }

  // Dragging a row onto another moves it there.
  let dragging = $state<number | null>(null);
  let over = $state<number | null>(null);
  function drop(to: number) {
    if (dragging !== null) personal.moveQueue(dragging, to);
    dragging = over = null;
  }
</script>

<Page
  title="Binge queue"
  eyebrow="Library"
  subtitle={personal.queue.length ? `${personal.queue.length} lined up` : undefined}
  width="narrow"
>
  {#if error}
    <EmptyState icon="alert" title="Couldn't read the library" message={error} />
  {:else if !personal.queue.length}
    <EmptyState
      icon="list-start"
      title="Nothing queued"
      message="Line up series to binge, one after another. Add them from a series' page or by right-clicking a cover in the library."
    >
      {#snippet actions()}<Button onclick={() => void goto('/library')}>Open the library</Button>{/snippet}
    </EmptyState>
  {:else}
    <div class="card">
      {#each personal.queue as key, i (key)}
        {@const e = found.get(key)}
        <div
          class="slot"
          class:over={over === i && dragging !== null && dragging !== i}
          role="listitem"
          draggable="true"
          ondragstart={() => (dragging = i)}
          ondragover={(ev) => {
            ev.preventDefault();
            over = i;
          }}
          ondragend={() => (dragging = over = null)}
          ondrop={(ev) => {
            ev.preventDefault();
            drop(i);
          }}
        >
          {#if e}
            <TitleRow
              id={e.id}
              title={libraryTitle(e.title, 'manga')}
              cover={e.thumbnailUrl}
              subtitle={unread(e)}
              menu={() => menu(key, i)}
            >
              {#snippet lead()}{i + 1}{/snippet}
              {#snippet trailing()}
                <IconButton
                  icon="arrow-up"
                  label="Move up"
                  size="sm"
                  disabled={i === 0}
                  onclick={() => personal.moveQueue(i, i - 1)}
                />
                <IconButton
                  icon="arrow-down"
                  label="Move down"
                  size="sm"
                  disabled={i === personal.queue.length - 1}
                  onclick={() => personal.moveQueue(i, i + 1)}
                />
                <IconButton
                  icon="close"
                  label="Take out of queue"
                  size="sm"
                  onclick={() => personal.removeFromQueue(key)}
                />
              {/snippet}
            </TitleRow>
          {:else}
            <div class="missing">
              <span>Series not found</span>
              <IconButton
                icon="close"
                label="Take out of queue"
                size="sm"
                onclick={() => personal.removeFromQueue(key)}
              />
            </div>
          {/if}
        </div>
      {/each}
    </div>
    <p class="foot">
      Add series from their page or by right-clicking a cover in the library. When you finish a series, the
      reader offers the next one with chapters left.
    </p>
  {/if}
</Page>

<style>
  .card {
    background: var(--color-card);
    border-radius: var(--radius-lg);
    overflow: hidden;
    box-shadow: inset 0 0 0 1px var(--color-hairline);
  }
  .slot.over {
    box-shadow: inset 0 2px 0 var(--color-primary);
  }
  .missing {
    display: flex;
    align-items: center;
    justify-content: space-between;
    padding: 14px 18px;
    color: var(--color-text-2);
  }
  .foot {
    padding: 0 4px;
    font-size: 12px;
    color: var(--color-text-2);
  }
</style>
