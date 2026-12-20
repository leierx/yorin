<script lang="ts">
  import { goto } from '$app/navigation';
  import { page } from '$app/state';
  import { api, errorText } from '$lib/api';
  import type { LibraryEntry } from '$lib/api/types';
  import Page from '$lib/components/Page.svelte';
  import Button from '$lib/ds/components/Button.svelte';
  import EmptyState from '$lib/ds/components/EmptyState.svelte';
  import Icon from '$lib/ds/components/Icon.svelte';
  import IconButton from '$lib/ds/components/IconButton.svelte';
  import SearchField from '$lib/ds/components/SearchField.svelte';
  import Sheet from '$lib/ds/components/Sheet.svelte';
  import type { MenuItem } from '$lib/ds/components/contextmenu.svelte';
  import ListNameSheet from '$lib/manga/extras/ListNameSheet.svelte';
  import TitleRow from '$lib/manga/extras/TitleRow.svelte';
  import Cover from '$lib/manga/Cover.svelte';
  import { seriesKey } from '$lib/manga/personal';
  import { resolveSeries } from '$lib/manga/extras/resolve';
  import { personal } from '$lib/manga/personal.svelte';
  import { libraryTitle } from '$lib/tracking/titles';

  /** One top list (iOS `TopListView`): its series in rank order. Reorder, remove, add from the library. */
  const id = $derived(page.params.id ?? '');
  const list = $derived(personal.list(id));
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
    const keys = [...(list?.series ?? [])];
    void resolveSeries(library, keys).then((m) => (found = m));
  });

  let adding = $state(false);
  let query = $state('');
  let renaming = $state(false);
  const choices = $derived(
    (library ?? []).filter(
      (e) => !query.trim() || e.title.toLowerCase().includes(query.trim().toLowerCase()),
    ),
  );
  const listed = $derived(new Set(list?.series ?? []));

  function move(from: number, to: number) {
    if (!list || to < 0 || to >= list.series.length) return;
    const series = [...list.series];
    const [item] = series.splice(from, 1);
    series.splice(to, 0, item!);
    personal.saveList({ ...list, series });
  }
  const score = (key: string) => {
    const s = personal.rating(key).score;
    return s ? `Your score: ${s}/10` : undefined;
  };
  function menu(key: string, i: number): MenuItem[] {
    return [
      { label: 'Move up', icon: 'arrow-up', disabled: i === 0, run: () => move(i, i - 1) },
      {
        label: 'Move down',
        icon: 'arrow-down',
        disabled: !list || i === list.series.length - 1,
        run: () => move(i, i + 1),
      },
      { label: 'Move to top', icon: 'arrow-up', disabled: i === 0, run: () => move(i, 0) },
      { separator: true },
      { label: 'Remove from list', icon: 'trash', danger: true, run: () => personal.toggleInList(id, key) },
    ];
  }

  let dragging = $state<number | null>(null);
  let over = $state<number | null>(null);
</script>

<Page title={list?.name ?? 'Top list'} eyebrow="Top lists" width="narrow">
  {#snippet actions()}
    {#if list}
      <IconButton icon="pencil" label="Rename" onclick={() => (renaming = true)} />
      <Button variant="primary" icon="plus" onclick={() => (adding = true)}>Add series</Button>
    {/if}
  {/snippet}

  {#if !list}
    <EmptyState
      icon="list-ordered"
      title="This list is gone"
      message="It was deleted on this or another computer."
    >
      {#snippet actions()}<Button onclick={() => void goto('/library/lists')}>All lists</Button>{/snippet}
    </EmptyState>
  {:else if error}
    <EmptyState icon="alert" title="Couldn't read the library" message={error} />
  {:else if !list.series.length}
    <EmptyState
      icon="list-ordered"
      title="Nothing ranked yet"
      message="Add series from your library, or from a series' page."
    >
      {#snippet actions()}<Button variant="primary" icon="plus" onclick={() => (adding = true)}>
          Add series
        </Button>{/snippet}
    </EmptyState>
  {:else}
    <div class="card">
      {#each list.series as key, i (key)}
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
            if (dragging !== null) move(dragging, i);
            dragging = over = null;
          }}
        >
          {#if e}
            <TitleRow
              id={e.id}
              title={libraryTitle(e.title, 'manga')}
              cover={e.thumbnailUrl}
              subtitle={score(key)}
              menu={() => menu(key, i)}
            >
              {#snippet lead()}{i + 1}{/snippet}
              {#snippet trailing()}
                <IconButton
                  icon="arrow-up"
                  label="Move up"
                  size="sm"
                  disabled={i === 0}
                  onclick={() => move(i, i - 1)}
                />
                <IconButton
                  icon="arrow-down"
                  label="Move down"
                  size="sm"
                  disabled={i === list.series.length - 1}
                  onclick={() => move(i, i + 1)}
                />
                <IconButton
                  icon="close"
                  label="Remove from list"
                  size="sm"
                  onclick={() => personal.toggleInList(id, key)}
                />
              {/snippet}
            </TitleRow>
          {:else}
            <div class="missing">
              <span>Series not found</span>
              <IconButton
                icon="close"
                label="Remove from list"
                size="sm"
                onclick={() => personal.toggleInList(id, key)}
              />
            </div>
          {/if}
        </div>
      {/each}
    </div>
  {/if}
</Page>

{#if list}
  <ListNameSheet
    bind:open={renaming}
    title="Rename list"
    name={list.name}
    onsave={(name) => personal.saveList({ ...list, name })}
  />
{/if}

<Sheet bind:open={adding} label="Add series" width={520} height="min(80vh, 640px)">
  <div class="pick">
    <h2 class="t-title3">Add series</h2>
    <SearchField bind:value={query} placeholder="Search library" />
    <div class="choices">
      {#each choices as e (e.id)}
        {@const key = seriesKey(e)}
        <button
          type="button"
          class="choice"
          aria-pressed={listed.has(key)}
          onclick={() => personal.toggleInList(id, key)}
        >
          <span class="art"><Cover src={e.thumbnailUrl} title={e.title} ratio="2 / 3" /></span>
          <span class="name">{libraryTitle(e.title, 'manga')}</span>
          <span class="tick" class:on={listed.has(key)}>
            <Icon name={listed.has(key) ? 'check-circle' : 'square'} size={20} />
          </span>
        </button>
      {:else}
        <p class="none">No matches.</p>
      {/each}
    </div>
    <div class="done"><Button variant="primary" onclick={() => (adding = false)}>Done</Button></div>
  </div>
</Sheet>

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
  .pick {
    display: flex;
    flex-direction: column;
    gap: 12px;
    height: 100%;
    min-height: 0;
  }
  .pick h2 {
    margin: 0;
  }
  .choices {
    flex: 1;
    min-height: 0;
    overflow-y: auto;
    display: flex;
    flex-direction: column;
  }
  .choice {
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
  .choice:hover {
    background: var(--color-hover);
  }
  .art {
    width: 36px;
    flex: none;
    border-radius: var(--radius-xs);
    overflow: hidden;
  }
  .name {
    flex: 1;
    min-width: 0;
    font-size: 14px;
    font-weight: 600;
  }
  .tick {
    color: var(--color-text-3);
  }
  .tick.on {
    color: var(--color-primary);
  }
  .done {
    display: flex;
    justify-content: flex-end;
  }
  .none {
    text-align: center;
    color: var(--color-text-2);
    padding: 24px 0;
  }
</style>
