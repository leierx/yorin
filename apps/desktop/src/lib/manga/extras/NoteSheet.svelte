<script lang="ts">
  import Button from '$lib/ds/components/Button.svelte';
  import Sheet from '$lib/ds/components/Sheet.svelte';
  import { NOTE_LIMIT } from '../personal';

  /** A short private note on a series (iOS `PersonalNoteEditor`). */
  let {
    open = $bindable(false),
    title,
    note,
    onsave,
  }: { open?: boolean; title: string; note: string; onsave: (note: string) => void } = $props();

  let value = $state('');
  $effect(() => {
    if (open) value = note;
  });
</script>

<Sheet bind:open label="Your note" width={480}>
  <form
    class="c"
    onsubmit={(e) => {
      e.preventDefault();
      open = false;
      onsave(value.trim());
    }}
  >
    <h2 class="t-title3">Your note</h2>
    <p class="t-2">{title}. Only you see it.</p>
    <textarea
      bind:value
      rows="6"
      maxlength={NOTE_LIMIT}
      placeholder="Why you like it, where you stopped…"
      data-autofocus></textarea>
    <span class="count tabular">{value.length}/{NOTE_LIMIT}</span>
    <div class="row">
      <Button variant="ghost" onclick={() => (open = false)}>Cancel</Button>
      <Button variant="primary" type="submit">Save</Button>
    </div>
  </form>
</Sheet>

<style>
  .c {
    display: flex;
    flex-direction: column;
    gap: 10px;
  }
  .c h2,
  .c p {
    margin: 0;
  }
  textarea {
    resize: vertical;
    padding: 10px 12px;
    border: none;
    border-radius: var(--radius-sm);
    background: var(--color-fill);
    color: var(--color-text);
    font: inherit;
  }
  textarea:focus-visible {
    outline: 2px solid var(--color-focus);
  }
  .count {
    align-self: flex-end;
    font-size: 12px;
    color: var(--color-text-3);
  }
  .row {
    display: flex;
    justify-content: flex-end;
    gap: 8px;
  }
</style>
