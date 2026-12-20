<script lang="ts">
  import Icon from '$lib/ds/components/Icon.svelte';

  /** A small tinted capsule (iOS `StatusChip`): a source status, a tracker status, "Never updates". */
  let {
    title,
    icon,
    tone = 'neutral',
  }: {
    title: string;
    icon?: string;
    tone?: 'neutral' | 'info' | 'success' | 'warning' | 'danger';
  } = $props();
</script>

<span class="chip {tone}">
  {#if icon}<Icon name={icon} size={11} stroke={2.4} />{/if}
  {title}
</span>

<style>
  .chip {
    --tint: var(--color-text-2);
    display: inline-flex;
    align-items: center;
    gap: 4px;
    height: 20px;
    padding: 0 8px;
    border-radius: var(--radius-pill);
    font-size: 11px;
    font-weight: 600;
    white-space: nowrap;
    color: var(--tint);
    background: color-mix(in srgb, var(--tint) 14%, transparent);
  }
  .info {
    --tint: var(--color-primary);
  }
  .success {
    --tint: var(--color-success);
  }
  .warning {
    --tint: var(--color-warning);
  }
  .danger {
    --tint: var(--color-danger);
  }
</style>
