import { describe, expect, it } from 'vitest';
import type { LibraryEntry } from '$lib/api/types';
import {
  addDays,
  confidenceTitle,
  expectedReleases,
  inferRhythm,
  rhythmSummary,
  startOfDay,
  upcomingDays,
} from './rhythm';

const NOW = new Date(2026, 11, 16, 12).getTime(); // Wednesday
const day = (n: number) => addDays(startOfDay(NOW), n) + 9 * 3_600_000;
/** Releases every `step` days, the latest `back` days ago. */
const every = (step: number, count: number, back = 1) =>
  Array.from({ length: count }, (_, i) => day(-back - i * step));

describe('inferRhythm', () => {
  it('needs four release days', () => {
    expect(inferRhythm(every(7, 3), NOW)).toEqual({ kind: 'unknown' });
    expect(inferRhythm([], NOW)).toEqual({ kind: 'unknown' });
  });
  it('finds a weekly weekday', () => {
    const r = inferRhythm(every(7, 8, 1), NOW);
    expect(r).toMatchObject({ kind: 'weekly', weekday: 2 }); // Tuesday
    expect(rhythmSummary(r)).toBe('Usually updates on Tuesdays');
  });
  it('counts several chapters on one day as one release', () => {
    const dates = [...every(7, 6), ...every(7, 6).map((d) => d + 3_600_000)];
    expect(inferRhythm(dates, NOW)).toMatchObject({ kind: 'weekly' });
  });
  it('finds every N days', () => {
    const r = inferRhythm(every(3, 8, 1), NOW);
    expect(r).toMatchObject({ kind: 'everyNDays', days: 3 });
    expect(rhythmSummary(r)).toBe('Usually updates every 3 days');
    expect(rhythmSummary(inferRhythm(every(14, 6, 2), NOW))).toBe('Usually updates every 2 weeks');
    expect(rhythmSummary(inferRhythm(every(1, 6, 0), NOW))).toBe('Usually updates daily');
  });
  it('calls a long silence a hiatus', () => {
    const r = inferRhythm(every(7, 6, 40), NOW);
    expect(r).toMatchObject({ kind: 'hiatus', sinceDays: 40 });
    expect(rhythmSummary(r)).toBe('Likely on hiatus: no new chapter in 40 days');
  });
  it('calls an uneven pace irregular', () => {
    const dates = [1, 2, 9, 11, 25, 27, 50].map((n) => day(-n));
    const r = inferRhythm(dates, NOW);
    expect(r.kind).toBe('irregular');
    expect(rhythmSummary(r)).toMatch(/^Updates irregularly, about every \d+ days$/);
  });
  it('only looks at the latest twelve release days', () => {
    // A once-monthly past, then twelve weekly releases.
    const old = Array.from({ length: 10 }, (_, i) => day(-100 - i * 30));
    expect(inferRhythm([...every(7, 12), ...old], NOW)).toMatchObject({ kind: 'weekly' });
  });
});

describe('expectedReleases', () => {
  it('puts a weekly series on its weekday in the week ahead', () => {
    const last = day(-1); // Tuesday
    const out = expectedReleases({ kind: 'weekly', weekday: 2, confidence: 0.9 }, last, NOW);
    expect(out.map((e) => new Date(e.day).getDay())).toEqual([2]);
    expect(out[0]!.day).toBe(startOfDay(day(6)));
  });
  it('not on a day the series already released', () => {
    const out = expectedReleases({ kind: 'weekly', weekday: 3, confidence: 0.9 }, NOW, NOW);
    expect(out).toEqual([]);
  });
  it('steps every N days and catches up a missed release', () => {
    const out = expectedReleases({ kind: 'everyNDays', days: 3, confidence: 0.7 }, day(-10), NOW);
    expect(out.map((e) => Math.round((e.day - startOfDay(NOW)) / 86_400_000))).toEqual([2, 5]);
  });
  it('guesses an irregular series once, with low confidence', () => {
    const out = expectedReleases({ kind: 'irregular', averageDays: 3 }, day(-1), NOW);
    expect(out).toHaveLength(1);
    expect(out[0]!.confidence).toBe(0.3);
  });
  it('expects nothing from a hiatus', () => {
    expect(expectedReleases({ kind: 'hiatus', usualDays: 7, sinceDays: 40 }, day(-40), NOW)).toEqual([]);
  });
});

describe('upcomingDays', () => {
  const entry = (id: number, title: string, status = 1) => ({ id, title, status }) as LibraryEntry;
  it('lists seven days, skipping finished series, most likely first', () => {
    const library = [entry(1, 'B weekly'), entry(2, 'A weekly'), entry(3, 'Done', 2), entry(4, 'No dates')];
    const dates = new Map([
      [1, every(7, 8)],
      [2, every(7, 8)],
      [3, every(7, 8)],
    ]);
    const days = upcomingDays(library, dates, NOW);
    expect(days).toHaveLength(7);
    const withEntries = days.filter((d) => d.entries.length);
    expect(withEntries).toHaveLength(1);
    expect(withEntries[0]!.entries.map((e) => e.entry.title)).toEqual(['A weekly', 'B weekly']);
  });
});

describe('confidenceTitle', () => {
  it('words a confidence', () => {
    expect([0.9, 0.7, 0.3].map(confidenceTitle)).toEqual(['Very likely', 'Likely', 'Maybe']);
  });
});
