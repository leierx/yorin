<script lang="ts">
  import Button from '$lib/ds/components/Button.svelte';
  import Sheet from '$lib/ds/components/Sheet.svelte';
  import TextField from '$lib/ds/components/TextField.svelte';

  /** The prompt naming a new top list or renaming one (iOS `topListNaming`). */
  let {
    open = $bindable(false),
    title,
    name = '',
    onsave,
  }: { open?: boolean; title: string; name?: string; onsave: (name: string) => void } = $props();

  let value = $state('');
  $effect(() => {
    if (open) value = name;
  });
  const trimmed = $derived(value.trim());
  function save() {
    if (!trimmed) return;
    open = false;
    onsave(trimmed);
  }
</script>

<Sheet bind:open label={title} width={400}>
  <form
    class="c"
    onsubmit={(e) => {
      e.preventDefault();
      save();
    }}
  >
    <h2 class="t-title3">{title}</h2>
    <TextField label="Name" bind:value placeholder="Top 10 isekai" data-autofocus maxlength={60} />
    <div class="row">
      <Button variant="ghost" onclick={() => (open = false)}>Cancel</Button>
      <Button variant="primary" type="submit" disabled={!trimmed}>Save</Button>
    </div>
  </form>
</Sheet>

<style>
  .c {
    display: flex;
    flex-direction: column;
    gap: 14px;
  }
  .row {
    display: flex;
    justify-content: flex-end;
    gap: 8px;
  }
</style>
