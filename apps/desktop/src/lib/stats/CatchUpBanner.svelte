<script lang="ts">
  import { goto } from '$app/navigation';
  import { api } from '$lib/api';
  import type { Chapter } from '$lib/api/types';
  import Button from '$lib/ds/components/Button.svelte';
  import Icon from '$lib/ds/components/Icon.svelte';
  import { chapterNumber } from '$lib/manga/format';
  import { readerHref } from '$lib/manga/stores.svelte';
  import { habits } from './habits.svelte';
  import { catchUpDue } from './plan';

  /** "You stopped at Ch. 84 · 23 new since": a series left a month or more with unread chapters (iOS `CatchUp`). */
  let { mangaId, chapters }: { mangaId: number; chapters: Chapter[] } = $props();
  let lastRead = $state(0);

  $effect(() => {
    const id = mangaId;
    void api.seriesReading(id).then(
      (r) => (lastRead = r.lastRead ?? 0),
      () => (lastRead = 0),
    );
  });

  const unread = $derived(chapters.filter((c) => !c.read));
  // Oldest unread first (source order 0 is the newest).
  const next = $derived([...unread].sort((a, b) => b.sourceOrder - a.sourceOrder)[0]);
  const stopped = $derived(
    chapters
      .filter((c) => c.read && c.chapterNumber >= 0)
      .reduce<Chapter | null>((best, c) => (!best || c.chapterNumber > best.chapterNumber ? c : best), null),
  );
  const hiddenAt = $derived(habits.value.catchUpHidden[String(mangaId)]);
  const due = $derived(catchUpDue({ lastRead, unread: unread.length, now: Date.now(), hiddenAt }));
  const text = $derived(
    `You stopped at ${stopped ? `Ch. ${chapterNumber(stopped.chapterNumber)}` : 'where you left'} · ${unread.length} new since`,
  );

  const hide = () =>
    habits.patch({ catchUpHidden: { ...habits.value.catchUpHidden, [String(mangaId)]: lastRead } });
</script>

{#if due && next}
  <div class="banner" role="status">
    <span class="ic"><Icon name="history" size={18} /></span>
    <p>{text}</p>
    <Button size="sm" variant="primary" onclick={() => goto(readerHref(mangaId, next.id))}>Continue</Button>
    <Button size="sm" variant="ghost" onclick={hide}>Hide</Button>
  </div>
{/if}

<style>
  .banner {
    display: flex;
    align-items: center;
    gap: 12px;
    padding: 10px 10px 10px 14px;
    border-radius: var(--radius-lg);
    background: var(--color-primary-soft);
  }
  .ic {
    color: var(--color-primary);
    display: grid;
  }
  p {
    flex: 1;
    margin: 0;
    font-weight: 600;
  }
</style>
