<script lang="ts">
  import Chip from '$lib/ds/components/Chip.svelte';
  import Group from '$lib/ds/components/Group.svelte';
  import ListRow from '$lib/ds/components/ListRow.svelte';
  import Toggle from '$lib/ds/components/Toggle.svelte';
  import { commands, type Category } from '$lib/ipc/bindings';
  import { isTauri } from '$lib/platform';
  import { downloads, type CorePrefs } from '$lib/downloads/store.svelte';
  import { goto } from '$app/navigation';
  import { libraryPrefs, setLibraryPrefs } from './stores.svelte';
  import { stalledDayChoices } from './library';

  /**
   * Settings › Library › Global update: which titles a library update checks, with the Android app's settings,
   * wording and defaults (`SettingsLibraryScreen`). Update library, a category's update and the background check all
   * follow them; "Update everything" doesn't.
   */
  type Prefs = CorePrefs['libraryUpdate'];
  type Flag = 'skipUnread' | 'skipNotStarted' | 'skipCompleted' | 'predictRelease' | 'skipTrackerFinished';
  let categories = $state<Category[]>([]);
  const u = $derived(downloads.prefs.libraryUpdate);
  const checkHours = $derived(downloads.prefs.notifications.checkHours);

  $effect(() => downloads.start());
  $effect(() => {
    if (!isTauri) return;
    void commands
      .categoriesList()
      .then((c) => (categories = c))
      .catch(() => {});
  });

  function set(change: (p: Prefs) => void) {
    void downloads.setPrefs((x) => change(x.libraryUpdate));
  }

  /** Not chosen → included → excluded → not chosen (the phone's tri-state category picker). "0" is Default. */
  function cycle(id: string) {
    set((p) => {
      const inc = p.categories.filter((c) => c !== id);
      const exc = p.excluded.filter((c) => c !== id);
      if (p.categories.includes(id)) exc.push(id);
      else if (!p.excluded.includes(id)) inc.push(id);
      p.categories = inc;
      p.excluded = exc;
    });
  }
  const choices = $derived([
    { id: '0', name: 'Default' },
    ...categories.filter((c) => c.id !== 0).map((c) => ({ id: String(c.id), name: c.name })),
  ]);
  const summary = $derived.by(() => {
    const name = (id: string) => choices.find((c) => c.id === id)?.name ?? id;
    const inc = u.categories.map(name);
    const exc = u.excluded.map(name);
    return `Include: ${inc.length ? inc.join(', ') : 'All'}${exc.length ? ` · Exclude: ${exc.join(', ')}` : ''}`;
  });

  const smart: [Flag, string, string, string, string][] = [
    ['skipUnread', 'Skip entries with unread chapter(s)', 'Checked again once you caught up', 'book', 'blue'],
    ['skipNotStarted', 'Skip unstarted entries', 'Series without a read chapter', 'bookmark', 'indigo'],
    [
      'skipCompleted',
      'Skip entries with "Completed" status',
      'As the source marks them',
      'check-circle',
      'green',
    ],
    [
      'predictRelease',
      'Predict next release time',
      'Checked around when a new chapter is expected, from past releases',
      'calendar',
      'orange',
    ],
    [
      'skipTrackerFinished',
      'Skip entries completed or dropped on a tracker',
      'AniList, MyAnimeList, Kitsu or MangaUpdates',
      'verified',
      'purple',
    ],
  ];
</script>

<Group
  header="Global update"
  footer={`Update library checks only the series that pass these rules${checkHours ? `, and so does the automatic check every ${checkHours} hours (Settings › Notifications)` : ''}. Update everything, on the Updates page or by right-clicking the library's refresh button, checks every series.`}
>
  <ListRow title="Categories" subtitle={summary} icon="tag" color="teal" />
  <div class="cats" role="group" aria-label="Categories to update">
    {#each choices as c (c.id)}
      {@const inc = u.categories.includes(c.id)}
      {@const exc = u.excluded.includes(c.id)}
      <Chip selected={inc} icon={inc ? 'check' : exc ? 'minus' : undefined} onclick={() => cycle(c.id)}>
        <span class:struck={exc}>{c.name}</span>
      </Chip>
    {/each}
    <span class="t-2 hint">
      Click to include, again to exclude. Entries in excluded categories will not be updated even if they are
      also in included categories.
    </span>
  </div>
  <ListRow
    title="Automatically refresh metadata"
    subtitle="Check for new cover and details when updating library"
    icon="sparkles"
    color="pink"
  >
    {#snippet trailing()}<Toggle
        label="Automatically refresh metadata"
        checked={u.refreshMetadata}
        onchange={(v) => set((p) => (p.refreshMetadata = v))}
      />{/snippet}
  </ListRow>
</Group>

<Group
  header="Smart update"
  footer="A series' own update frequency is in its page's In library menu. Updating one category ignores the category settings above."
>
  {#each smart as [key, title, subtitle, icon, color] (key)}
    <ListRow {title} {subtitle} {icon} {color}>
      {#snippet trailing()}<Toggle
          label={title}
          checked={u[key]}
          onchange={(v) => set((p) => (p[key] = v))}
        />{/snippet}
    </ListRow>
  {/each}
</Group>

<Group
  header="Library insights"
  footer="Stalled series were read before but not for a while, and still have chapters to read. The stalled mark and filter and Surprise me follow this."
>
  <ListRow
    title="Mark stalled series"
    subtitle="A moon on covers and a Stalled filter"
    icon="moon"
    color="indigo"
  >
    {#snippet trailing()}<Toggle
        label="Mark stalled series"
        checked={libraryPrefs().stalledEnabled}
        onchange={(v) => setLibraryPrefs({ stalledEnabled: v })}
      />{/snippet}
  </ListRow>
  {#if libraryPrefs().stalledEnabled}
    <div class="cats" role="group" aria-label="Days until a series is stalled">
      {#each stalledDayChoices as d (d)}
        <Chip selected={libraryPrefs().stalledDays === d} onclick={() => setLibraryPrefs({ stalledDays: d })}>
          {d} days
        </Chip>
      {/each}
    </div>
  {/if}
  <ListRow
    title="Tracker status on covers"
    subtitle="Completed, dropped, on hold or plan to read"
    icon="verified"
    color="green"
  >
    {#snippet trailing()}<Toggle
        label="Tracker status on covers"
        checked={libraryPrefs().statusBadges}
        onchange={(v) => setLibraryPrefs({ statusBadges: v })}
      />{/snippet}
  </ListRow>
  <ListRow
    title="Warn about duplicates"
    subtitle="When adding a series whose title is already in the library"
    icon="copy"
    color="orange"
  >
    {#snippet trailing()}<Toggle
        label="Warn about duplicates"
        checked={libraryPrefs().warnDuplicates}
        onchange={(v) => setLibraryPrefs({ warnDuplicates: v })}
      />{/snippet}
  </ListRow>
  <ListRow
    title="What gets updated"
    subtitle="The series a library update checks, and why it skips the rest"
    icon="list-checks"
    color="blue"
    chevron
    onclick={() => void goto('/library/update-preview')}
  />
</Group>

<style>
  .cats {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 6px;
    padding: 4px 16px 12px 56px;
  }
  .struck {
    text-decoration: line-through;
    opacity: 0.7;
  }
  .hint {
    flex-basis: 100%;
    font-size: 12px;
  }
</style>
