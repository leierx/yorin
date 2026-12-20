<script lang="ts">
  import { goto } from '$app/navigation';
  import { api, errorText } from '$lib/api';
  import type { UpdatePreviewEntry } from '$lib/api/types';
  import Page from '$lib/components/Page.svelte';
  import Button from '$lib/ds/components/Button.svelte';
  import EmptyState from '$lib/ds/components/EmptyState.svelte';
  import IconButton from '$lib/ds/components/IconButton.svelte';
  import SearchField from '$lib/ds/components/SearchField.svelte';
  import Segmented from '$lib/ds/components/Segmented.svelte';
  import Skeleton from '$lib/ds/components/Skeleton.svelte';
  import type { MenuItem } from '$lib/ds/components/contextmenu.svelte';
  import { statusLabel } from '$lib/manga/format';
  import StatusChip from '$lib/manga/extras/StatusChip.svelte';
  import TitleRow from '$lib/manga/extras/TitleRow.svelte';
  import { trackBadge } from '$lib/manga/extras/trackBadge';
  import { mangaHref, updateJob } from '$lib/manga/stores.svelte';
  import { trackStatuses } from '$lib/manga/smart';
  import {
    buildPreview,
    matchingPreview,
    previewSummary,
    reasonExplanation,
    reasonSetting,
    reasonTitle,
    trackSummary,
  } from '$lib/manga/updatePreview';
  import { ui } from '$lib/stores/ui.svelte';
  import { libraryTitle } from '$lib/tracking/titles';

  /**
   * "What gets updated" (iOS `LibraryUpdatePreviewView`): the series a full library update checks, and the skipped ones
   * grouped by reason, each with the setting behind it. Series can be set to never or always update from here.
   */
  let rows = $state<UpdatePreviewEntry[] | null>(null);
  let filter = $state<'will' | 'skipped'>('will');
  let query = $state('');
  let error = $state<string | null>(null);

  async function load() {
    try {
      rows = await api.updatePreview();
      error = null;
    } catch (e) {
      error = errorText(e);
    }
  }

  $effect(() => {
    void load();
    let off: (() => void) | undefined;
    let gone = false;
    void api.onLibraryChanged(() => void load()).then((u) => (gone ? u() : (off = u)));
    return () => {
      gone = true;
      off?.();
    };
  });

  const preview = $derived(rows ? buildPreview(rows) : null);
  const shown = $derived(preview ? matchingPreview(preview, query) : null);
  const progress = $derived(updateJob.progress);

  async function setNever(row: UpdatePreviewEntry, never: boolean) {
    try {
      await api.setNeverUpdate(row.entry.id, never);
      await load();
    } catch (e) {
      ui.toast({ title: 'Could not save', detail: errorText(e), tone: 'danger' });
    }
  }

  function menu(row: UpdatePreviewEntry): MenuItem[] {
    return [
      { label: 'Open series', icon: 'manga', run: () => void goto(mangaHref(row.entry.id)) },
      row.never
        ? { label: 'Always update', icon: 'refresh', run: () => void setNever(row, false) }
        : { label: 'Never update this', icon: 'circle-x', run: () => void setNever(row, true) },
    ];
  }

  const empty = $derived(
    query
      ? 'No matches.'
      : filter === 'will'
        ? 'A library update would check nothing.'
        : 'Nothing is skipped.',
  );
</script>

{#snippet entryRow(row: UpdatePreviewEntry)}
  {@const track = trackSummary(row.entry)}
  <TitleRow
    id={row.entry.id}
    title={libraryTitle(row.entry.title, 'manga')}
    cover={row.entry.thumbnailUrl}
    subtitle={row.entry.sourceName}
    menu={() => menu(row)}
  >
    {#snippet chips()}
      {#if row.entry.status > 0}<StatusChip title={statusLabel(row.entry.status)} />{/if}
      {#if track !== null}
        <StatusChip
          title={trackStatuses.find((t) => t.value === track)?.title ?? ''}
          icon={trackBadge[track]?.icon}
          tone={trackBadge[track]?.tone}
        />
      {/if}
      {#if row.never}<StatusChip title="Never updates" icon="circle-x" tone="warning" />{/if}
    {/snippet}
    {#snippet trailing()}
      {#if row.never}
        <IconButton
          icon="refresh"
          label="Always update"
          size="sm"
          onclick={() => void setNever(row, false)}
        />
      {:else}
        <IconButton
          icon="circle-x"
          label="Never update this"
          size="sm"
          onclick={() => void setNever(row, true)}
        />
      {/if}
    {/snippet}
  </TitleRow>
{/snippet}

<Page
  title="What gets updated"
  eyebrow="Library"
  subtitle={preview ? previewSummary(preview) : 'Checking your library…'}
  width="narrow"
>
  {#snippet actions()}
    <div class="search"><SearchField bind:value={query} placeholder="Search series" /></div>
    <Button
      variant="primary"
      icon="refresh"
      loading={updateJob.running}
      disabled={updateJob.running || !preview?.willUpdate.length}
      onclick={() => void updateJob.start()}
    >
      {#if progress?.running}Updating {progress.done} of {progress.total}…{:else}Update these now{/if}
    </Button>
  {/snippet}

  <Segmented
    label="Show"
    bind:value={filter}
    options={[
      { value: 'will', label: 'Will update' },
      { value: 'skipped', label: 'Skipped' },
    ]}
  />

  {#if error}
    <EmptyState icon="alert" title="Couldn't check the library" message={error}>
      {#snippet actions()}<Button onclick={() => void load()}>Try again</Button>{/snippet}
    </EmptyState>
  {:else if !shown}
    <div class="list"><Skeleton height="64px" /><Skeleton height="64px" /><Skeleton height="64px" /></div>
  {:else if filter === 'will'}
    {#if shown.willUpdate.length}
      <div class="card">
        {#each shown.willUpdate as row (row.entry.id)}{@render entryRow(row)}{/each}
      </div>
    {:else}
      <p class="none">{empty}</p>
    {/if}
  {:else if shown.skipped.length}
    {#each shown.skipped as group (group.reason)}
      <section class="group">
        <h2 class="head">{reasonTitle[group.reason]} · {group.entries.length}</h2>
        <div class="why">
          <p>{reasonExplanation[group.reason]}</p>
          {#if reasonSetting[group.reason]}
            {@const setting = reasonSetting[group.reason]!}
            <a href={setting.href} class="setting">{setting.title}</a>
          {/if}
        </div>
        <div class="card">
          {#each group.entries as row (row.entry.id)}{@render entryRow(row)}{/each}
        </div>
      </section>
    {/each}
  {:else}
    <p class="none">{empty}</p>
  {/if}
</Page>

<style>
  .search {
    width: 240px;
  }
  .card {
    background: var(--color-card);
    border-radius: var(--radius-lg);
    overflow: hidden;
    box-shadow: inset 0 0 0 1px var(--color-hairline);
  }
  .list {
    display: flex;
    flex-direction: column;
    gap: 8px;
  }
  .group {
    display: flex;
    flex-direction: column;
    gap: 8px;
  }
  .head {
    margin: 0;
    padding-left: 4px;
    font-size: 15px;
    font-weight: 700;
    color: var(--color-text-2);
  }
  .why {
    display: flex;
    align-items: baseline;
    justify-content: space-between;
    gap: 16px;
    padding: 0 4px;
    font-size: 13px;
    color: var(--color-text-2);
  }
  .why p {
    margin: 0;
  }
  .setting {
    flex: none;
    font-weight: 600;
    color: var(--color-accent-text);
  }
  .none {
    text-align: center;
    color: var(--color-text-2);
    padding: 32px 0;
  }
</style>
