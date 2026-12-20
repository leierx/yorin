<script lang="ts">
  import { api, errorText } from '$lib/api';
  import type { CoverChange, MangaDetails, MangaSourceInfo } from '$lib/api/types';
  import Button from '$lib/ds/components/Button.svelte';
  import Icon from '$lib/ds/components/Icon.svelte';
  import Sheet from '$lib/ds/components/Sheet.svelte';
  import TextField from '$lib/ds/components/TextField.svelte';
  import { keys } from '$lib/keys/scopes.svelte';
  import { ui } from '$lib/stores/ui.svelte';
  import Cover from './Cover.svelte';
  import { statusLabel } from './format';
  import { checkItem, openMenu } from './menu';
  import { capitalizeGenre, differs, parseGenres } from './edit';

  /**
   * The Edit sheet (iOS `EditMangaSheet`, J2K's `EditMangaDialog`): the cover (an image file, or back to the
   * source's), title, author, artist, status, description and genres. Fields start at what the page shows; the
   * source's values show as placeholders and "Reset to source info" puts them back. Only what differs from the
   * source is stored, so refreshes keep the edits.
   */
  let {
    open = $bindable(false),
    manga,
    onsaved,
  }: { open?: boolean; manga: MangaDetails; onsaved?: () => void } = $props();

  let source = $state<MangaSourceInfo | null>(null);
  let title = $state('');
  let author = $state('');
  let artist = $state('');
  let description = $state('');
  let status = $state(0);
  let tags = $state<string[]>([]);
  let newTag = $state('');
  let cover = $state<CoverChange>({ kind: 'keep' });
  let picked = $state<string | null>(null);
  let saving = $state(false);

  $effect(() => {
    if (!open) return;
    title = manga.title;
    author = manga.author ?? '';
    artist = manga.artist ?? '';
    description = manga.description ?? '';
    status = manga.status;
    tags = [...manga.genres];
    newTag = '';
    cover = { kind: 'keep' };
    picked = null;
    source = null;
    api.mangaSourceInfo(manga.id).then(
      (s) => (source = s),
      (e) => ui.toast({ title: "Couldn't load the source's details", detail: errorText(e), tone: 'danger' }),
    );
  });

  const STATUSES = [0, 1, 2, 3, 4, 5, 6];
  const edit = $derived({
    title,
    author,
    artist,
    description,
    genres: tags,
    status,
  });
  const dirty = $derived(source ? differs(edit, source) : false);
  const customCover = $derived(
    cover.kind === 'set'
      ? true
      : cover.kind === 'reset'
        ? false
        : (source?.hasCustomCover ?? manga.hasCustomCover),
  );
  const preview = $derived(
    cover.kind === 'set'
      ? picked
      : cover.kind === 'reset'
        ? (source?.sourceCoverUrl ?? null)
        : manga.thumbnailUrl,
  );
  const canChangeCover = $derived(source?.canChangeCover ?? false);

  async function chooseCover() {
    try {
      const path = await api.pickFile('Choose a cover', ['png', 'jpg', 'jpeg', 'webp', 'gif']);
      if (!path) return;
      const url = await api.coverPreview(path);
      picked = url;
      cover = { kind: 'set', path };
    } catch (e) {
      ui.toast({ title: "Couldn't use that image", detail: errorText(e), tone: 'danger' });
    }
  }

  function resetCover() {
    cover = source?.hasCustomCover ? { kind: 'reset' } : { kind: 'keep' };
    picked = null;
  }

  function addTag() {
    const added = parseGenres(newTag).map(capitalizeGenre);
    for (const t of added) if (!tags.some((x) => x.toLowerCase() === t.toLowerCase())) tags = [...tags, t];
    newTag = '';
  }

  function resetFields() {
    if (!source) return;
    title = source.title;
    author = source.author ?? '';
    artist = source.artist ?? '';
    description = source.description ?? '';
    status = source.status;
    tags = [...source.genres];
    newTag = '';
  }

  function statusMenu(e: MouseEvent) {
    openMenu(
      e,
      STATUSES.map((s) => checkItem(statusLabel(s), status === s, () => (status = s))),
    );
  }

  async function save() {
    if (saving) return;
    addTag();
    saving = true;
    try {
      await api.saveMangaEdit(
        manga.id,
        {
          title,
          author,
          artist,
          description,
          genres: tags,
          status,
        },
        cover,
      );
      open = false;
      onsaved?.();
    } catch (e) {
      ui.toast({ title: "Couldn't save", detail: errorText(e), tone: 'danger' });
    } finally {
      saving = false;
    }
  }

  $effect(() => {
    if (!open) return;
    return keys.push(
      'edit-manga',
      [{ combo: 'Mod+Enter', run: () => void save(), inInputs: true, label: 'Save' }],
      {
        modal: true,
      },
    );
  });
</script>

<Sheet bind:open label="Edit title" width={620} padded={false}>
  <form
    class="edit"
    onsubmit={(e) => {
      e.preventDefault();
      void save();
    }}
  >
    <header>
      <h2>Edit</h2>
    </header>
    <div class="scroll">
      <div class="cover-row">
        <div class="thumb"><Cover src={preview} title={title || manga.title} /></div>
        <div class="cover-actions">
          <strong>Cover</strong>
          {#if canChangeCover}
            <Button variant="glass" size="sm" icon="upload" onclick={chooseCover}>Choose an image…</Button>
            {#if customCover}
              <Button variant="ghost" size="sm" icon="history" onclick={resetCover}>Reset cover</Button>
            {/if}
          {:else}
            <p class="note">Add the title to your library to change its cover.</p>
          {/if}
        </div>
      </div>

      <div class="grid">
        <TextField label="Title" bind:value={title} placeholder={source?.title ?? ''} data-autofocus />
        <TextField label="Author" bind:value={author} placeholder={source?.author ?? 'Unknown'} />
        <TextField label="Artist" bind:value={artist} placeholder={source?.artist ?? 'Unknown'} />
        <div class="field">
          <span class="lbl">Status</span>
          <button type="button" class="select" onclick={statusMenu}>
            {statusLabel(status)}<Icon name="chevron-down" size={15} />
          </button>
        </div>
      </div>

      <label class="field">
        <span class="lbl">Description</span>
        <textarea rows="5" bind:value={description} placeholder={source?.description ?? 'No description'}
        ></textarea>
      </label>

      <div class="field">
        <span class="lbl">Genres</span>
        <div class="chips">
          {#if !tags.length}<span class="note">No genres</span>{/if}
          {#each tags as t (t)}
            <button
              type="button"
              class="chip"
              aria-label="Remove {t}"
              onclick={() => (tags = tags.filter((x) => x !== t))}
            >
              {t}<Icon name="close" size={12} stroke={2.4} />
            </button>
          {/each}
        </div>
        <div class="add">
          <input
            placeholder="Add genre (commas add several)"
            bind:value={newTag}
            onkeydown={(e) => {
              if (e.key === 'Enter') {
                e.preventDefault();
                e.stopPropagation();
                addTag();
              }
            }}
          />
          <Button variant="glass" size="sm" icon="plus" disabled={!newTag.trim()} onclick={addTag}>
            Add
          </Button>
        </div>
      </div>

      {#if source && dirty}
        <div class="reset">
          <Button variant="ghost" icon="history" onclick={resetFields}>Reset to source info</Button>
          <p class="note">Brings back the title, authors, status, description and genres from the source.</p>
        </div>
      {/if}
    </div>
    <footer>
      <Button variant="ghost" onclick={() => (open = false)}>Cancel</Button>
      <Button variant="primary" type="submit" disabled={saving || !title.trim()}>Save</Button>
    </footer>
  </form>
</Sheet>

<style>
  .edit {
    display: flex;
    flex-direction: column;
    max-height: min(84vh, 780px);
  }
  header {
    padding: 18px 24px 6px;
  }
  h2 {
    margin: 0;
    font-size: 18px;
    font-weight: 800;
  }
  .scroll {
    overflow: auto;
    padding: 8px 24px 12px;
    display: flex;
    flex-direction: column;
    gap: 16px;
  }
  .cover-row {
    display: flex;
    gap: 18px;
    align-items: center;
  }
  .thumb {
    width: 92px;
    flex: none;
    border-radius: var(--radius-md);
    overflow: hidden;
    box-shadow: 0 6px 18px -6px rgb(0 0 0 / 0.4);
  }
  .cover-actions {
    display: flex;
    flex-direction: column;
    align-items: flex-start;
    gap: 8px;
  }
  .grid {
    display: grid;
    grid-template-columns: 1fr 1fr;
    gap: 14px;
  }
  .grid > :global(:first-child) {
    grid-column: 1 / -1;
  }
  .field {
    display: flex;
    flex-direction: column;
    gap: 6px;
  }
  .lbl {
    font-size: 13px;
    font-weight: 600;
    color: var(--color-text-2);
  }
  textarea,
  .add input,
  .select {
    border: none;
    background: var(--color-fill);
    border-radius: var(--radius-sm);
    padding: 9px 12px;
    font: inherit;
    color: inherit;
    resize: vertical;
  }
  .select {
    height: 36px;
    padding: 0 12px;
    display: flex;
    align-items: center;
    justify-content: space-between;
    cursor: pointer;
    text-align: left;
  }
  textarea:focus,
  .add input:focus {
    outline: none;
    background: var(--color-card);
    box-shadow:
      inset 0 0 0 1px var(--color-primary),
      0 0 0 3px var(--color-primary-soft);
  }
  .chips {
    display: flex;
    flex-wrap: wrap;
    gap: 6px;
  }
  .chip {
    display: inline-flex;
    align-items: center;
    gap: 6px;
    border: 0;
    cursor: pointer;
    font: inherit;
    font-size: 12.5px;
    padding: 5px 10px;
    border-radius: 999px;
    color: var(--color-text);
    background: var(--color-primary-soft);
  }
  .chip :global(svg) {
    color: var(--color-text-3);
  }
  .add {
    display: flex;
    gap: 8px;
  }
  .add input {
    flex: 1;
    height: 36px;
    padding: 0 12px;
  }
  .note {
    margin: 0;
    font-size: 12.5px;
    color: var(--color-text-3);
  }
  .reset {
    display: flex;
    flex-direction: column;
    align-items: flex-start;
    gap: 4px;
  }
  footer {
    display: flex;
    justify-content: flex-end;
    gap: 10px;
    padding: 12px 24px 18px;
    border-top: 1px solid var(--color-hairline);
  }
</style>
