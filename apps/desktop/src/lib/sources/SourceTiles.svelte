<script lang="ts">
  import { goto } from '$app/navigation';
  import Button from '$lib/ds/components/Button.svelte';
  import Icon from '$lib/ds/components/Icon.svelte';
  import { addonHref, addonsFor } from '$lib/media/addon-browse';
  import SourceMark from '$lib/media/SourceMark.svelte';
  import type { StremioAddon } from '$lib/media/types';

  /**
   * "Your sources" on Sources › Anime and Movies & TV: the installed add-ons that list under the mode (CloudStream
   * extensions by their types, Stremio add-ons with catalogs), each a tile that opens its browse page. Nothing
   * installed: a line and a button to where repositories are added.
   */
  let { addons, mode }: { addons: StremioAddon[] | null; mode: 'anime' | 'movies' } = $props();

  const tiles = $derived(addons ? addonsFor(addons, mode) : []);
</script>

{#if addons}
  <section class="yours" aria-label="Your sources">
    <h2 class="t-title3">Your sources</h2>
    {#if tiles.length}
      <div class="tiles">
        {#each tiles as a (a.key)}
          <a class="tile" href={addonHref(a.key)}>
            <SourceMark
              name={a.name}
              kind={a.cloudStream ? 'cloudstream' : 'stremio'}
              iconUrl={a.logo}
              size={34}
            />
          </a>
        {/each}
      </div>
    {:else}
      <div class="empty">
        <Icon name="puzzle" size={18} />
        <span class="msg"> Add a CloudStream repository to watch from its extensions here. </span>
        <Button size="sm" variant="mode" onclick={() => void goto('/settings/server')}>
          Add a repository
        </Button>
      </div>
    {/if}
  </section>
{/if}

<style>
  .yours {
    display: flex;
    flex-direction: column;
    gap: 10px;
  }
  .tiles {
    display: flex;
    flex-wrap: wrap;
    gap: 10px;
  }
  .tile {
    display: flex;
    align-items: center;
    min-width: 200px;
    max-width: 280px;
    padding: 12px 14px;
    border-radius: var(--radius-lg, 14px);
    background: var(--color-card);
    box-shadow: inset 0 0 0 1px var(--color-hairline);
    color: var(--color-text);
    text-decoration: none;
    font-size: 14px;
    transition: background var(--dur-fast);
  }
  .tile:hover {
    background: var(--color-fill);
  }
  .empty {
    display: flex;
    align-items: center;
    gap: 10px;
    padding: 12px 14px;
    border-radius: var(--radius-lg, 14px);
    background: var(--color-card);
    box-shadow: inset 0 0 0 1px var(--color-hairline);
    color: var(--color-text-2);
    font-size: 14px;
  }
  .msg {
    flex: 1;
  }
</style>
