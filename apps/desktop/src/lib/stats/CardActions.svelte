<script lang="ts">
  import { errorText } from '$lib/api';
  import Button from '$lib/ds/components/Button.svelte';
  import { ui } from '$lib/stores/ui.svelte';
  import { copyCard, saveCard, type CardSpec } from './cardImage';

  /** Save the card as a PNG or copy it to the clipboard: the desktop form of the iOS share sheet. */
  let { spec, fileName }: { spec: CardSpec; fileName: string } = $props();
  let busy = $state(false);

  async function run(action: () => Promise<void>) {
    busy = true;
    try {
      await action();
    } catch (e) {
      ui.toast({ title: "Couldn't make the picture", detail: errorText(e), tone: 'danger' });
    } finally {
      busy = false;
    }
  }
  const save = () =>
    run(async () => {
      const where = await saveCard(spec, fileName);
      if (where) ui.toast({ title: 'Picture saved', detail: where, tone: 'success' });
    });
  const copy = () =>
    run(async () => {
      await copyCard(spec);
      ui.toast({ title: 'Picture copied', tone: 'success' });
    });
</script>

<Button icon="copy" loading={busy} onclick={copy}>Copy</Button>
<Button icon="download" variant="primary" loading={busy} onclick={save}>Save PNG</Button>
