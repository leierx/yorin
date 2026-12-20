<script lang="ts">
  import { page } from '$app/state';
  import Button from '$lib/ds/components/Button.svelte';
  import EmptyState from '$lib/ds/components/EmptyState.svelte';
  import SearchField from '$lib/ds/components/SearchField.svelte';
  import Skeleton from '$lib/ds/components/Skeleton.svelte';
  import Page from '$lib/components/Page.svelte';
  import Shelf from '$lib/components/Shelf.svelte';
  import { errorText } from '$lib/api';
  import { mediaApi } from '$lib/media';
  import { appendPage, nextSkip } from '$lib/media/addon-browse';
  import type { AddonBrowse, MediaCard } from '$lib/media/types';
  import DiscoverPoster from '$lib/tracking/DiscoverPoster.svelte';
  import type { DiscoverCard } from '$lib/tracking';

  /**
   * An add-on opened as a source (iOS `StremioAddonBrowseView`): a shelf per catalog of its manifest, each paging
   * with "Load more", and search within the add-on. A title opens the normal media title page.
   */
  const key = $derived(decodeURIComponent(page.params.key ?? ''));

  let browse = $state<AddonBrowse | null>(null);
  let error = $state<string | null>(null);
  /** Shelf id -> its cards so far, and whether the last "Load more" came back empty. */
  let items = $state<Record<string, MediaCard[]>>({});
  let lastPage = $state<Record<string, number | null>>({});
  let busy = $state<Record<string, boolean>>({});

  let text = $state('');
  let submitted = $state('');
  let results = $state<MediaCard[] | null>(null);
  let searching = $state(false);
  let searchError = $state<string | null>(null);

  const asCard = (c: MediaCard): DiscoverCard => ({
    title: c.title,
    englishTitle: null,
    cover: c.thumbnailUrl,
    year: c.year,
    caption: c.caption,
    summary: null,
    kind: c.kind,
    card: c,
    query: c.title,
    url: '',
    because: null,
  });

  $effect(() => {
    const k = key;
    let alive = true;
    browse = null;
    error = null;
    items = {};
    lastPage = {};
    text = submitted = '';
    results = null;
    void mediaApi
      .addonBrowse(k)
      .then((b) => {
        if (!alive) return;
        browse = b;
        items = Object.fromEntries(b.shelves.map((s) => [s.id, s.items]));
      })
      .catch((e) => alive && (error = errorText(e)));
    return () => {
      alive = false;
    };
  });

  async function more(shelfId: string) {
    const shelf = browse?.shelves.find((s) => s.id === shelfId);
    if (!shelf || busy[shelfId]) return;
    const skip = nextSkip(shelf, items[shelfId]?.length ?? 0, lastPage[shelfId] ?? null);
    if (skip == null) return;
    busy[shelfId] = true;
    try {
      const got = await mediaApi.addonPage(key, shelfId, skip);
      const merged = appendPage(items[shelfId] ?? [], got);
      // A page that adds nothing new ends the shelf (an add-on that ignores `skip` repeats its first page).
      lastPage[shelfId] = merged.length - (items[shelfId]?.length ?? 0);
      items[shelfId] = merged;
    } catch (e) {
      error = errorText(e);
    } finally {
      busy[shelfId] = false;
    }
  }

  async function search() {
    const q = text.trim();
    submitted = q;
    searchError = null;
    if (!q) {
      results = null;
      return;
    }
    searching = true;
    try {
      const got = await mediaApi.addonSearch(key, q);
      if (q === submitted) results = got;
    } catch (e) {
      if (q === submitted) searchError = errorText(e);
    } finally {
      if (q === submitted) searching = false;
    }
  }
</script>

<svelte:head><title>{browse?.name ?? 'Add-on'} · Yorin</title></svelte:head>

<Page title={browse?.name ?? 'Add-on'} eyebrow="Source">
  {#snippet actions()}
    {#if browse?.searchable}
      <form
        class="search"
        onsubmit={(e) => {
          e.preventDefault();
          void search();
        }}
      >
        <SearchField bind:value={text} placeholder="Search {browse.name}" />
      </form>
    {/if}
  {/snippet}

  {#if error && !browse}
    <EmptyState icon="alert" title="Couldn't open this add-on" message={error} />
  {:else if !browse}
    <Skeleton width="30%" /><Skeleton width="100%" height="220px" />
  {:else if submitted}
    <section aria-label="Search results" class="results">
      {#if searching}
        <Skeleton width="100%" height="220px" />
      {:else if searchError}
        <EmptyState icon="alert" title="Couldn't search" message={searchError} />
      {:else if !results?.length}
        <EmptyState
          icon="search"
          title="No results"
          message="{browse.name} found nothing for “{submitted}”."
        />
      {:else}
        <div class="grid">
          {#each results as c (c.url)}<DiscoverPoster item={asCard(c)} width={150} />{/each}
        </div>
      {/if}
    </section>
  {:else if !browse.shelves.length}
    <EmptyState icon="film" title="Nothing to browse" message="{browse.name} has no catalogs to list." />
  {:else}
    {#each browse.shelves as s (s.id)}
      <Shelf title={s.name} subtitle={s.type.charAt(0).toUpperCase() + s.type.slice(1)}>
        {#each items[s.id] ?? [] as c (c.url)}<DiscoverPoster item={asCard(c)} width={150} />{/each}
        {#if nextSkip(s, items[s.id]?.length ?? 0, lastPage[s.id] ?? null) != null}
          <div class="more">
            <Button variant="secondary" size="sm" disabled={busy[s.id]} onclick={() => void more(s.id)}>
              {busy[s.id] ? 'Loading…' : 'Load more'}
            </Button>
          </div>
        {/if}
      </Shelf>
    {:else}
      <EmptyState icon="film" title="Nothing here yet" message="This add-on has no catalogs to list." />
    {/each}
  {/if}
</Page>

<style>
  .search {
    width: 280px;
  }
  .grid {
    display: grid;
    grid-template-columns: repeat(auto-fill, minmax(150px, 1fr));
    gap: 20px 16px;
  }
  .more {
    flex: none;
    display: grid;
    place-items: center;
    padding: 0 12px;
  }
</style>
