<script lang="ts">
  import { goto } from '$app/navigation';
  import type { PaperbackOutcome } from '$lib/api/types';
  import Button from '$lib/ds/components/Button.svelte';
  import Group from '$lib/ds/components/Group.svelte';
  import Icon from '$lib/ds/components/Icon.svelte';
  import ListRow from '$lib/ds/components/ListRow.svelte';
  import { plural } from './format';
  import SourceIcon from './SourceIcon.svelte';

  /**
   * What a Paperback restore brought in, with each Paperback source's titles to move onto a Yorin source (iOS
   * `PaperbackRestoreView`). Paperback extensions don't run in Yorin: the titles are in the library with their
   * saved details and progress, and Migration finds each one on a Yorin source by title.
   */
  let { outcome, ondone }: { outcome: PaperbackOutcome; ondone: () => void } = $props();

  const n = (v: number) => v.toLocaleString('en-GB');
  const counts = $derived([
    ['Titles', outcome.titles],
    ['Categories', outcome.categories],
    ['Chapters', outcome.chapters],
    ['Read', outcome.read],
  ] as const);

  function find(id?: string) {
    ondone();
    void goto(id ? `/migrate/${id}` : '/migrate');
  }
</script>

<div class="result">
  <div class="head">
    <span class="badge"><Icon name="check" size={24} stroke={2.6} /></span>
    <h2 class="t-title3">Restored from Paperback</h2>
    <p class="t-2">Your titles, categories and reading progress are in your library.</p>
  </div>

  <Group>
    {#each counts as [label, value] (label)}
      <ListRow title={label}>
        {#snippet trailing()}<span class="count tabular">{n(value)}</span>{/snippet}
      </ListRow>
    {/each}
  </Group>

  {#if outcome.sources.length}
    <Group
      header="Sources to connect · {outcome.sources.length}"
      footer="Paperback extensions don't run in Yorin. Titles show in your library with their saved details and progress. Find moves each one to a Yorin source by title and keeps what you read."
    >
      {#each outcome.sources as s (s.id)}
        <ListRow
          title={s.name}
          subtitle={s.installedName
            ? `${plural(s.titles, 'title')} · Same name as ${s.installedName}`
            : `${plural(s.titles, 'title')} · not installed`}
        >
          {#snippet leading()}<SourceIcon src={null} name={s.name} size={34} />{/snippet}
          {#snippet trailing()}<Button variant="secondary" size="sm" onclick={() => find(s.id)}>
              Find
            </Button>{/snippet}
        </ListRow>
      {/each}
    </Group>
  {/if}

  <div class="actions">
    <Button variant="ghost" onclick={ondone}>Done</Button>
    {#if outcome.sources.length}
      <Button variant="primary" onclick={() => find()}>Find all on my sources</Button>
    {/if}
  </div>
</div>

<style>
  .result {
    display: flex;
    flex-direction: column;
    gap: 16px;
  }
  .head {
    display: flex;
    flex-direction: column;
    align-items: center;
    text-align: center;
    gap: 6px;
  }
  .badge {
    width: 48px;
    height: 48px;
    border-radius: 50%;
    display: grid;
    place-items: center;
    background: color-mix(in srgb, var(--color-success) 18%, transparent);
    color: var(--color-success);
  }
  .count {
    color: var(--color-text-2);
  }
  .actions {
    display: flex;
    justify-content: flex-end;
    gap: 8px;
  }
</style>
