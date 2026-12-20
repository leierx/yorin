import { describe, expect, it } from 'vitest';
import type { MangaSourceInfo } from '$lib/api/types';
import { capitalizeGenre, differs, parseGenres } from './edit';

const source: MangaSourceInfo = {
  title: 'Weekly',
  author: 'Ann',
  artist: null,
  description: 'Words',
  genres: ['Action', 'Drama'],
  status: 1,
  hasEdits: false,
  hasCustomCover: false,
  sourceCoverUrl: null,
  canChangeCover: true,
};
const same = {
  title: 'Weekly',
  author: 'Ann',
  artist: '',
  description: 'Words',
  genres: ['Action', 'Drama'],
  status: 1,
};

describe('the edit sheet', () => {
  it('parses and capitalises genres', () => {
    expect(parseGenres(' slice of life, ,action ')).toEqual(['slice of life', 'action']);
    expect(capitalizeGenre('slice of life')).toBe('Slice of life');
  });

  it('counts only real differences from the source', () => {
    expect(differs(same, source)).toBe(false);
    expect(differs({ ...same, author: '' }, source)).toBe(false);
    expect(differs({ ...same, title: 'Mine' }, source)).toBe(true);
    expect(differs({ ...same, genres: ['Horror'] }, source)).toBe(true);
    expect(differs({ ...same, status: 2 }, source)).toBe(true);
  });
});
