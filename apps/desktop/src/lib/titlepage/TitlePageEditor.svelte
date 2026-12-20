<script lang="ts">
  import Button from '$lib/ds/components/Button.svelte';
  import Group from '$lib/ds/components/Group.svelte';
  import Icon from '$lib/ds/components/Icon.svelte';
  import IconButton from '$lib/ds/components/IconButton.svelte';
  import ListRow from '$lib/ds/components/ListRow.svelte';
  import Segmented from '$lib/ds/components/Segmented.svelte';
  import Sheet from '$lib/ds/components/Sheet.svelte';
  import Toggle from '$lib/ds/components/Toggle.svelte';
  import { openMenu } from '$lib/manga/menu';
  import { settings } from '$lib/settings/settings.svelte';
  import TitleBar from './TitleBar.svelte';
  import {
    actionIcons,
    actionLabels,
    availableActions,
    barStyleLabels,
    barStyles,
    iconColorLabels,
    kindLabels,
    layoutFor,
    maxButtons,
    menuItems,
    merged,
    arranged,
    isAction,
    resetLayout,
    titlePageKinds,
    withLayout,
    withSame,
    type TitleAction,
    type TitleButton,
    type TitlePageKind,
    type TitlePageLayout,
  } from './layout';

  /**
   * Settings › Appearance › Title pages, and "Customize page…" in a title's ⋯ menu (iOS `TitlePageEditor`): a live
   * preview of one kind of page, the bar's style, icon colour and buttons, Share at the top right, the ⋯ menu's
   * entries and the second title. Each change is saved at once.
   */
  let { open = $bindable(false), kind: start = 'manga' }: { open?: boolean; kind?: TitlePageKind } = $props();

  const shownKinds = titlePageKinds;
  let picked = $state<TitlePageKind | null>(null);
  const kind = $derived(picked ?? start);
  const prefs = $derived(settings.value.titlePages);
  const layout = $derived(layoutFor(prefs, kind));
  const offered = $derived(availableActions(kind));

  $effect(() => {
    if (open) picked = null;
  });

  function change(patch: Partial<TitlePageLayout>) {
    settings.set('titlePages', withLayout(prefs, kind, { ...layout, ...patch }));
  }

  const sample: Partial<Record<TitleAction, TitleButton>> = $derived(
    Object.fromEntries(
      offered.map((a) => [
        a,
        { label: actionLabels[a], icon: actionIcons[a], active: a === 'library', onclick: () => {} },
      ]),
    ),
  );

  // The bar's buttons that apply to this kind, in order.
  const barList = $derived(layout.barButtons.filter((a) => offered.includes(a)));
  const addable = $derived(offered.filter((a) => !layout.barButtons.includes(a)));

  function setBar(next: TitleAction[]) {
    // Buttons this kind doesn't offer keep their place (they may apply to another kind).
    change({ barButtons: merged(layout.barButtons, barList, next).filter(Boolean) });
  }
  function moveBar(i: number, d: number) {
    const j = i + d;
    if (j < 0 || j >= barList.length) return;
    const next = [...barList];
    [next[i], next[j]] = [next[j]!, next[i]!];
    setBar(next);
  }
  function removeBar(a: TitleAction) {
    change({ barButtons: layout.barButtons.filter((x) => x !== a) });
  }
  function addBar(e: MouseEvent) {
    openMenu(
      e,
      addable.map((a) => ({
        label: actionLabels[a],
        icon: actionIcons[a],
        run: () => change({ barButtons: [...layout.barButtons, a] }),
      })),
    );
  }

  // The ⋯ menu: the entries that aren't actions, in the chosen order.
  const entries = $derived(menuItems(kind).filter((m) => !isAction(m.id)));
  const ordered = $derived(
    arranged(
      layout,
      entries.map((m) => m.id),
    )
      .map((id) => entries.find((m) => m.id === id)!)
      .filter(Boolean),
  );
  function moveMenu(i: number, d: number) {
    const j = i + d;
    if (j < 0 || j >= ordered.length) return;
    const ids = ordered.map((m) => m.id);
    [ids[i], ids[j]] = [ids[j]!, ids[i]!];
    change({ menuOrder: ids });
  }
  function showMenu(id: string, on: boolean) {
    change({ menuHidden: on ? layout.menuHidden.filter((x) => x !== id) : [...layout.menuHidden, id] });
  }
  const over = $derived(barList.length > maxButtons[layout.barStyle]);
</script>

<Sheet bind:open label="Title pages" width={600} padded={false}>
  <div class="editor">
    <header>
      <h2>Title pages</h2>
      <IconButton icon="close" label="Done" onclick={() => (open = false)} />
    </header>
    <div class="scroll">
      <Segmented
        label="Kind of page"
        value={kind}
        onchange={(v) => (picked = v)}
        options={shownKinds.map((k) => ({ value: k, label: kindLabels[k] }))}
      />

      <div class="preview" class:white={layout.iconColor === 'white'} aria-label="Preview">
        <div class="top">
          <span class="capsule">
            {#if layout.topShare}<Icon name="share" size={17} stroke={1.9} />{/if}
            <Icon name="more" size={17} stroke={1.9} />
          </span>
        </div>
        <p class="name">Title of the {kindLabels[kind].toLowerCase()}</p>
        {#if layout.showOtherTitle}<p class="other">The other title</p>{/if}
        <TitleBar {layout} buttons={sample} preview />
      </div>

      <Group>
        <ListRow
          title="Same for every type"
          subtitle="One layout for Manga, Anime, Movies and Books"
          icon="layers"
          color="indigo"
        >
          {#snippet trailing()}<Toggle
              label="Same for every type"
              checked={prefs.same}
              onchange={(v) => settings.set('titlePages', withSame(prefs, kind, v))}
            />{/snippet}
        </ListRow>
      </Group>

      <Group header="Button bar">
        <ListRow title="Style" icon="sliders" color="blue">
          {#snippet trailing()}
            <Segmented
              label="Bar style"
              size="sm"
              value={layout.barStyle}
              onchange={(v) => change({ barStyle: v })}
              options={barStyles.map((s) => ({ value: s, label: barStyleLabels[s] }))}
            />
          {/snippet}
        </ListRow>
        <ListRow title="Icons" icon="palette" color="pink">
          {#snippet trailing()}
            <Segmented
              label="Icon colour"
              size="sm"
              value={layout.iconColor}
              onchange={(v) => change({ iconColor: v })}
              options={(['theme', 'white'] as const).map((c) => ({ value: c, label: iconColorLabels[c] }))}
            />
          {/snippet}
        </ListRow>
      </Group>

      <Group
        header="Buttons"
        footer={over
          ? `This style fits ${maxButtons[layout.barStyle]}: the rest wait in the ⋯ menu.`
          : 'The bar shows the buttons that apply to the title, in this order.'}
      >
        {#each barList as a, i (a)}
          <ListRow title={actionLabels[a]} icon={actionIcons[a]} color="gray">
            {#snippet trailing()}
              <span class="ctl">
                <IconButton
                  size="sm"
                  icon="arrow-up"
                  label="Move up"
                  disabled={i === 0}
                  onclick={() => moveBar(i, -1)}
                />
                <IconButton
                  size="sm"
                  icon="arrow-down"
                  label="Move down"
                  disabled={i === barList.length - 1}
                  onclick={() => moveBar(i, 1)}
                />
                <IconButton
                  size="sm"
                  icon="minus"
                  label="Remove {actionLabels[a]}"
                  onclick={() => removeBar(a)}
                />
              </span>
            {/snippet}
          </ListRow>
        {/each}
        {#if addable.length}
          <ListRow title="Add a button" icon="plus" color="green" onclick={() => {}}>
            {#snippet trailing()}<Button size="sm" variant="glass" icon="plus" onclick={addBar}>
                Add
              </Button>{/snippet}
          </ListRow>
        {/if}
      </Group>

      <Group header="Top right" footer="Share sits next to ⋯ in one capsule, and leaves the bar.">
        <ListRow title="Share at the top right" icon="share" color="teal">
          {#snippet trailing()}<Toggle
              label="Share at the top right"
              checked={layout.topShare}
              onchange={(v) => change({ topShare: v })}
            />{/snippet}
        </ListRow>
      </Group>

      <Group
        header="⋯ menu"
        footer="Actions that aren't in the bar sit at the top of the menu. Customize page… is always last."
      >
        {#each ordered as m, i (m.id)}
          <ListRow title={m.title} icon={m.icon} color="gray">
            {#snippet trailing()}
              <span class="ctl">
                <IconButton
                  size="sm"
                  icon="arrow-up"
                  label="Move up"
                  disabled={i === 0}
                  onclick={() => moveMenu(i, -1)}
                />
                <IconButton
                  size="sm"
                  icon="arrow-down"
                  label="Move down"
                  disabled={i === ordered.length - 1}
                  onclick={() => moveMenu(i, 1)}
                />
                <Toggle
                  label="Show {m.title}"
                  checked={!layout.menuHidden.includes(m.id)}
                  onchange={(v) => showMenu(m.id, v)}
                />
              </span>
            {/snippet}
          </ListRow>
        {/each}
      </Group>

      <Group header="Title">
        <ListRow
          title="Show other title"
          subtitle="Under the name, when the title has a second one"
          icon="language"
          color="orange"
        >
          {#snippet trailing()}<Toggle
              label="Show other title"
              checked={layout.showOtherTitle}
              onchange={(v) => change({ showOtherTitle: v })}
            />{/snippet}
        </ListRow>
      </Group>

      <div class="reset">
        <Button
          variant="glass"
          icon="history"
          onclick={() => settings.set('titlePages', resetLayout(prefs, kind))}
        >
          Reset {prefs.same ? 'every type' : kindLabels[kind]}
        </Button>
      </div>
    </div>
  </div>
</Sheet>

<style>
  .editor {
    display: flex;
    flex-direction: column;
    max-height: min(82vh, 760px);
  }
  header {
    display: flex;
    align-items: center;
    justify-content: space-between;
    padding: 16px 18px 8px 22px;
  }
  h2 {
    margin: 0;
    font-size: 18px;
    font-weight: 800;
  }
  .scroll {
    overflow: auto;
    padding: 8px 22px 22px;
    display: flex;
    flex-direction: column;
    gap: 18px;
  }
  .preview {
    --color-text: #fff;
    --mode-accent: var(--color-primary);
    position: relative;
    display: flex;
    flex-direction: column;
    gap: 6px;
    padding: 14px 18px 18px;
    border-radius: var(--radius-lg);
    background:
      linear-gradient(135deg, rgb(255 255 255 / 0.06), transparent 60%),
      linear-gradient(180deg, #2a2850, #121127);
    color: #fff;
    min-height: 168px;
    flex: none;
  }
  .top {
    display: flex;
    justify-content: flex-end;
  }
  .capsule {
    display: inline-flex;
    gap: 14px;
    padding: 7px 14px;
    border-radius: 999px;
    background: rgb(255 255 255 / 0.16);
    box-shadow: 0 0 0 1px rgb(255 255 255 / 0.3) inset;
    color: var(--mode-accent);
  }
  .preview.white .capsule {
    color: #fff;
  }
  .name {
    margin: 4px 0 0;
    font-size: 22px;
    font-weight: 900;
    letter-spacing: -0.02em;
  }
  .other {
    margin: -4px 0 6px;
    font-size: 13px;
    color: rgb(255 255 255 / 0.7);
  }
  .ctl {
    display: inline-flex;
    align-items: center;
    gap: 4px;
  }
  .reset {
    display: flex;
    justify-content: center;
  }
</style>
