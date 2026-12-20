<script lang="ts">
  import Icon from '$lib/ds/components/Icon.svelte';
  import { kindLabel, sourceIcon, spokenSource, type WatchSourceKind } from './watch-source';

  /**
   * A source as "Watching from" and "Playing from" show it: its icon (its own, else the kind's generic one), its
   * name (truncates first) and a small quiet capsule with the kind. Reads aloud as "AnimeUnity, CloudStream".
   */
  let {
    name,
    kind,
    iconUrl = null,
    size = 18,
    glass = false,
  }: {
    name: string;
    kind: WatchSourceKind | null;
    iconUrl?: string | null;
    size?: number;
    /** Over the player's scrims and the loading screen: light text. */
    glass?: boolean;
  } = $props();

  let failed = $state<string | null>(null);
  const icon = $derived(sourceIcon(iconUrl, kind, failed));
</script>

<span class="mark" class:glass role="group" aria-label={spokenSource(name, kind)}>
  <span class="ico" style:width="{size}px" style:height="{size}px" aria-hidden="true">
    {#if 'url' in icon}
      <img src={icon.url} alt="" loading="lazy" onerror={() => (failed = icon.url)} />
    {:else}
      <Icon name={icon.icon} size={Math.round(size * 0.8)} />
    {/if}
  </span>
  <span class="name">{name}</span>
  {#if kind}<span class="kind" aria-hidden="true">{kindLabel(kind)}</span>{/if}
</span>

<style>
  .mark {
    display: inline-flex;
    align-items: center;
    gap: 6px;
    min-width: 0;
  }
  .ico {
    flex: none;
    display: grid;
    place-items: center;
    border-radius: 5px;
    overflow: hidden;
    background: var(--color-fill-2);
    color: var(--color-text-2);
  }
  .glass .ico {
    background: rgb(255 255 255 / 0.16);
    color: #fff;
  }
  img {
    width: 100%;
    height: 100%;
    object-fit: cover;
  }
  .name {
    min-width: 0;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
    font-weight: 700;
  }
  .kind {
    flex: none;
    height: 18px;
    padding: 0 6px;
    display: inline-flex;
    align-items: center;
    border-radius: var(--radius-pill);
    font-size: 10.5px;
    font-weight: 600;
    letter-spacing: 0.01em;
    background: var(--color-fill-2);
    color: var(--color-text-2);
    white-space: nowrap;
  }
  .glass .kind {
    background: rgb(255 255 255 / 0.16);
    color: rgb(255 255 255 / 0.85);
  }
</style>
