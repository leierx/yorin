<script lang="ts">
  import { goto } from '$app/navigation';
  import Icon from '$lib/ds/components/Icon.svelte';
  import { libraryTitle } from '$lib/tracking/titles';
  import { personal } from '../personal.svelte';
  import { readerHref } from '../stores.svelte';
  import { queueNextOffer, type QueueOffer } from './resolve';

  /**
   * At the end of a series: the next queued series with chapters left (iOS `QueueNextOffer`), opening at its next
   * chapter. Shows nothing when the queue holds no other series to read.
   */
  let { mangaId }: { mangaId: number } = $props();

  let offer = $state<QueueOffer | null>(null);
  $effect(() => {
    const id = mangaId;
    const queue = [...personal.queue];
    offer = null;
    if (!Number.isFinite(id)) return;
    void queueNextOffer(id, queue)
      .then((o) => (offer = o))
      .catch(() => (offer = null));
  });
</script>

{#if offer}
  {@const o = offer}
  <button
    type="button"
    class="next"
    data-testid="queue-next"
    onclick={() => void goto(readerHref(o.entry.id, o.chapterId))}
  >
    <Icon name="list-start" size={16} />
    <span>Next in queue: {libraryTitle(o.entry.title, 'manga')}</span>
  </button>
{/if}

<style>
  .next {
    display: inline-flex;
    align-items: center;
    gap: 8px;
    max-width: 100%;
    height: 38px;
    padding: 0 16px;
    border: 0;
    border-radius: 999px;
    background: var(--mode-accent, var(--color-primary));
    color: var(--mode-on, #fff);
    font: 650 13.5px/1 var(--font-sans);
    cursor: pointer;
    transition: transform var(--dur-fast) var(--ease-spring);
  }
  .next span {
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .next:hover {
    transform: translateY(-1px);
  }
  .next:active {
    transform: scale(0.97);
  }
</style>
