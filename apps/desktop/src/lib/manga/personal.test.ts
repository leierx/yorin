import { describe, expect, it } from 'vitest';
import type { LibraryEntry } from '$lib/api/types';
import {
  adding,
  byKey,
  deletedList,
  moving,
  newList,
  nextInQueue,
  personalDefaults,
  ratingOf,
  removing,
  sanitizePersonal,
  savedList,
  seriesKey,
  toggledInList,
  withRating,
} from './personal';

describe('series keys', () => {
  it('are source, a newline and the url, as sync names a manga', () => {
    expect(seriesKey({ sourceId: '42', url: '/title/a' })).toBe('42\n/title/a');
  });
  it('find library entries', () => {
    const e = { id: 1, sourceId: '42', url: '/a' } as LibraryEntry;
    expect(byKey([e]).get('42\n/a')).toBe(e);
  });
});

describe('queue order', () => {
  it('adds once, removes, moves', () => {
    expect(adding(['a', 'b'], 'a')).toEqual(['a', 'b']);
    expect(adding(['a'], 'b')).toEqual(['a', 'b']);
    expect(removing(['a', 'b'], 'a')).toEqual(['b']);
    expect(moving(['a', 'b', 'c'], 0, 2)).toEqual(['b', 'c', 'a']);
    expect(moving(['a', 'b', 'c'], 2, 0)).toEqual(['c', 'a', 'b']);
    expect(moving(['a', 'b'], 5, 0)).toEqual(['a', 'b']);
  });
  it('offers the next series with chapters left, wrapping round', () => {
    const left = (k: string) => k !== 'b';
    expect(nextInQueue('a', ['a', 'b', 'c'], left)).toBe('c');
    expect(nextInQueue('c', ['a', 'b', 'c'], left)).toBe('a');
    expect(nextInQueue('x', ['b', 'c'], left)).toBe('c');
    expect(nextInQueue('a', ['a'], () => true)).toBeNull();
    expect(nextInQueue('a', ['a', 'b'], () => false)).toBeNull();
  });
});

describe('ratings', () => {
  it('keep a score and a note, drop an empty one', () => {
    let p = withRating(personalDefaults, 'k\nu', { score: 8, note: 'good' });
    expect(ratingOf(p, 'k\nu')).toEqual({ score: 8, note: 'good' });
    p = withRating(p, 'k\nu', { score: null, note: '  ' });
    expect(p.ratings).toEqual({});
  });
  it('cap the note at 500 characters', () => {
    const p = withRating(personalDefaults, 'k\nu', { score: null, note: 'x'.repeat(600) });
    expect(ratingOf(p, 'k\nu').note).toHaveLength(500);
  });
});

describe('top lists', () => {
  it('create, toggle, rank and delete', () => {
    const list = newList('  Top isekai ', ['a\n1']);
    expect(list.name).toBe('Top isekai');
    let p = savedList(personalDefaults, list);
    p = toggledInList(p, list.id, 'b\n2');
    expect(p.lists[0]!.series).toEqual(['a\n1', 'b\n2']);
    p = toggledInList(p, list.id, 'a\n1');
    expect(p.lists[0]!.series).toEqual(['b\n2']);
    p = savedList(p, { ...p.lists[0]!, name: 'Renamed' });
    expect(p.lists).toHaveLength(1);
    expect(p.lists[0]!.name).toBe('Renamed');
    expect(deletedList(p, list.id).lists).toEqual([]);
  });
});

describe('sanitizePersonal daily counts', () => {
  it('keeps the reading plan counts the phones write, within 1 to 20', () => {
    const p = sanitizePersonal({
      dailyCounts: { '1\n/a': 3, '1\n/b': 0, '1\n/c': 21, bad: 2, '1\n/d': 2.5 },
    });
    expect(p.dailyCounts).toEqual({ '1\n/a': 3 });
  });
});

describe('sanitizePersonal', () => {
  it('keeps what validates', () => {
    const p = sanitizePersonal({
      ratings: {
        'a\n1': { score: 9, note: 'n' },
        bad: { score: 11, note: '' },
        'c\n3': { score: null, note: '' },
      },
      queue: ['a\n1', 'a\n1', 5, 'nokey'],
      lists: [{ id: 'x', name: ' L ', series: ['a\n1', 'a\n1'] }, { id: 1 }, { id: 'y', name: ' ' }],
    });
    expect(p.ratings).toEqual({ 'a\n1': { score: 9, note: 'n' } });
    expect(p.queue).toEqual(['a\n1']);
    expect(p.lists).toEqual([{ id: 'x', name: 'L', series: ['a\n1'] }]);
  });
  it('falls back to the defaults', () => {
    expect(sanitizePersonal(null)).toEqual(personalDefaults);
    expect(sanitizePersonal('x')).toEqual(personalDefaults);
  });
});
