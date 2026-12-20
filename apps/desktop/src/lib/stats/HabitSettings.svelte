<script lang="ts">
  import { goto } from '$app/navigation';
  import { api, errorText } from '$lib/api';
  import Button from '$lib/ds/components/Button.svelte';
  import Group from '$lib/ds/components/Group.svelte';
  import ListRow from '$lib/ds/components/ListRow.svelte';
  import Segmented from '$lib/ds/components/Segmented.svelte';
  import Toggle from '$lib/ds/components/Toggle.svelte';
  import { ui } from '$lib/stores/ui.svelte';
  import { cancelReset, requestReset } from './lock.svelte';
  import { GOAL_RANGE, habits } from './habits.svelte';
  import { pinReset } from './plan';
  import PinSheet from './PinSheet.svelte';
  import type { GoalMode } from './prefs';

  /** Settings › Reading habits (iOS `ReadingHabitsSettingsView`): the daily goal, the plan, the lock and its PIN. */
  const h = $derived(habits.value);
  let setPin = $state(false);
  let verify = $state<'off' | 'change'>('off');
  let verifyOpen = $state(false);
  let changePin = $state(false);
  let now = $state(Date.now());
  $effect(() => {
    const t = setInterval(() => (now = Date.now()), 30_000);
    return () => clearInterval(t);
  });
  const reset = $derived(h.resetRequestedAt != null ? pinReset(h.resetRequestedAt, now) : null);

  const stepGoal = (d: number) => habits.setGoal(true, h.dailyGoal + d);

  function ask(what: 'off' | 'change') {
    verify = what;
    verifyOpen = true;
  }

  async function lockToggle(on: boolean) {
    if (on) {
      if (await api.pin.exists().catch(() => false)) habits.patch({ readingLock: true });
      else setPin = true;
    } else ask('off');
  }

  async function savePin(pin: string): Promise<string | null> {
    try {
      await api.pin.set(pin);
      habits.patch({ readingLock: true, resetRequestedAt: null });
      return null;
    } catch (e) {
      return errorText(e);
    }
  }

  async function checked(pin: string): Promise<string | null> {
    if (!(await api.pin.check(pin))) return "That isn't the PIN.";
    if (verify === 'off') {
      await api.pin.clear();
      habits.patch({ readingLock: false, unlockedUntil: null, resetRequestedAt: null });
    } else changePin = true;
    return null;
  }

  async function forgot() {
    const r = await requestReset();
    if (r.ready) ui.toast({ title: 'The lock is off', tone: 'success' });
    else ui.toast({ title: 'PIN reset started', detail: 'The lock turns off in 24 hours.' });
  }
</script>

<Group
  header="Daily goal"
  footer="Chapters finished a day. The goal and streak sync with your other devices."
>
  <ListRow title="Daily goal" subtitle="Off by default" icon="flame" color="orange">
    {#snippet trailing()}<Toggle
        label="Daily goal"
        checked={h.goalEnabled}
        onchange={(v) => habits.setGoal(v)}
      />{/snippet}
  </ListRow>
  {#if h.goalEnabled}
    <ListRow title="How it is counted" icon="list" color="blue">
      {#snippet trailing()}
        <Segmented
          label="Goal mode"
          size="sm"
          value={h.goalMode}
          onchange={(v: GoalMode) => habits.patch({ goalMode: v })}
          options={[
            { value: 'number', label: 'A number' },
            { value: 'queue', label: 'From my queue' },
          ]}
        />
      {/snippet}
    </ListRow>
    {#if h.goalMode === 'number'}
      <ListRow title="Chapters a day" icon="check-circle" color="green">
        {#snippet trailing()}
          <span class="stepper">
            <Button
              size="sm"
              variant="secondary"
              disabled={h.dailyGoal <= GOAL_RANGE[0]}
              onclick={() => stepGoal(-1)}
              aria-label="Fewer"
            >
              −
            </Button>
            <b>{h.dailyGoal}</b>
            <Button
              size="sm"
              variant="secondary"
              disabled={h.dailyGoal >= GOAL_RANGE[1]}
              onclick={() => stepGoal(1)}
              aria-label="More"
            >
              +
            </Button>
          </span>
        {/snippet}
      </ListRow>
    {:else}
      <ListRow
        title="Today's plan"
        subtitle="Set chapters a day for each series in your Binge queue"
        icon="list-checks"
        color="teal"
        chevron
        onclick={() => goto('/plan')}
      />
    {/if}
  {/if}
</Group>

<Group
  header="In the reader"
  footer="The note after a finished chapter, and the row of series left for a month with new chapters."
>
  <ListRow
    title="Chapter count note"
    subtitle="“Chapter 7 today · 3 left to goal”"
    icon="sparkles"
    color="purple"
  >
    {#snippet trailing()}<Toggle
        label="Chapter count note"
        checked={h.readerToast}
        onchange={(v) => habits.patch({ readerToast: v })}
      />{/snippet}
  </ListRow>
  <ListRow
    title="Pick up again"
    subtitle="Series left for a month with new chapters, on Home"
    icon="history"
    color="indigo"
  >
    {#snippet trailing()}<Toggle
        label="Pick up again"
        checked={h.pickUpAgain}
        onchange={(v) => habits.patch({ pickUpAgain: v })}
      />{/snippet}
  </ListRow>
</Group>

<Group
  header="Reading lock"
  footer="Stop reading when today's goal is met: the next chapter you open asks for your PIN. The PIN stays in this computer's keychain and is never synced. It lifts at midnight."
>
  <ListRow
    title="Stop reading when the goal is met"
    subtitle={h.goalEnabled ? undefined : 'Turn on the daily goal first'}
    icon="lock"
    color="red"
  >
    {#snippet trailing()}<Toggle
        label="Reading lock"
        checked={h.readingLock}
        disabled={!h.goalEnabled}
        onchange={lockToggle}
      />{/snippet}
  </ListRow>
  {#if h.readingLock}
    <ListRow title="Change PIN" icon="pencil" color="gray" chevron onclick={() => ask('change')} />
    <ListRow
      title="Forgot PIN"
      subtitle={reset && !reset.ready
        ? `The lock turns off in ${Math.ceil(reset.remainingMs / 3_600_000)} h`
        : 'Turns the lock off after 24 hours'}
      icon="circle-alert"
      color="orange"
    >
      {#snippet trailing()}
        {#if reset && !reset.ready}
          <Button size="sm" variant="secondary" onclick={cancelReset}>Cancel</Button>
        {:else}
          <Button size="sm" variant="secondary" onclick={forgot}>
            {reset?.ready ? 'Turn off' : 'Reset'}
          </Button>
        {/if}
      {/snippet}
    </ListRow>
  {/if}
</Group>

<PinSheet
  bind:open={setPin}
  title="Set a PIN"
  message="You'll use it to keep reading once the goal is met. 4 to 6 digits."
  confirm
  action="Turn on"
  onsubmit={savePin}
/>
<PinSheet
  bind:open={verifyOpen}
  title={verify === 'off' ? 'Turn the lock off' : 'Change PIN'}
  message="Enter your PIN."
  onsubmit={checked}
  action="Continue"
/>
<PinSheet bind:open={changePin} title="New PIN" confirm action="Save" onsubmit={savePin} />

<style>
  .stepper {
    display: inline-flex;
    align-items: center;
    gap: 10px;
    font-variant-numeric: tabular-nums;
  }
</style>
