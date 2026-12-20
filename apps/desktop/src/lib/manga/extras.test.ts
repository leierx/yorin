import { describe, expect, it } from 'vitest';
import type { LibraryEntry, UpdatePreviewEntry } from '$lib/api/types';
import { DAY } from './smart';
import { findDuplicates, normalizeTitle } from './duplicates';
import { isStalled, pickSurprise, reasonTitle, surpriseCandidates, weight } from './surprise';
import { buildPreview, matchingPreview, previewSummary, skippedCount } from './updatePreview';

const NOW = 1_800_000_000_000;
const entry = (over: Partial<LibraryEntry>): LibraryEntry =>
  ({
    id: 1,
    sourceId: '10',
    sourceName: 'Source',
    url: '/a',
    title: 'Title',
    status: 1,
    unread: 5,
    readCount: 0,
    total: 5,
    lastRead: 0,
    tracks: [],
    ...over,
  }) as LibraryEntry;

describe('normalizeTitle', () => {
  it('ignores case, accents, width, punctuation and spacing', () => {
    expect(normalizeTitle('Kaguya-sama: Love Is War')).toBe(normalizeTitle('kaguya sama love is war'));
    expect(normalizeTitle('Re:Zero')).toBe(normalizeTitle('Re Zero'));
    expect(normalizeTitle('Pokémon')).toBe('pokemon');
    expect(normalizeTitle('ＡＢＣ１２３')).toBe('abc123');
    expect(normalizeTitle('進撃の巨人')).toBe('進撃の巨人');
    expect(normalizeTitle('!!!')).toBe('');
  });
});

describe('findDuplicates', () => {
  const lib = [
    entry({ id: 1, sourceId: '10', title: 'One Piece' }),
    entry({ id: 2, sourceId: '20', title: 'one-piece' }),
    entry({ id: 3, sourceId: '10', title: 'Other' }),
    entry({ id: 4, sourceId: '30', title: 'ONE PIECE' }),
  ];
  it('finds the same normalised title, other sources first, never itself', () => {
    const found = findDuplicates({ id: 1, sourceId: '10', title: 'One Piece' }, lib);
    expect(found.map((e) => e.id)).toEqual([2, 4]);
    const same = findDuplicates({ id: 9, sourceId: '10', title: 'One Piece!' }, lib);
    expect(same.map((e) => e.id)).toEqual([2, 4, 1]);
  });
  it('finds nothing for an empty title', () => {
    expect(findDuplicates({ id: 9, sourceId: '10', title: '' }, lib)).toEqual([]);
  });
});

describe('surprise me', () => {
  it('picks series with unread chapters that are planned, stalled or never started', () => {
    const lib = [
      entry({ id: 1, tracks: [{ syncId: 2, status: 5 }] }), // plan to read
      entry({ id: 2, tracks: [{ syncId: 2, status: 2 }] }), // completed on a tracker
      entry({ id: 3, lastRead: NOW - 40 * DAY, readCount: 3 }), // stalled
      entry({ id: 4, lastRead: NOW - 3 * DAY, readCount: 3 }), // recent
      entry({ id: 5 }), // never started
      entry({ id: 6, unread: 0 }),
      entry({ id: 7, tracks: [{ syncId: 2, status: 4 }] }), // dropped
    ];
    const out = surpriseCandidates(lib, 30, NOW);
    expect(out.map((c) => [c.entry.id, c.reason.kind])).toEqual([
      [1, 'planToRead'],
      [3, 'stalled'],
      [5, 'notStarted'],
    ]);
    expect(reasonTitle(out[1]!.reason)).toBe("You haven't read it in 40 days");
    expect(reasonTitle({ kind: 'stalled', days: 95 })).toBe('You stopped reading 3 months ago');
  });
  it('knows stalled', () => {
    expect(isStalled({ lastRead: NOW - 31 * DAY, unread: 2 }, 30, NOW)).toBe(true);
    expect(isStalled({ lastRead: 0, unread: 2 }, 30, NOW)).toBe(false);
    expect(isStalled({ lastRead: NOW - 31 * DAY, unread: 0 }, 30, NOW)).toBe(false);
    expect(isStalled({ lastRead: NOW - 31 * DAY, unread: 2 }, 0, NOW)).toBe(false);
  });
  it('weights by unread, levelling off', () => {
    const w = (unread: number) => weight({ entry: entry({ unread }), reason: { kind: 'notStarted' } });
    expect(w(0)).toBe(1);
    expect(w(4)).toBe(7);
    expect(w(200)).toBe(w(5000));
  });
  it('picks by weight, skipping seen ones unless nothing is left', () => {
    const c = surpriseCandidates([entry({ id: 1, unread: 4 }), entry({ id: 2, unread: 100 })], 30, NOW);
    expect(pickSurprise(c, new Set(), () => 0)!.entry.id).toBe(1);
    expect(pickSurprise(c, new Set(), () => 0.99)!.entry.id).toBe(2);
    expect(pickSurprise(c, new Set([1]), () => 0)!.entry.id).toBe(2);
    expect(pickSurprise(c, new Set([1, 2]), () => 0)!.entry.id).toBe(1);
    expect(pickSurprise([], new Set())).toBeNull();
  });
});

describe('update preview', () => {
  const row = (id: number, title: string, skip: string | null, never = false): UpdatePreviewEntry => ({
    entry: entry({ id, title, sourceName: id % 2 ? 'Atlas' : 'Birch' }),
    never,
    skip,
  });
  const rows = [
    row(1, 'Zed', null),
    row(2, 'Alpha', null),
    row(3, 'Done', 'completed'),
    row(4, 'Never', 'onlyFetchOnce', true),
    row(5, 'Backlog', 'hasUnread'),
    row(6, 'Excluded', 'excludedCategory'),
    row(7, 'Another done', 'completed'),
  ];
  it('groups skipped titles by reason in precedence order, titles sorted', () => {
    const p = buildPreview(rows);
    expect(p.willUpdate.map((r) => r.entry.title)).toEqual(['Alpha', 'Zed']);
    expect(p.skipped.map((g) => g.reason)).toEqual([
      'excludedCategory',
      'onlyFetchOnce',
      'completed',
      'hasUnread',
    ]);
    expect(p.skipped[2]!.entries.map((r) => r.entry.title)).toEqual(['Another done', 'Done']);
    expect(skippedCount(p)).toBe(5);
    expect(previewSummary(p)).toBe('2 will be checked · 5 skipped');
  });
  it('searches title and source, dropping empty groups', () => {
    const p = matchingPreview(buildPreview(rows), 'atlas');
    expect(p.willUpdate.map((r) => r.entry.title)).toEqual(['Zed']);
    expect(p.skipped.map((g) => g.reason)).toEqual(['completed', 'hasUnread']);
    expect(matchingPreview(buildPreview(rows), 'done').skipped.map((g) => g.reason)).toEqual(['completed']);
    expect(matchingPreview(buildPreview(rows), '  ')).toEqual(buildPreview(rows));
  });
  it('treats an unknown reason as checked', () => {
    expect(buildPreview([row(1, 'X', 'somethingNew')]).willUpdate).toHaveLength(1);
  });
});
