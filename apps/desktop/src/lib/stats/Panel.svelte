<script lang="ts">
  import type { Snippet } from 'svelte';
  import Card from '$lib/ds/components/Card.svelte';
  import Icon from '$lib/ds/components/Icon.svelte';

  /** A titled card on the stats pages (the iOS `CardHeader` + `themedCard`). */
  let {
    title,
    icon,
    children,
    actions,
  }: { title: string; icon: string; children: Snippet; actions?: Snippet } = $props();
</script>

<section>
  <header>
    <h2 class="t-headline"><Icon name={icon} size={15} />{title}</h2>
    {#if actions}<div class="actions">{@render actions()}</div>{/if}
  </header>
  <Card padding={16}>{@render children()}</Card>
</section>

<style>
  section {
    display: flex;
    flex-direction: column;
    gap: 8px;
    min-width: 0;
  }
  header {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 12px;
  }
  h2 {
    display: flex;
    align-items: center;
    gap: 8px;
    margin: 0;
    color: var(--color-text-2);
  }
  .actions {
    display: flex;
    gap: 8px;
  }
</style>
