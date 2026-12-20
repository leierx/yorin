<script lang="ts">
  import { onMount, type Snippet } from 'svelte';
  import { goto } from '$app/navigation';
  import Button from '$lib/ds/components/Button.svelte';
  import Icon from '$lib/ds/components/Icon.svelte';
  import TextField from '$lib/ds/components/TextField.svelte';
  import { habits } from './habits.svelte';
  import { currentLock, requestReset, unlockWithPin, cancelReset } from './lock.svelte';
  import { pinReset, pinValid } from './plan';
  import { todayState } from './today.svelte';

  /**
   * Wraps a chapter reader: when the reading lock is on and today's goal is met, opening a chapter shows
   * "Today's reading is done" with Unlock with PIN, instead of the chapter. It never interrupts a chapter already open.
   */
  let { children, onleave }: { children: Snippet; onleave?: () => void } = $props();
  let gate = $state<'checking' | 'open' | 'locked'>('checking');
  let pin = $state('');
  let error = $state<string | null>(null);
  let resetNote = $state<string | null>(null);
  let now = $state(Date.now());

  onMount(() => {
    void currentLock().then((s) => (gate = s === 'locked' ? 'locked' : 'open'));
    const t = setInterval(() => (now = Date.now()), 30_000);
    return () => clearInterval(t);
  });

  const asked = $derived(habits.value.resetRequestedAt);
  const reset = $derived(asked != null ? pinReset(asked, now) : null);
  const hours = (ms: number) => `${Math.max(1, Math.ceil(ms / 3_600_000))} h`;

  async function unlock(e: Event) {
    e.preventDefault();
    if (!pinValid(pin)) return void (error = 'A PIN is 4 to 6 digits.');
    if (await unlockWithPin(pin)) gate = 'open';
    else {
      error = "That isn't the PIN.";
      pin = '';
    }
  }

  async function forgot() {
    const r = await requestReset();
    if (r.ready) {
      gate = 'open';
      return;
    }
    resetNote = `The lock turns off in ${hours(r.remainingMs)}.`;
  }

  function leave() {
    if (onleave) onleave();
    else if (history.length > 1) history.back();
    else void goto('/');
  }
</script>

{#if gate === 'open'}
  {@render children()}
{:else if gate === 'locked'}
  <div class="lock" role="dialog" aria-modal="true" aria-label="Reading lock">
    <div class="card">
      <span class="moon"><Icon name="moon" size={34} /></span>
      <h1 class="t-title2">Today's reading is done</h1>
      <p class="t-2">
        {#if todayState.streak.current > 0}{todayState.streak.current}-day streak ·
        {/if}Back tomorrow
      </p>
      <form onsubmit={unlock}>
        <TextField
          label="PIN"
          type="password"
          inputmode="numeric"
          autocomplete="off"
          maxlength={6}
          bind:value={pin}
        />
        {#if error}<p class="err" role="alert">{error}</p>{/if}
        <Button variant="primary" type="submit" full>Unlock with PIN</Button>
      </form>
      <div class="foot">
        <Button variant="ghost" size="sm" onclick={leave}>Go back</Button>
        {#if reset && !reset.ready}
          <span class="t-caption t-2">PIN reset in {hours(reset.remainingMs)}</span>
          <Button variant="ghost" size="sm" onclick={cancelReset}>Cancel reset</Button>
        {:else}
          <Button variant="ghost" size="sm" onclick={forgot}>
            {reset?.ready ? 'Turn the lock off' : 'Forgot PIN'}
          </Button>
        {/if}
      </div>
      {#if resetNote}<p class="t-caption t-2">{resetNote} Reading stays locked until then.</p>{/if}
    </div>
  </div>
{/if}

<style>
  .lock {
    position: fixed;
    inset: 0;
    display: grid;
    place-items: center;
    background: var(--color-bg);
    z-index: 50;
  }
  .card {
    width: min(360px, 90vw);
    display: flex;
    flex-direction: column;
    align-items: center;
    gap: 12px;
    text-align: center;
  }
  .moon {
    display: grid;
    place-items: center;
    width: 72px;
    height: 72px;
    border-radius: 50%;
    color: var(--color-primary);
    background: var(--color-primary-soft);
  }
  h1,
  p {
    margin: 0;
  }
  form {
    width: 100%;
    display: flex;
    flex-direction: column;
    gap: 10px;
    text-align: left;
  }
  .foot {
    display: flex;
    align-items: center;
    gap: 8px;
  }
  .err {
    color: var(--color-danger);
    font-size: 13px;
  }
</style>
