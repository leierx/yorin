import { describe, expect, it } from 'vitest';
import { duration, isoWeek } from './dates';
import { heatLevel, heatmapWeeks, habitSummary, longestRun, streak, toastText, yearReview } from './habits';
import { makeInsights, sessions } from './insights';
import {
  RecapLibrary,
  makeHeadlines,
  periodContaining,
  periodFromKey,
  periodTitle,
  recapReady,
} from './recap';
import { librarySummary } from './data';
import { formatBytes } from './format';
import { habitDefaults, sanitizeHabits, withMetDay } from './prefs';
import { ReadingClock } from './readingClock';
import { daysToFinish, paceText, seriesStats, summaryText } from './seriesStats';

const at = (y: number, m: number, d: number, h = 12) => new Date(y, m - 1, d, h).getTime();
const entry = (mangaId: number, lastRead: number, timeRead = 0, genre: string | null = null) => ({
  mangaId,
  title: `S${mangaId}`,
  genre,
  lastRead,
  timeRead,
});

describe('streaks', () => {
  const day = (d: number) => new Date(2026, 10, d).getTime();
  it('counts back from today, or yesterday while today is open', () => {
    expect(streak(new Set([day(12), day(13), day(14)]), new Date(2026, 10, 14, 9))).toBe(3);
    expect(streak(new Set([day(12), day(13)]), new Date(2026, 10, 14, 9))).toBe(2);
    expect(streak(new Set([day(11)]), new Date(2026, 10, 14))).toBe(0);
  });
  it('finds the longest run', () => {
    expect(longestRun(new Set([day(1), day(2), day(4), day(5), day(6)]))).toBe(3);
  });
  it('meets the goal streak per day', () => {
    const t = [at(2026, 11, 13), at(2026, 11, 13), at(2026, 11, 14), at(2026, 11, 14), at(2026, 11, 14)];
    const s = habitSummary(t, new Date(2026, 10, 14, 20), 2);
    expect(s.today).toBe(3);
    expect(s.goalStreak).toBe(2);
    expect(habitSummary(t, new Date(2026, 10, 14), 3).goalStreak).toBe(1);
  });
});

describe('heatmap', () => {
  it('ends on today and levels by chapters', () => {
    const weeks = heatmapWeeks(4, new Date(2026, 10, 18));
    expect(weeks).toHaveLength(4);
    expect(weeks.at(-1)!.at(-1)!.getDate()).toBe(18);
    expect([0, 1, 2, 3, 6, 7, 20].map(heatLevel)).toEqual([0, 1, 2, 2, 3, 4, 4]);
  });
});

describe('insights', () => {
  it('joins close chapters into sessions', () => {
    const s = sessions([
      entry(1, at(2026, 11, 1, 10), 600_000),
      entry(1, at(2026, 11, 1, 10) + 900_000, 600_000),
      entry(2, at(2026, 11, 3)),
    ]);
    expect(s.map((x) => x.chapters)).toEqual([2, 1]);
  });
  it('ranks genres by time when there is any', () => {
    const i = makeInsights(
      [entry(1, at(2026, 11, 1), 5000, 'Action, Drama'), entry(2, at(2026, 11, 2), 9000, 'drama')],
      new Date(2026, 10, 3),
    );
    expect(i.genres[0]).toMatchObject({ chapters: 2, time: 14000 });
    expect(i.genresByTime).toBe(true);
    expect(i.chapterCount).toBe(2);
  });
});

describe('year in review', () => {
  it('counts the year and its longest run', () => {
    const f = (id: number, t: number) => ({
      chapterId: id,
      mangaId: 1,
      mangaTitle: 'A',
      finishedAt: t,
      chapterName: '',
      chapterNumber: id,
    });
    const r = yearReview(
      2026,
      [f(1, at(2026, 1, 1)), f(2, at(2026, 1, 2)), f(3, at(2026, 1, 2)), f(4, at(2025, 12, 31))],
      new Map([['2026-01-01', 60_000]]),
      999,
    );
    expect(r).toMatchObject({ chapters: 3, time: 60_000, activeDays: 2, longestStreak: 2, seriesCount: 1 });
    expect(r.busiestDay!.chapters).toBe(2);
  });
});

describe('recaps', () => {
  it('names periods by ISO week and month', () => {
    expect(periodContaining('week', new Date(2026, 0, 1)).key).toBe('week-2026-W01');
    expect(periodContaining('week', new Date(2027, 0, 1)).key).toBe('week-2026-W53');
    expect(isoWeek(new Date(2026, 10, 14))).toEqual({ year: 2026, week: 46 });
    expect(periodContaining('month', new Date(2026, 10, 14)).key).toBe('month-2026-11');
    expect(periodTitle(periodContaining('week', new Date(2026, 10, 14)), new Date(2026, 10, 14))).toBe(
      'Nov 9 – 15',
    );
  });
  it('numbers every week of a year once, across daylight saving changes', () => {
    const keys = new Set<string>();
    for (
      let d = new Date(2026, 0, 5);
      d.getFullYear() === 2026;
      d = new Date(d.getFullYear(), d.getMonth(), d.getDate() + 7)
    ) {
      keys.add(periodContaining('week', d).key);
    }
    expect(keys.size).toBe(52);
  });
  it('round-trips keys', () => {
    for (const k of ['week-2026-W46', 'week-2026-W53', 'week-2026-W01', 'month-2026-11'])
      expect(periodFromKey(k)!.key).toBe(k);
    expect(periodFromKey('nope')).toBeNull();
  });
  it('totals a week against the one before, with headlines', () => {
    const series = new Map([[1, { id: 1, title: 'Alpha', status: 1, caughtUp: false, thumbnailUrl: null }]]);
    const entries = [
      ...Array.from({ length: 12 }, (_, i) => entry(1, at(2026, 11, 10 + (i % 5), 23), 60_000)),
      entry(1, at(2026, 11, 3), 60_000),
    ];
    const lib = new RecapLibrary(entries, series);
    const p = periodContaining('week', new Date(2026, 10, 12));
    const r = lib.recap(p, new Date(2026, 10, 20));
    expect(r.totals).toMatchObject({ chapters: 12, series: 1 });
    expect(r.previous.chapters).toBe(1);
    expect(r.inProgress).toBe(false);
    expect(r.longestStreak).toBe(5);
    expect(r.headlines.map((h) => h.kind)).toContain('hooked');
    expect(lib.periods('week')).toHaveLength(2);
  });
  it('a single chapter is only a summary', () => {
    const lib = new RecapLibrary([entry(1, at(2026, 11, 3))], new Map());
    const r = lib.recap(periodContaining('week', new Date(2026, 10, 3)), new Date(2026, 10, 20));
    expect(r.headlines.map((h) => h.kind)).toEqual(['summary']);
    expect(makeHeadlines({ ...r, totals: { chapters: 0, time: 0, series: 0 } }, [], new Date())).toEqual([]);
  });
});

describe('recap reminder', () => {
  const read = (y: number, m: number, d: number) => at(y, m, d, 10);
  it('offers last week once it has ended, until seen', () => {
    const now = new Date(2026, 11, 16, 9); // Wed Dec 16, week 51
    const lastWeek = periodContaining('week', new Date(2026, 11, 9));
    expect(recapReady([read(2026, 12, 10)], now, new Set())?.key).toBe(lastWeek.key);
    expect(recapReady([read(2026, 12, 10)], now, new Set([lastWeek.key]))).toBeNull();
    expect(recapReady([read(2026, 12, 16)], now, new Set())).toBeNull();
  });
  it('prefers last month in the week after it ends', () => {
    const now = new Date(2026, 11, 3, 9);
    expect(recapReady([read(2026, 11, 20), read(2026, 11, 30)], now, new Set())?.key).toBe('month-2026-11');
    expect(recapReady([read(2026, 11, 20)], new Date(2026, 11, 12), new Set())).toBeNull();
  });
});

describe('habit prefs', () => {
  it('keeps what validates and reads any other goal mode as a number', () => {
    const h = sanitizeHabits({
      goalEnabled: true,
      dailyGoal: 99,
      goalMode: 'weekly',
      metDays: ['2026-12-03', 'x', '2026-12-01', '2026-12-03'],
    });
    expect(h).toMatchObject({
      goalEnabled: true,
      dailyGoal: 5,
      goalMode: 'number',
      metDays: ['2026-12-01', '2026-12-03'],
    });
    expect(sanitizeHabits(null)).toEqual(habitDefaults);
    expect(sanitizeHabits({ goalMode: 'queue' }).goalMode).toBe('queue');
  });
  it('only ever adds days met', () => {
    expect(withMetDay(['2026-12-02'], '2026-12-01')).toEqual(['2026-12-01', '2026-12-02']);
    const same = ['2026-12-02'];
    expect(withMetDay(same, '2026-12-02')).toBe(same);
  });
});

describe('reading clock', () => {
  it('counts between page turns, at most two minutes after the last', () => {
    const c = new ReadingClock();
    const t = at(2026, 11, 3, 10);
    c.resume(t);
    c.activity(t + 30_000);
    c.activity(t + 30_000 + 10 * 60_000);
    expect(c.take()).toEqual([{ day: '2026-11-03', timeRead: 30_000 + 120_000 }]);
    c.pause(t + 11 * 60_000);
    expect(c.take()).toEqual([{ day: '2026-11-03', timeRead: 30_000 }]);
    c.activity(t + 20 * 60_000);
    expect(c.take()).toEqual([]);
  });
  it('splits time at local midnight', () => {
    const c = new ReadingClock();
    const t = new Date(2026, 10, 3, 23, 59, 0).getTime();
    c.resume(t);
    c.pause(t + 90_000);
    expect(c.take()).toEqual([
      { day: '2026-11-03', timeRead: 60_000 },
      { day: '2026-11-04', timeRead: 30_000 },
    ]);
  });
});

describe('series stats', () => {
  it('works out the pace and the finish estimate', () => {
    const s = seriesStats(
      {
        timeRead: 12_000_000,
        finishTimes: [at(2026, 11, 1), at(2026, 11, 1), at(2026, 11, 3), at(2026, 11, 5)],
        firstRead: at(2026, 11, 1),
        lastRead: at(2026, 11, 5),
      },
      10,
    );
    expect(s).toMatchObject({ chaptersFinished: 4, readingDays: 3, daysToFinish: 13 });
    expect(s.chaptersPerDay).toBeCloseTo(0.8);
    expect(summaryText(s)).toBe('3h 20m read · 0.8 chapters a day');
    expect(paceText(s.daysToFinish)).toBe("At your pace you'll finish in 13 days");
    expect(daysToFinish(0, null)).toBe(0);
    expect(paceText(daysToFinish(3, null))).toBe('Finish a chapter to get an estimate');
  });
});

describe('library summary and text', () => {
  it('sums the library', () => {
    const e = (id: number, readCount: number, total: number, status: number) =>
      ({
        id,
        sourceName: 'Src',
        status,
        readCount,
        total,
        unread: total - readCount,
        categoryIds: [],
        tracks: [{ syncId: 1, status: 1 }],
      }) as never;
    const s = librarySummary([e(1, 10, 10, 2), e(2, 3, 10, 1), e(3, 0, 5, 1)], [], () => 'AniList');
    expect(s).toMatchObject({
      series: 3,
      chapters: 25,
      read: 13,
      completedSeries: 1,
      inProgressSeries: 1,
      notStartedSeries: 1,
    });
    expect(s.byStatus[0]).toEqual({ name: 'Ongoing', count: 2 });
    expect(s.byTracker).toEqual([{ name: 'AniList', count: 3 }]);
  });
  it('formats sizes', () => {
    expect(formatBytes(0)).toBe('0 B');
    expect(formatBytes(812_000_000)).toBe('812 MB');
    expect(formatBytes(3_450_000_000)).toBe('3.5 GB');
  });
  it('formats durations and the reader note', () => {
    expect(duration(30_000)).toBe('0m');
    expect(duration(3_900_000)).toBe('1h 5m');
    expect(toastText(2, 5)).toBe('Chapter 2 today · 3 left to goal');
    expect(toastText(5, 5)).toBe('Chapter 5 today · Goal reached');
  });
});
