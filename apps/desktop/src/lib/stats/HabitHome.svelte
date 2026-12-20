<script lang="ts">
  import { goto } from '$app/navigation';
  import { api } from '$lib/api';
  import type { LibraryEntry } from '$lib/api/types';
  import Card from '$lib/ds/components/Card.svelte';
  import Icon from '$lib/ds/components/Icon.svelte';
  import IconButton from '$lib/ds/components/IconButton.svelte';
  import ProgressRing from '$lib/ds/components/ProgressRing.svelte';
  import Cover from '$lib/manga/Cover.svelte';
  import { chapterNumber } from '$lib/manga/format';
  import { mangaHref } from '$lib/manga/stores.svelte';
  import { settings } from '$lib/settings/settings.svelte';
  import { libraryTitle } from '$lib/tracking/titles';
  import { plural } from './dates';
  import { habits } from './habits.svelte';
  import { catchUpDue } from './plan';
  import { markRecapSeen, periodTitle, recapReady, seenRecaps, type RecapPeriod } from './recap';
  import { todayState } from './today.svelte';

  /** Home's habit cards (iOS Recents): today and the streak, the recap that is ready, and Pick up again. */
  let ready = $state<RecapPeriod | null>(null);
  let pickUp = $state<{ entry: LibraryEntry; text: string }[]>([]);
  const h = $derived(habits.value);
  const manga = $derived(settings.value.mode === 'manga');
  const now = new Date();

  $effect(() => {
    if (!manga) return;
    void (async () => {
      try {
        const [data, library, history] = await Promise.all([
          api.stats(),
          api.library(),
          api.history(500, 0, ''),
        ]);
        ready = recapReady(
          data.sessions.map((s) => s.lastRead),
          now,
          seenRecaps(),
        );
        await todayState.refresh();
        const last = new Map(history.map((e) => [e.mangaId, e]));
        pickUp = library
          .filter((e) =>
            catchUpDue({
              lastRead: e.lastRead ?? 0,
              unread: e.unread,
              now: now.getTime(),
              hiddenAt: h.catchUpHidden[String(e.id)],
            }),
          )
          .sort((a, b) => (b.lastRead ?? 0) - (a.lastRead ?? 0))
          .slice(0, 6)
          .map((entry) => {
            const c = last.get(entry.id);
            const at =
              c && c.chapterNumber >= 0
                ? `Ch. ${chapterNumber(c.chapterNumber)}`
                : (c?.chapterName ?? 'where you left');
            return { entry, text: `You stopped at ${at} · ${entry.unread} new since` };
          });
      } catch {
        /* Home still works without the cards */
      }
    })();
  });

  function openRecap() {
    if (!ready) return;
    markRecapSeen(ready.key);
    void goto(`/recaps/${ready.key}`);
  }
  function dismissRecap() {
    if (ready) markRecapSeen(ready.key);
    ready = null;
  }
  function hide(e: LibraryEntry) {
    habits.patch({ catchUpHidden: { ...h.catchUpHidden, [String(e.id)]: e.lastRead ?? 0 } });
    pickUp = pickUp.filter((p) => p.entry.id !== e.id);
  }
</script>

{#if manga && (h.goalEnabled || ready || (h.pickUpAgain && pickUp.length))}
  <div class="habit-home">
    {#if h.goalEnabled}
      <button class="card-btn" onclick={() => goto(habits.queueMode ? '/plan' : '/stats')}>
        <Card padding={12}>
          <div class="today">
            <ProgressRing value={todayState.fraction} size={46} stroke={5} label="Today's progress">
              <Icon name="flame" size={16} />
            </ProgressRing>
            <div class="text">
              <strong>
                {#if todayState.goalMet}Goal reached{:else}{todayState.done} of {plural(
                    todayState.target,
                    'chapter',
                  )} today{/if}
              </strong>
              <span class="t-caption t-2">
                {todayState.streak.current > 0
                  ? `${plural(todayState.streak.current, 'day')} streak · best ${todayState.streak.longest}`
                  : habits.queueMode
                    ? "Today's plan"
                    : 'Daily goal'}
              </span>
            </div>
            <Icon name="forward" size={16} />
          </div>
        </Card>
      </button>
    {/if}

    {#if ready}
      <div class="recap">
        <button class="card-btn grow" onclick={openRecap}>
          <Card padding={12}>
            <div class="today">
              <span class="badge"><Icon name="sparkles" size={18} /></span>
              <div class="text">
                <strong>Your {ready.kind} recap is ready</strong>
                <span class="t-caption t-2">{periodTitle(ready, now)}</span>
              </div>
              <Icon name="forward" size={16} />
            </div>
          </Card>
        </button>
        <IconButton icon="circle-x" label="Dismiss recap" onclick={dismissRecap} />
      </div>
    {/if}

    {#if h.pickUpAgain && pickUp.length}
      <section class="pick">
        <h2 class="t-headline">Pick up again</h2>
        <div class="strip">
          {#each pickUp as p (p.entry.id)}
            <div class="pk">
              <button class="pk-main" onclick={() => goto(mangaHref(p.entry.id))}>
                <span class="cv"><Cover src={p.entry.thumbnailUrl} title={p.entry.title} /></span>
                <span class="tx">
                  <strong>{libraryTitle(p.entry.title, 'manga')}</strong>
                  <span class="t-caption t-2">{p.text}</span>
                </span>
              </button>
              <IconButton icon="eye-off" label="Hide" size="sm" onclick={() => hide(p.entry)} />
            </div>
          {/each}
        </div>
      </section>
    {/if}
  </div>
{/if}

<style>
  .habit-home {
    display: flex;
    flex-direction: column;
    gap: 12px;
    padding: 0 var(--page-x);
  }
  .card-btn {
    border: 0;
    padding: 0;
    background: none;
    color: inherit;
    font: inherit;
    text-align: left;
    cursor: pointer;
    display: block;
  }
  .grow {
    flex: 1;
  }
  .today {
    display: flex;
    align-items: center;
    gap: 12px;
  }
  .text {
    flex: 1;
    display: flex;
    flex-direction: column;
    gap: 2px;
    min-width: 0;
  }
  .recap {
    display: flex;
    align-items: center;
    gap: 8px;
  }
  .badge {
    display: grid;
    place-items: center;
    width: 40px;
    height: 40px;
    border-radius: var(--radius-md);
    background: var(--color-primary);
    color: var(--color-on-primary);
  }
  .pick h2 {
    margin: 0 0 8px;
  }
  .strip {
    display: grid;
    grid-template-columns: repeat(auto-fill, minmax(280px, 1fr));
    gap: 10px;
  }
  .pk {
    display: flex;
    align-items: center;
    gap: 4px;
    padding: 8px;
    border-radius: var(--radius-lg);
    background: var(--color-card);
    box-shadow: 0 0 0 0.5px var(--color-hairline);
  }
  .pk-main {
    flex: 1;
    min-width: 0;
    display: flex;
    align-items: center;
    gap: 10px;
    border: 0;
    background: none;
    color: inherit;
    font: inherit;
    text-align: left;
    cursor: pointer;
  }
  .cv {
    width: 38px;
    flex: none;
  }
  .tx {
    display: flex;
    flex-direction: column;
    gap: 2px;
    min-width: 0;
  }
  .tx strong {
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
</style>
