<script lang="ts">
  import Card from '$lib/ds/components/Card.svelte';
  import Icon from '$lib/ds/components/Icon.svelte';

  /** A headline number with an icon, as the iOS `StatTile`. */
  let {
    title,
    value,
    icon,
    color = 'var(--color-primary)',
    detail,
  }: { title: string; value: string; icon: string; color?: string; detail?: string | null } = $props();
</script>

<Card padding={14}>
  <div class="tile">
    <span class="glyph" style:--c={color}><Icon name={icon} size={16} /></span>
    <div class="text">
      <span class="t-caption t-2">{title}</span>
      <span class="value">{value}</span>
      {#if detail}<span class="t-caption t-2">{detail}</span>{/if}
    </div>
  </div>
</Card>

<style>
  .tile {
    display: flex;
    gap: 12px;
    align-items: flex-start;
  }
  .glyph {
    display: grid;
    place-items: center;
    width: 32px;
    height: 32px;
    border-radius: var(--radius-md);
    color: var(--c);
    background: color-mix(in srgb, var(--c) 16%, transparent);
    flex: none;
  }
  .text {
    display: flex;
    flex-direction: column;
    gap: 2px;
    min-width: 0;
  }
  .value {
    font-size: 22px;
    font-weight: 700;
    font-variant-numeric: tabular-nums;
    line-height: 1.15;
  }
</style>
