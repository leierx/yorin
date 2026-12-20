<script lang="ts">
  import type { Snippet } from 'svelte';
  import { goto } from '$app/navigation';
  import { contextMenu, type MenuItem } from '$lib/ds/components/contextmenu.svelte';
  import Cover from '../Cover.svelte';
  import { mangaHref } from '../stores.svelte';

  /** A title in a list (iOS `MangaListRow`): cover, title, a line under it, optional chips and a trailing control. */
  let {
    id,
    title,
    cover,
    subtitle,
    lead,
    chips,
    trailing,
    menu,
    onopen,
  }: {
    id: number;
    title: string;
    cover: string | null;
    subtitle?: string;
    lead?: Snippet;
    chips?: Snippet;
    trailing?: Snippet;
    menu?: MenuItem[] | (() => MenuItem[]);
    onopen?: () => void;
  } = $props();

  const open = () => (onopen ? onopen() : void goto(mangaHref(id)));
</script>

<div class="row" use:contextMenu={menu ?? []}>
  {#if lead}<span class="lead">{@render lead()}</span>{/if}
  <button type="button" class="main" onclick={open}>
    <span class="art"><Cover src={cover} {title} ratio="2 / 3" /></span>
    <span class="text">
      <span class="title">{title}</span>
      {#if subtitle}<span class="sub">{subtitle}</span>{/if}
      {#if chips}<span class="chips">{@render chips()}</span>{/if}
    </span>
  </button>
  {#if trailing}<span class="trail">{@render trailing()}</span>{/if}
</div>

<style>
  .row {
    display: flex;
    align-items: center;
    gap: 12px;
    padding: 8px 14px;
    min-height: 64px;
    border-top: 1px solid var(--color-hairline);
  }
  .row:first-child {
    border-top: none;
  }
  .row:hover {
    background: var(--color-hover);
  }
  .lead {
    min-width: 22px;
    text-align: center;
    font-variant-numeric: tabular-nums;
    font-weight: 700;
    color: var(--color-text-2);
  }
  .main {
    flex: 1;
    min-width: 0;
    display: flex;
    align-items: center;
    gap: 12px;
    border: none;
    background: none;
    padding: 0;
    text-align: left;
    color: inherit;
    border-radius: var(--radius-sm);
  }
  .art {
    width: 40px;
    flex: none;
    border-radius: var(--radius-xs);
    overflow: hidden;
  }
  .text {
    display: flex;
    flex-direction: column;
    gap: 3px;
    min-width: 0;
  }
  .title {
    font-size: 14px;
    font-weight: 600;
    overflow: hidden;
    display: -webkit-box;
    -webkit-line-clamp: 2;
    line-clamp: 2;
    -webkit-box-orient: vertical;
  }
  .sub {
    font-size: 12px;
    color: var(--color-text-2);
    white-space: nowrap;
    overflow: hidden;
    text-overflow: ellipsis;
  }
  .chips {
    display: flex;
    flex-wrap: wrap;
    gap: 6px;
  }
  .trail {
    display: flex;
    align-items: center;
    gap: 6px;
    flex: none;
  }
</style>
