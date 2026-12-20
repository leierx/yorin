<script lang="ts">
  import { errorText } from '$lib/api';
  import Button from '$lib/ds/components/Button.svelte';
  import Group from '$lib/ds/components/Group.svelte';
  import Icon from '$lib/ds/components/Icon.svelte';
  import ListRow from '$lib/ds/components/ListRow.svelte';
  import Sheet from '$lib/ds/components/Sheet.svelte';
  import TextField from '$lib/ds/components/TextField.svelte';
  import Toggle from '$lib/ds/components/Toggle.svelte';
  import { tvApi, type TvInvite } from './api';

  /**
   * Settings › Send to TV (iOS `SendToTVView`): the Yorin Android TV app shows a code; paste its link here, choose
   * what goes, and the library, tracker logins and add-ons go to the TV over the local network, sealed with the
   * code's one-time key. A computer has no camera to scan with, so the code's link is pasted (the TV shows it
   * under the QR code).
   */
  type Step = 'code' | 'choose' | 'sending' | 'sent' | 'failed';
  let open = $state(false);
  let step = $state<Step>('code');
  let code = $state('');
  let invite = $state<TvInvite | null>(null);
  let message = $state('');
  let reading = $state(false);
  let library = $state(true);
  let trackers = $state(true);
  let addons = $state(true);
  let mediaSources = $state(true);
  let mangaSources = $state(true);

  const nothing = $derived(!library && !trackers && !addons && !mediaSources && !mangaSources);

  function start() {
    step = 'code';
    code = '';
    invite = null;
    message = '';
    open = true;
  }

  async function read() {
    if (!code.trim() || reading) return;
    reading = true;
    try {
      invite = await tvApi.invite(code);
      step = 'choose';
    } catch (e) {
      message = errorText(e);
      step = 'failed';
    } finally {
      reading = false;
    }
  }

  async function send() {
    step = 'sending';
    try {
      await tvApi.send(code, { library, trackers, addons, mediaSources, mangaSources });
      step = 'sent';
    } catch (e) {
      message = errorText(e);
      step = 'failed';
    }
  }
</script>

<Group
  header="Send to TV"
  footer="On the TV: Yorin › Settings › Transfer from phone. Computer and TV must be on the same network."
>
  <ListRow
    title="Send to the Yorin TV app…"
    subtitle="Your library, tracker logins and add-ons, to an Android TV"
    icon="tv"
    color="indigo"
  >
    {#snippet trailing()}
      <Button size="sm" variant="secondary" onclick={start}>Send…</Button>
    {/snippet}
  </ListRow>
</Group>

<Sheet bind:open label="Send to TV" width={460}>
  <div class="flow">
    {#if step === 'code'}
      <h2 class="t-title3">Send to TV</h2>
      <p class="t-2">Paste the link under the code on the TV. It starts with yorin-transfer://</p>
      <TextField
        label="The code's link"
        placeholder="yorin-transfer://192.168.1.20:41234?…"
        bind:value={code}
        onkeydown={(e: KeyboardEvent) => e.key === 'Enter' && void read()}
      />
      <div class="actions">
        <Button variant="ghost" onclick={() => (open = false)}>Cancel</Button>
        <Button variant="primary" disabled={!code.trim() || reading} onclick={read}>Continue</Button>
      </div>
    {:else if step === 'choose' && invite}
      <h2 class="t-title3">Send to {invite.host}</h2>
      <Group
        footer="Your library, progress and categories go as a full backup, merged into the TV's.{invite.malLoggedIn
          ? " MyAnimeList's login is tied to this app, so log in to it again on the TV."
          : ''} Manga sources come over when an Android extension has the same source; the TV asks to install each."
      >
        <label class="opt">
          <span>Library & progress</span><Toggle label="Library and progress" bind:checked={library} />
        </label>
        <label class="opt">
          <span>Tracker logins</span><Toggle label="Tracker logins" bind:checked={trackers} />
        </label>
        <label class="opt">
          <span>Stremio add-ons</span><Toggle label="Stremio add-ons" bind:checked={addons} />
        </label>
        <label class="opt">
          <span>Anime & video sources</span><Toggle
            label="Anime and video sources"
            bind:checked={mediaSources}
          />
        </label>
        <label class="opt">
          <span>Manga sources</span><Toggle label="Manga sources" bind:checked={mangaSources} />
        </label>
      </Group>
      <div class="actions">
        <Button variant="ghost" onclick={() => (open = false)}>Cancel</Button>
        <Button variant="primary" disabled={nothing} onclick={send}>Send</Button>
      </div>
    {:else if step === 'sending'}
      <div class="center">
        <span class="spin" aria-hidden="true"></span>
        <h2 class="t-title3">Sending…</h2>
      </div>
    {:else if step === 'sent'}
      <div class="center">
        <span class="badge ok"><Icon name="check" size={24} stroke={2.6} /></span>
        <h2 class="t-title3">Sent. Finish on the TV.</h2>
        <div class="actions"><Button variant="primary" onclick={() => (open = false)}>Done</Button></div>
      </div>
    {:else}
      <div class="center">
        <span class="badge bad"><Icon name="alert" size={22} stroke={2} /></span>
        <h2 class="t-title3">That didn't work</h2>
        <p class="t-2">{message}</p>
        <div class="actions">
          <Button variant="ghost" onclick={() => (open = false)}>Close</Button>
          <Button variant="primary" onclick={start}>Try again</Button>
        </div>
      </div>
    {/if}
  </div>
</Sheet>

<style>
  .flow {
    display: flex;
    flex-direction: column;
    gap: 14px;
    min-height: 200px;
  }
  .opt {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 12px;
    padding: 11px 14px;
  }
  .actions {
    display: flex;
    justify-content: flex-end;
    gap: 8px;
  }
  .center {
    flex: 1;
    display: flex;
    flex-direction: column;
    align-items: center;
    justify-content: center;
    text-align: center;
    gap: 10px;
    padding: 20px 0;
  }
  .spin {
    width: 28px;
    height: 28px;
    border-radius: 50%;
    border: 3px solid var(--color-fill-2);
    border-top-color: var(--color-primary);
    animation: spin 0.9s linear infinite;
  }
  @keyframes spin {
    to {
      transform: rotate(360deg);
    }
  }
  .badge {
    width: 48px;
    height: 48px;
    border-radius: 50%;
    display: grid;
    place-items: center;
  }
  .badge.ok {
    background: color-mix(in srgb, var(--color-success) 18%, transparent);
    color: var(--color-success);
  }
  .badge.bad {
    background: color-mix(in srgb, var(--color-danger) 15%, transparent);
    color: var(--color-danger);
  }
</style>
