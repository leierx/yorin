<script lang="ts">
  import Button from '$lib/ds/components/Button.svelte';
  import Sheet from '$lib/ds/components/Sheet.svelte';
  import TextField from '$lib/ds/components/TextField.svelte';
  import { pinValid } from './plan';

  /**
   * Asks for a PIN: 4 to 6 digits. With `confirm` it is typed twice (setting one). `onsubmit` answers null when it
   * worked or a short reason it did not.
   */
  let {
    open = $bindable(false),
    title,
    message,
    confirm = false,
    action = 'Continue',
    onsubmit,
  }: {
    open?: boolean;
    title: string;
    message?: string;
    confirm?: boolean;
    action?: string;
    onsubmit: (pin: string) => Promise<string | null>;
  } = $props();

  let pin = $state('');
  let again = $state('');
  let error = $state<string | null>(null);
  let busy = $state(false);

  $effect(() => {
    if (open) {
      pin = '';
      again = '';
      error = null;
    }
  });

  async function submit(e?: Event) {
    e?.preventDefault();
    if (!pinValid(pin)) return void (error = 'A PIN is 4 to 6 digits.');
    if (confirm && pin !== again) return void (error = "The two PINs don't match.");
    busy = true;
    error = await onsubmit(pin);
    busy = false;
    if (!error) open = false;
  }
</script>

<Sheet bind:open label={title} width={380}>
  <form class="pin" onsubmit={submit}>
    <h3 class="t-title3">{title}</h3>
    {#if message}<p class="t-2">{message}</p>{/if}
    <TextField
      label="PIN"
      type="password"
      inputmode="numeric"
      autocomplete="off"
      maxlength={6}
      bind:value={pin}
    />
    {#if confirm}
      <TextField
        label="Again"
        type="password"
        inputmode="numeric"
        autocomplete="off"
        maxlength={6}
        bind:value={again}
      />
    {/if}
    {#if error}<p class="err" role="alert">{error}</p>{/if}
    <div class="row">
      <Button variant="ghost" type="button" onclick={() => (open = false)}>Cancel</Button>
      <Button variant="primary" type="submit" loading={busy}>{action}</Button>
    </div>
  </form>
</Sheet>

<style>
  .pin {
    display: flex;
    flex-direction: column;
    gap: 12px;
  }
  h3,
  p {
    margin: 0;
  }
  .row {
    display: flex;
    justify-content: flex-end;
    gap: 8px;
  }
  .err {
    color: var(--color-danger);
    font-size: 13px;
  }
</style>
