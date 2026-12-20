<script lang="ts">
  import Icon from '$lib/ds/components/Icon.svelte';
  import { tooltip } from '$lib/ds/components/tooltip.svelte';
  import {
    actionIcons,
    actionLabels,
    labelsBeside,
    shownButtons,
    type TitleAction,
    type TitleButton,
    type TitlePageLayout,
  } from './layout';

  /** The button bar under a title (iOS `TitleActionBar`): the layout's buttons in the chosen style. */

  let {
    layout,
    buttons,
    preview = false,
  }: {
    layout: TitlePageLayout;
    buttons: Partial<Record<TitleAction, TitleButton>>;
    /** A static drawing (Settings): the buttons do nothing and can't be focused. */
    preview?: boolean;
  } = $props();

  const available = $derived(new Set(Object.keys(buttons) as TitleAction[]));
  const shown = $derived(shownButtons(layout, available));
  const beside = $derived(layout.barStyle === 'connected' && labelsBeside(shown.length));
</script>

{#if shown.length}
  <div
    class="bar {layout.barStyle}"
    class:white={layout.iconColor === 'white'}
    class:beside
    role="group"
    aria-label="Title actions"
  >
    {#each shown as action, i (action)}
      {@const b = buttons[action]!}
      {#if layout.barStyle === 'connected' && i > 0}<span class="divider" aria-hidden="true"></span>{/if}
      <button
        type="button"
        class="b"
        class:active={b.active}
        disabled={b.disabled}
        tabindex={preview ? -1 : undefined}
        aria-pressed={b.active === undefined ? undefined : b.active}
        use:tooltip={{ text: b.title ?? b.label ?? actionLabels[action] }}
        onclick={(e) => !preview && b.onclick(e)}
      >
        <span class="glyph">
          <Icon
            name={b.icon ?? actionIcons[action]}
            size={layout.barStyle === 'compact' ? 20 : 19}
            stroke={1.9}
          />
        </span>
        <span class="label">{b.label ?? actionLabels[action]}</span>
      </button>
    {/each}
  </div>
{/if}

<style>
  .bar {
    --ink: var(--mode-accent);
    display: flex;
    align-items: stretch;
    max-width: 100%;
  }
  .bar.white {
    --ink: var(--color-text);
  }
  .b {
    appearance: none;
    border: 0;
    background: none;
    font: inherit;
    cursor: pointer;
    color: var(--ink);
    display: flex;
    align-items: center;
    justify-content: center;
    gap: 6px;
    min-width: 0;
    font-size: 12.5px;
    font-weight: 700;
    transition:
      background var(--dur-fast, 120ms) var(--ease-out),
      transform var(--dur-lift) var(--ease-lift);
  }
  .b:disabled {
    opacity: 0.45;
    cursor: default;
  }
  .b.active {
    color: var(--mode-accent);
  }
  .b.active :global(svg) {
    fill: currentColor;
    fill-opacity: 0.22;
  }
  .label {
    white-space: nowrap;
    overflow: hidden;
    text-overflow: ellipsis;
    color: inherit;
  }

  /* Connected: one glass capsule, hairline dividers; the label beside the icon up to three buttons, under it after. */
  .connected {
    height: 52px;
    border-radius: 26px;
    background: rgb(255 255 255 / 0.16);
    box-shadow:
      0 0 0 1px rgb(255 255 255 / 0.3) inset,
      0 6px 18px -8px rgb(0 0 0 / 0.6);
    align-self: flex-start;
    overflow: hidden;
  }
  .connected .b {
    padding: 0 20px;
    flex-direction: column;
    gap: 2px;
    font-size: 11px;
  }
  .connected.beside .b {
    flex-direction: row;
    gap: 8px;
    font-size: 13px;
    padding: 0 22px;
  }
  .connected .b:hover:not(:disabled) {
    background: rgb(255 255 255 / 0.14);
  }
  .divider {
    width: 1px;
    align-self: center;
    height: 24px;
    background: rgb(255 255 255 / 0.28);
  }

  /* Tiles: a card per button, the label under the icon. */
  .tiles {
    gap: 8px;
    flex-wrap: wrap;
  }
  .tiles .b {
    flex-direction: column;
    gap: 4px;
    min-width: 92px;
    max-width: 150px;
    padding: 0 10px;
    height: 62px;
    border-radius: var(--radius-md);
    background: rgb(255 255 255 / 0.16);
    box-shadow: 0 0 0 1px rgb(255 255 255 / 0.3) inset;
  }
  .tiles .b:hover:not(:disabled) {
    background: rgb(255 255 255 / 0.26);
  }

  /* Compact: round buttons with the label under. */
  .compact {
    gap: 10px;
    flex-wrap: wrap;
    align-items: flex-start;
  }
  .compact .b {
    flex-direction: column;
    gap: 5px;
    width: 64px;
    font-size: 11px;
  }
  .compact .glyph {
    display: grid;
    place-items: center;
    width: 48px;
    height: 48px;
    border-radius: 50%;
    background: rgb(255 255 255 / 0.16);
    box-shadow: 0 0 0 1px rgb(255 255 255 / 0.3) inset;
  }
  .compact .b:hover:not(:disabled) .glyph {
    background: rgb(255 255 255 / 0.26);
  }
  .b:focus-visible {
    outline: 2px solid var(--mode-accent);
    outline-offset: 2px;
  }
</style>
