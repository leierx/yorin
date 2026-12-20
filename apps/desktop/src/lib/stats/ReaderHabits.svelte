<script lang="ts">
  import { untrack } from 'svelte';
  import Button from '$lib/ds/components/Button.svelte';
  import Icon from '$lib/ds/components/Icon.svelte';
  import { readerHref } from '$lib/manga/stores.svelte';
  import type { ReaderDataSource } from '$lib/reader/types';
  import { habits } from './habits.svelte';
  import { toastText } from './habits';
  import { ReadingClock } from './readingClock';
  import { todayState } from './today.svelte';

  /**
   * What the reader does for reading habits, with no UI of its own except the end-of-chapter plan nudge: times the
   * active reading (page turns, paused while the window is away), notes "Chapter 7 today · 3 left to goal" when a
   * chapter is finished, and offers the next series of today's plan once one reaches its count.
   */
  let {
    source,
    mangaId,
    chapterId,
    page,
    read,
    onnote,
  }: {
    source: ReaderDataSource;
    mangaId: string;
    chapterId: string | null;
    page: number;
    read: boolean;
    onnote: (text: string) => void;
  } = $props();

  const clock = new ReadingClock();
  let reported = $state<string | null>(null);
  let nudge = $state<{
    key: string;
    title: string;
    count: number;
    next: { mangaId: number; chapterId: number; title: string } | null;
  } | null>(null);

  async function flush(id: string | null) {
    if (!id) return;
    const days = clock.take();
    if (days.length) await source.recordTime?.(id, days)?.catch(() => {});
  }

  // A page turn counts; a new chapter reports the old one's time first.
  let current: string | null = null;
  $effect(() => {
    const id = chapterId;
    void page;
    untrack(() => {
      if (id !== current) {
        clock.pause(Date.now());
        void flush(current);
        current = id;
        clock.resume(Date.now());
      }
      clock.activity(Date.now());
    });
  });

  $effect(() => {
    const visibility = () => {
      if (document.hidden) {
        clock.pause(Date.now());
        void flush(current);
      } else clock.resume(Date.now());
    };
    const hide = () => {
      clock.pause(Date.now());
      void flush(current);
    };
    document.addEventListener('visibilitychange', visibility);
    window.addEventListener('pagehide', hide);
    const timer = setInterval(() => void flush(current), 60_000);
    return () => {
      document.removeEventListener('visibilitychange', visibility);
      window.removeEventListener('pagehide', hide);
      clearInterval(timer);
      clock.pause(Date.now());
      void flush(current);
    };
  });

  // A chapter finished: the note, and the nudge when its series reached today's count.
  $effect(() => {
    const id = chapterId;
    if (!read || !id || reported === id) return;
    reported = id;
    if (!habits.value.goalEnabled) return;
    setTimeout(() => void announce(), 900);
  });

  async function announce() {
    await todayState.refresh();
    const h = habits.value;
    if (h.readerToast && todayState.target >= 0) {
      onnote(
        toastText(
          h.goalMode === 'queue' ? todayState.done : todayState.today,
          todayState.target > 0 ? todayState.target : null,
        ),
      );
    }
    if (!habits.queueMode) return;
    const row = todayState.rows.find((r) => String(r.mangaId) === mangaId);
    if (!row || row.done < row.target || todayState.keptReading.includes(row.key)) return;
    const next = todayState.nextRow(row.key);
    nudge = {
      key: row.key,
      title: row.title,
      count: row.done,
      next:
        next && next.nextChapterId != null
          ? { mangaId: next.mangaId, chapterId: next.nextChapterId, title: next.title }
          : null,
    };
  }

  function keep() {
    if (nudge) todayState.keepReading(nudge.key);
    nudge = null;
  }
  // The reader reads its URL once, so the next series opens with a fresh load.
  const go = () =>
    nudge?.next && window.location.assign(readerHref(nudge.next.mangaId, nudge.next.chapterId));
</script>

{#if nudge}
  <div class="nudge" role="status">
    <span class="ic"><Icon name="check-circle" size={18} /></span>
    <div class="text">
      <strong>That's {nudge.count} of {nudge.title} today</strong>
      {#if todayState.goalMet}<span class="t-caption">Today's plan is done.</span>{/if}
    </div>
    {#if nudge.next}<Button size="sm" variant="primary" onclick={go}>Next: {nudge.next.title}</Button>{/if}
    <Button size="sm" variant="secondary" onclick={keep}>Keep reading</Button>
  </div>
{/if}

<style>
  .nudge {
    position: absolute;
    left: 50%;
    bottom: 72px;
    transform: translateX(-50%);
    z-index: 20;
    display: flex;
    align-items: center;
    gap: 12px;
    max-width: min(640px, 92vw);
    padding: 10px 12px 10px 14px;
    border-radius: var(--radius-lg);
    background: var(--color-elevated);
    box-shadow: var(--shadow-3);
    color: var(--color-text);
  }
  .ic {
    color: var(--color-success);
    display: grid;
  }
  .text {
    display: flex;
    flex-direction: column;
    min-width: 0;
  }
  strong {
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
</style>
