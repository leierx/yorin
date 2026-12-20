import { describe, expect, it } from 'vitest';
import {
  DEFAULT_SECONDS_PER_PAGE,
  chapterEstimates,
  fallbackPace,
  knownPages,
  median,
  paceFrom,
  paceLabel,
  paceSeconds,
  type PaceSample,
} from './readingPace';

const sample = (seconds: number, lastPage: number, read = true): PaceSample => ({
  timeRead: seconds * 1000,
  lastPageRead: lastPage,
  pagesLeft: 0,
  read,
});

describe('reading pace', () => {
  it('uses the default until there is enough history', () => {
    expect(paceFrom([])).toEqual(fallbackPace);
    expect(paceFrom([sample(100, 19), sample(100, 19)]).isPersonal).toBe(false);
  });

  it('takes the median seconds per page, ignoring implausible chapters', () => {
    const pace = paceFrom([
      sample(200, 19), // 10 s a page
      sample(100, 19), // 5
      sample(300, 19), // 15
      sample(5, 19), // 0.25: skipped through
      sample(60 * 60 * 5, 19), // 900: left open
    ]);
    expect(pace.isPersonal).toBe(true);
    expect(pace.secondsPerPage).toBe(10);
  });

  it('gives a chapter median only with enough finished chapters', () => {
    expect(paceFrom([sample(600, 29), sample(660, 29), sample(540, 29)]).secondsPerChapter).toBe(600);
    expect(paceFrom([sample(600, 29), sample(660, 29)]).secondsPerChapter).toBeNull();
  });

  it('labels durations', () => {
    expect(paceLabel(10)).toBe('<1 min');
    expect(paceLabel(360)).toBe('~6 min');
    expect(paceLabel(3600)).toBe('~1 h');
    expect(paceLabel(4200)).toBe('~1 h 10 min');
  });

  it('estimates seconds from pages or the chapter median', () => {
    expect(paceSeconds(fallbackPace, 10)).toBe(10 * DEFAULT_SECONDS_PER_PAGE);
    expect(paceSeconds(fallbackPace, 0)).toBeNull();
    expect(paceSeconds(fallbackPace, null)).toBeNull();
    expect(paceSeconds({ ...fallbackPace, secondsPerChapter: 500 }, null)).toBe(500);
    expect(median([3, 1, 2, 4])).toBe(2.5);
  });

  it('labels unread chapters, and the time left on a started one', () => {
    const ch = (id: number, read: boolean, lastPageRead: number, pagesLeft: number) => ({
      id,
      read,
      lastPageRead,
      pagesLeft,
    });
    const chapters = [ch(1, true, 19, 0), ch(2, false, 0, 0), ch(3, false, 4, 10), ch(4, false, 0, 0)];
    expect(knownPages(chapters[2]!)).toBe(15);
    const labels = chapterEstimates(chapters, fallbackPace);
    expect(labels.has('1')).toBe(false);
    // Unopened chapters take the series' median page count (15 pages here), 90 s at 6 s a page.
    expect(labels.get('2')).toBe('~2 min');
    expect(labels.get('3')).toBe('~1 min left');
  });
});
