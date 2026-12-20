<script lang="ts">
  import Moon from '@lucide/svelte/icons/moon';
  import { fade } from 'svelte/transition';
  import { keys } from '$lib/keys/scopes.svelte';
  import { SLEEP_CHAPTER_END } from './sleepTimer';

  /**
   * The sleep timer's dimmed screen with its small question (iOS `StillReadingOverlay`): it takes every click,
   * so the next chapter doesn't open underneath. Enter or Space carries on, Esc turns the timer off.
   */
  let { minutes, onresume, onoff }: { minutes: number; onresume: () => void; onoff: () => void } = $props();

  $effect(() =>
    keys.push(
      'reader-sleep',
      [
        { combo: 'Enter', run: onresume, inInputs: true },
        { combo: 'Space', run: onresume, inInputs: true },
        { combo: 'Escape', run: onoff, inInputs: true },
      ],
      { modal: true },
    ),
  );
</script>

<div class="sleep" role="alertdialog" aria-label="Still reading?" transition:fade={{ duration: 600 }}>
  <button class="dim" aria-label="Keep reading" onclick={onresume}></button>
  <div class="card">
    <Moon size={26} strokeWidth={2} />
    <h2>Still reading?</h2>
    <p>
      {minutes === SLEEP_CHAPTER_END
        ? "That's the end of the chapter. Click to carry on."
        : `Click to carry on. The ${minutes} min timer starts again.`}
    </p>
    <div class="actions">
      <button class="primary" onclick={onresume}>Keep reading</button>
      <button onclick={onoff}>Turn off timer</button>
    </div>
  </div>
</div>

<style>
  .sleep {
    position: absolute;
    inset: 0;
    z-index: 30;
    display: grid;
    place-items: center;
  }
  .dim {
    position: absolute;
    inset: 0;
    border: 0;
    background: rgb(0 0 0 / 0.75);
    cursor: default;
  }
  .card {
    position: relative;
    display: flex;
    flex-direction: column;
    align-items: center;
    gap: 8px;
    padding: 22px 26px;
    border-radius: var(--radius-xl, 22px);
    background: rgb(28 28 30 / 0.7);
    box-shadow: inset 0 0 0 1px rgb(255 255 255 / 0.12);
    color: #fff;
    text-align: center;
    max-width: 340px;
  }
  h2 {
    margin: 0;
    font-size: 17px;
    font-weight: 700;
  }
  p {
    margin: 0;
    font-size: 13px;
    color: rgb(255 255 255 / 0.65);
  }
  .actions {
    display: flex;
    gap: 8px;
    margin-top: 8px;
  }
  .actions button {
    border: 0;
    border-radius: var(--radius-md, 10px);
    padding: 7px 14px;
    font: inherit;
    font-size: 13px;
    font-weight: 600;
    color: #fff;
    background: rgb(255 255 255 / 0.14);
    cursor: pointer;
  }
  .actions .primary {
    background: var(--mode-accent, var(--color-primary));
    color: var(--mode-on, #fff);
  }
  .actions button:hover {
    filter: brightness(1.12);
  }
</style>
