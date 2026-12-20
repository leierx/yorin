<script lang="ts">
  import { goto } from '$app/navigation';
  import { onMount } from 'svelte';
  import type { LibraryEntry } from '$lib/api/types';
  import Page from '$lib/components/Page.svelte';
  import Button from '$lib/ds/components/Button.svelte';
  import EmptyState from '$lib/ds/components/EmptyState.svelte';
  import Icon from '$lib/ds/components/Icon.svelte';
  import Group from '$lib/ds/components/Group.svelte';
  import ListRow from '$lib/ds/components/ListRow.svelte';
  import Toggle from '$lib/ds/components/Toggle.svelte';
  import { plural } from '$lib/manga/format';
  import SourceIcon from '$lib/manga/SourceIcon.svelte';
  import { library, sources } from '$lib/manga/stores.svelte';
  import { healthMonitor as hm } from '$lib/sources/monitor.svelte';
  import { ago, errorSummary, sortWorstFirst, statusLabel, type CheckStatus } from '$lib/sources/monitor';

  /** Source health (iOS SourceHealthView): how each source your library uses has been doing, and what to do about it. */
  const now = $derived(Date.now());

  onMount(() => {
    hm.load();
    void library.load();
    void sources.load();
  });

  const rows = $derived.by(() => {
    // eslint-disable-next-line svelte/prefer-svelte-reactivity -- built and dropped inside this derivation.
    const byId = new Map<string, { id: string; name: string; count: number; titles: LibraryEntry[] }>();
    for (const e of library.entries) {
      const g = byId.get(e.sourceId) ?? {
        id: e.sourceId,
        name: e.sourceName || `Source ${e.sourceId}`,
        count: 0,
        titles: [],
      };
      g.count++;
      g.titles.push(e);
      byId.set(e.sourceId, g);
    }
    const list = [...byId.values()].filter((g) => !sources.list.find((s) => s.id === g.id)?.isLocal);
    return sortWorstFirst(list.map((g) => ({ ...g, record: hm.records[g.id] })));
  });
  /** Sources whose series list is open. */
  let open = $state<Record<string, boolean>>({});
  const sortedTitles = (list: LibraryEntry[]) =>
    [...list].sort((a, b) => a.title.localeCompare(b.title, undefined, { sensitivity: 'base' }));
  const infoOf = (id: string) => sources.list.find((s) => s.id === id);
  const busy = $derived(Object.values(hm.checking).some(Boolean));
  const footer = $derived(
    `${
      hm.enabled
        ? 'Each source is checked once a day, while Yorin is open, by loading the chapter list of one of its series.'
        : 'Daily checks are off.'
    }${hm.lastCheck ? ` Last check ${ago(hm.lastCheck, now)}.` : ''}`,
  );
  const tone = (s: CheckStatus) =>
    s === 'healthy'
      ? 'ok'
      : s === 'unknown'
        ? 'info'
        : s === 'degraded' || s === 'needsCloudflare'
          ? 'warn'
          : 'bad';
</script>

<Page
  title="Source health"
  eyebrow="Manga"
  subtitle="How each source your library uses has been doing, and what to do about it."
  width="narrow"
>
  {#snippet actions()}
    <Button variant="secondary" icon="retry" loading={busy} onclick={() => void hm.check()}>Check all</Button>
  {/snippet}
  {#if !library.loaded}
    <p class="t-2">Loading…</p>
  {:else if !rows.length}
    <EmptyState
      icon="library"
      title="No sources in use"
      message="Sources your library series come from show here."
    />
  {:else}
    <Group header="Checks" {footer}>
      <ListRow
        title="Daily source health check"
        subtitle="Not on a metered or offline connection"
        icon="shield"
        color="green"
      >
        {#snippet trailing()}
          <Toggle label="Daily source health check" checked={hm.enabled} onchange={(v) => hm.setEnabled(v)} />
        {/snippet}
      </ListRow>
    </Group>
    <Group header="Sources in your library">
      {#each rows as r (r.id)}
        {@const info = infoOf(r.id)}
        {@const st = hm.status(r.id)}
        <ListRow
          title={r.name}
          subtitle={[
            statusLabel(st),
            r.record?.lastSuccess ? `last worked ${ago(r.record.lastSuccess, now)}` : '',
            st !== 'healthy' ? (errorSummary(r.record) ?? '') : '',
          ]
            .filter(Boolean)
            .join(' · ')}
        >
          {#snippet leading()}
            <SourceIcon src={info?.iconUrl ?? null} name={r.name} local={false} size={32} />
          {/snippet}
          {#snippet trailing()}
            <span class="row">
              <span class="dot {tone(st)}" aria-hidden="true"></span>
              <span class="t-2 tabular">{plural(r.count, 'series', 'series')}</span>
              <Button
                size="sm"
                variant="secondary"
                loading={hm.checking[r.id]}
                onclick={() => void hm.check(r.id)}
              >
                Check now
              </Button>
              {#if st === 'failing' || st === 'dead' || st === 'needsCloudflare'}
                <Button size="sm" variant="secondary" onclick={() => goto(`/migrate/${r.id}`)}>
                  Migrate these
                </Button>
              {/if}
            </span>
          {/snippet}
        </ListRow>
        {#if st !== 'healthy' && st !== 'unknown' && r.titles.length}
          <button
            type="button"
            class="aff-head"
            aria-expanded={!!open[r.id]}
            onclick={() => (open = { ...open, [r.id]: !open[r.id] })}
          >
            <Icon name={open[r.id] ? 'chevron-down' : 'forward'} size={12} stroke={2.4} />
            {r.titles.length === 1 ? '1 affected series' : `${r.titles.length} affected series`}
          </button>
          {#if open[r.id]}
            {#each sortedTitles(r.titles) as t (t.id)}
              <div class="aff">
                <span class="aff-title">{t.title}</span>
                <Button size="sm" variant="secondary" onclick={() => goto(`/migrate/manga/${t.id}`)}>
                  Find on another source
                </Button>
              </div>
            {/each}
          {/if}
        {/if}
      {/each}
    </Group>
  {/if}
</Page>

<style>
  .aff-head {
    display: flex;
    align-items: center;
    gap: var(--space-2);
    width: 100%;
    padding: var(--space-2) var(--space-4);
    background: transparent;
    border: 0;
    color: var(--color-text-2);
    font-size: 12px;
    font-weight: 600;
    text-align: left;
  }
  .aff {
    display: flex;
    align-items: center;
    gap: var(--space-3, 12px);
    padding: var(--space-1) var(--space-4) var(--space-1) var(--space-6, 32px);
  }
  .aff-title {
    flex: 1;
    min-width: 0;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
    font-size: 13px;
  }
  .row {
    display: flex;
    align-items: center;
    gap: var(--space-2);
  }
  .dot {
    width: 8px;
    height: 8px;
    border-radius: 50%;
    background: var(--color-text-3);
  }
  .dot.ok {
    background: var(--sys-green);
  }
  .dot.warn {
    background: var(--sys-orange);
  }
  .dot.bad {
    background: var(--sys-red);
  }
</style>
