import { beforeEach, describe, expect, it } from 'vitest';
import { searchableSources, sourcePrefs } from './prefs.svelte';

describe('source prefs', () => {
  beforeEach(() => {
    localStorage.clear();
    sourcePrefs.pinned = [];
    sourcePrefs.lastUsed = null;
  });
  it('pins and unpins, and keeps them', () => {
    sourcePrefs.toggle('/sources/a');
    sourcePrefs.toggle('/sources/b');
    expect(sourcePrefs.isPinned('/sources/a')).toBe(true);
    sourcePrefs.toggle('/sources/a');
    expect(sourcePrefs.pinned).toEqual(['/sources/b']);
    expect(JSON.parse(localStorage.getItem('yorin.sources.pinned')!)).toEqual(['/sources/b']);
  });
  it('remembers the last source used', () => {
    sourcePrefs.use('/sources/a');
    sourcePrefs.use('/sources/b');
    expect(sourcePrefs.lastUsed).toBe('/sources/b');
    expect(localStorage.getItem('yorin.sources.lastUsed')).toBe('"/sources/b"');
  });
});

describe('searchableSources', () => {
  const list = [{ id: '1' }, { id: '2' }, { id: '3' }];
  it('asks every source unless only pinned', () => {
    expect(searchableSources(list, ['/sources/2'], false)).toHaveLength(3);
    expect(searchableSources(list, ['/sources/2', '/sources/9'], true)).toEqual([{ id: '2' }]);
    expect(searchableSources(list, [], true)).toEqual([]);
  });
});
