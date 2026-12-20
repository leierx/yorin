import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { SOURCE_TIMEOUT_MS, SourceTimeout, withTimeout } from './timeout';

const hung = vi.hoisted(() => ({ never: () => new Promise<never>(() => {}) }));
const fast = vi.hoisted(() => ({ cards: [{ id: 1 }] }));

vi.mock('$lib/sources/prefs.svelte', () => ({
  searchableSources: (l: unknown[]) => l,
  sourcePrefs: { load() {}, pinned: [], onlySearchPinned: false },
}));
vi.mock('$lib/api', () => ({
  api: {
    searchLibrary: async () => [],
    // The first source never answers, the second does.
    search: (id: string) => (id === 'slow' ? hung.never() : Promise.resolve({ mangas: fast.cards })),
    openChallenge: async () => false,
  },
  challengeOf: () => null,
  errorText: (e: unknown) => (e as Error).message,
}));
vi.mock('$lib/manga/library', () => ({ inSearchOrder: () => [] }));
vi.mock('$lib/manga/stores.svelte', () => ({
  library: { entries: [] },
  mangaHref: () => '',
  sources: {
    loaded: true,
    list: [
      { id: 'slow', name: 'Slow', isLocal: false },
      { id: 'ok', name: 'Ok', isLocal: false },
    ],
  },
}));
vi.mock('$lib/media/format', () => ({ mediaHref: () => '' }));
vi.mock('$lib/media', () => ({
  mediaApi: {
    searchProviders: async () => [
      { id: 'hung', name: 'Hung' },
      { id: 'fast', name: 'Fast' },
    ],
    searchOne: (id: string) =>
      id === 'hung'
        ? hung.never()
        : Promise.resolve({ id: 'fast', title: 'Fast', caption: null, items: [{ title: 'x' }] }),
  },
}));
vi.mock('$lib/media/library.svelte', () => ({ mediaLibrary: { anime: [], movies: [] } }));
vi.mock('$lib/novels', () => ({
  novelsApi: {
    bookSearch: () => hung.never(),
    sources: () => hung.never(),
    search: () => hung.never(),
  },
}));
vi.mock('$lib/novels/challenge', () => ({ silentCheck: async () => false }));
vi.mock('$lib/novels/store.svelte', () => ({ novelStore: { entries: [] } }));
vi.mock('$lib/settings/settings.svelte', () => ({
  settings: { value: { enabledModes: { movies: true, anime: true, manga: true, novels: true } } },
}));
vi.mock('$lib/tracking/titles', () => ({ libraryTitle: (t: string) => t }));

describe('search source timeout', () => {
  beforeEach(() => vi.useFakeTimers());
  afterEach(() => vi.useRealTimers());

  it('rejects a never-resolving source after 25 s', async () => {
    const p = withTimeout(hung.never());
    const seen = p.catch((e) => e);
    await vi.advanceTimersByTimeAsync(SOURCE_TIMEOUT_MS - 1);
    let settled = false;
    void seen.then(() => (settled = true));
    await Promise.resolve();
    expect(settled).toBe(false);
    await vi.advanceTimersByTimeAsync(1);
    expect(await seen).toBeInstanceOf(SourceTimeout);
  });

  it('passes a fast answer and a fast failure through', async () => {
    await expect(withTimeout(Promise.resolve(3))).resolves.toBe(3);
    await expect(withTimeout(Promise.reject(new Error('x')))).rejects.toThrow('x');
  });

  it('global search: hung sources time out, the others answer and nothing stays pending', async () => {
    const { globalSearch } = await import('./store.svelte');
    const done = globalSearch.run('apothecary', { force: true });
    await vi.advanceTimersByTimeAsync(1000);
    // The fast manga source shows while the others still hang.
    expect(globalSearch.sourceRows.find((r) => r.source.id === 'ok')?.state).toBe('done');
    expect(globalSearch.sourceRows.find((r) => r.source.id === 'slow')?.state).toBe('loading');
    expect(globalSearch.searching).toBe(true);
    // The fast media provider's row is already there while the hung one waits.
    expect(globalSearch.mediaRows.map((r) => r.id)).toEqual(['fast', 'fast']);
    await vi.advanceTimersByTimeAsync(SOURCE_TIMEOUT_MS);
    await done;
    expect(globalSearch.sourceRows.find((r) => r.source.id === 'slow')?.state).toBe('error');
    expect(globalSearch.sourceRows.find((r) => r.source.id === 'ok')?.state).toBe('done');
    expect(globalSearch.mediaError).toBe('Timed out');
    expect(globalSearch.mediaFailed.map((f) => f.name)).toEqual(['Hung', 'Hung']);
    expect(globalSearch.pending).toBe(0);
  });
});
