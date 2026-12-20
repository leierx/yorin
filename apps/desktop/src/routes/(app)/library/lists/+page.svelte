<script lang="ts">
  import { goto } from '$app/navigation';
  import Page from '$lib/components/Page.svelte';
  import Button from '$lib/ds/components/Button.svelte';
  import EmptyState from '$lib/ds/components/EmptyState.svelte';
  import IconButton from '$lib/ds/components/IconButton.svelte';
  import ListRow from '$lib/ds/components/ListRow.svelte';
  import Group from '$lib/ds/components/Group.svelte';
  import { contextMenu, type MenuItem } from '$lib/ds/components/contextmenu.svelte';
  import ConfirmSheet from '$lib/manga/ConfirmSheet.svelte';
  import ListNameSheet from '$lib/manga/extras/ListNameSheet.svelte';
  import type { TopList } from '$lib/manga/personal';
  import { personal } from '$lib/manga/personal.svelte';
  import { plural } from '$lib/manga/format';

  /** Personal top lists (iOS `TopListsView`): user-named, ordered lists of series. Create, rename, reorder, delete. */
  let naming = $state<{ list: TopList | null } | null>(null);
  let nameOpen = $state(false);
  let deleting = $state<TopList | null>(null);
  let confirmOpen = $state(false);

  function menu(list: TopList, i: number): MenuItem[] {
    return [
      { label: 'Open', icon: 'forward', run: () => void goto(`/library/lists/${list.id}`) },
      {
        label: 'Rename',
        icon: 'pencil',
        run: () => {
          naming = { list };
          nameOpen = true;
        },
      },
      { label: 'Move up', icon: 'arrow-up', disabled: i === 0, run: () => personal.moveList(i, i - 1) },
      {
        label: 'Move down',
        icon: 'arrow-down',
        disabled: i === personal.lists.length - 1,
        run: () => personal.moveList(i, i + 1),
      },
      { separator: true },
      {
        label: 'Delete',
        icon: 'trash',
        danger: true,
        run: () => {
          deleting = list;
          confirmOpen = true;
        },
      },
    ];
  }

  function newList() {
    naming = { list: null };
    nameOpen = true;
  }
  function saved(name: string) {
    const target = naming?.list;
    if (target) personal.saveList({ ...target, name });
    else void goto(`/library/lists/${personal.createList(name).id}`);
  }
</script>

<Page title="Top lists" eyebrow="Library" subtitle="Rank your favourites" width="narrow">
  {#snippet actions()}
    <Button variant="primary" icon="plus" onclick={newList}>New list</Button>
  {/snippet}

  {#if !personal.lists.length}
    <EmptyState
      icon="list-ordered"
      title="No lists yet"
      message="Rank your favourites. Add series from a list, or from a series' page."
    >
      {#snippet actions()}<Button variant="primary" icon="plus" onclick={newList}>New list</Button>{/snippet}
    </EmptyState>
  {:else}
    <Group footer="Rank your favourites. Add series from a list, or from a series' page.">
      {#each personal.lists as list, i (list.id)}
        <div class="item" use:contextMenu={() => menu(list, i)}>
          <ListRow
            title={list.name}
            subtitle={plural(list.series.length, 'series', 'series')}
            icon="list-ordered"
            color="blue"
            href="/library/lists/{list.id}"
            chevron
          />
          <span class="tools">
            <IconButton
              icon="arrow-up"
              label="Move up"
              size="sm"
              disabled={i === 0}
              onclick={() => personal.moveList(i, i - 1)}
            />
            <IconButton
              icon="arrow-down"
              label="Move down"
              size="sm"
              disabled={i === personal.lists.length - 1}
              onclick={() => personal.moveList(i, i + 1)}
            />
          </span>
        </div>
      {/each}
    </Group>
  {/if}
</Page>

<ListNameSheet
  bind:open={nameOpen}
  title={naming?.list ? 'Rename list' : 'New top list'}
  name={naming?.list?.name ?? ''}
  onsave={saved}
/>
<ConfirmSheet
  bind:open={confirmOpen}
  title="Delete list?"
  message={`"${deleting?.name ?? ''}" will be removed. The series stay in your library.`}
  confirm="Delete"
  onconfirm={() => deleting && personal.deleteList(deleting.id)}
/>

<style>
  .item {
    position: relative;
  }
  .tools {
    position: absolute;
    right: 44px;
    top: 50%;
    transform: translateY(-50%);
    display: none;
    gap: 2px;
  }
  .item:hover .tools,
  .item:focus-within .tools {
    display: flex;
  }
</style>
