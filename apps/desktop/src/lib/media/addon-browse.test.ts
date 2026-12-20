import { describe, expect, it } from 'vitest';
import { addonHref, addonsFor, appendPage, browsable, mergeResults, nextSkip } from './addon-browse';
import type { MediaCard, StremioAddon } from './types';

const addon = (over: Partial<StremioAddon>): StremioAddon => ({
  key: 'https://a.test/manifest.json',
  manifestId: 'a',
  name: 'A',
  version: '1',
  description: null,
  logo: null,
  host: 'a.test',
  types: ['movie'],
  resources: ['catalog', 'stream'],
  enabled: true,
  builtIn: false,
  configurable: false,
  needsSetup: false,
  position: 0,
  returnsTorrents: false,
  anime: 'none',
  cloudStream: null,
  ...over,
});
const card = (url: string): MediaCard => ({
  provider: 'stremio',
  url,
  title: url,
  kind: 'movie',
  thumbnailUrl: null,
  year: null,
  mediaId: null,
  inLibrary: false,
  caption: null,
});

describe('add-on tiles by mode', () => {
  const anime = addon({ key: 'anime', cloudStream: { anime: true, moviesTV: false } });
  const movies = addon({ key: 'movies', cloudStream: { anime: false, moviesTV: true } });
  const both = addon({ key: 'both', cloudStream: { anime: true, moviesTV: true } });
  const plain = addon({ key: 'plain' });
  const builtIn = addon({ key: 'cinemeta', builtIn: true });
  const all = [anime, movies, both, plain, builtIn];

  it('lists anime-capable CloudStream extensions under Anime only', () => {
    expect(addonsFor(all, 'anime').map((a) => a.key)).toEqual(['anime', 'both']);
  });

  it('lists movie/TV extensions and plain add-ons under Movies & TV, not built-in ones', () => {
    expect(addonsFor(all, 'movies').map((a) => a.key)).toEqual(['movies', 'both', 'plain']);
  });

  it('skips add-ons that are off, need setup or have no catalog', () => {
    expect(browsable(addon({ enabled: false }))).toBe(false);
    expect(browsable(addon({ needsSetup: true }))).toBe(false);
    expect(browsable(addon({ resources: ['stream'] }))).toBe(false);
    expect(browsable(addon({}))).toBe(true);
  });

  it('encodes the key in the route', () => {
    expect(addonHref('https://a.test/m.json')).toBe('/addon/https%3A%2F%2Fa.test%2Fm.json');
  });
});

describe('shelf paging', () => {
  it('asks for the next page from what it holds', () => {
    expect(nextSkip({ pages: true }, 20, null)).toBe(20);
    expect(nextSkip({ pages: true }, 40, 20)).toBe(40);
  });

  it('stops without skip, when empty, or after an empty page', () => {
    expect(nextSkip({ pages: false }, 20, null)).toBeNull();
    expect(nextSkip({ pages: true }, 0, null)).toBeNull();
    expect(nextSkip({ pages: true }, 20, 0)).toBeNull();
  });

  it('appends only new titles', () => {
    expect(appendPage([card('a'), card('b')], [card('b'), card('c')]).map((c) => c.url)).toEqual([
      'a',
      'b',
      'c',
    ]);
  });

  it('merges search results from several catalogs', () => {
    expect(mergeResults([[card('a')], [card('a'), card('b')]]).map((c) => c.url)).toEqual(['a', 'b']);
  });
});
