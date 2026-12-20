import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { describe, expect, it } from 'vitest';
import {
  catchUpDue,
  countsJson,
  dailyCount,
  localDay,
  lockState,
  pinReset,
  pinValid,
  planProgress,
  streak,
  unlockUntil,
} from './plan';

const cases = JSON.parse(
  readFileSync(resolve(process.cwd(), '../../contracts/fixtures/logic-cases.json'), 'utf8'),
).readingPlan;

describe('readingPlan (shared fixtures)', () => {
  it('dailyCount', () => {
    for (const [raw, expect_] of cases.dailyCount) expect(dailyCount(raw)).toBe(expect_);
  });
  it('planProgress', () => {
    for (const c of cases.planProgress)
      expect(planProgress(c.queue, c.finishedToday), c.name).toEqual(c.expect);
  });
  it('localDay', () => {
    for (const c of cases.localDay) expect(localDay(c.at, c.timeZone)).toBe(c.expect);
  });
  it('streak', () => {
    for (const c of cases.streak) expect(streak(c.now, c.timeZone, c.metDays), c.name).toEqual(c.expect);
  });
  it('lockState', () => {
    for (const c of cases.lockState) expect(lockState(c), c.name).toBe(c.expect);
  });
  it('unlockUntil', () => {
    for (const c of cases.unlockUntil) expect(unlockUntil(c.now, c.timeZone), c.name).toBe(c.expect);
  });
  it('pinReset', () => {
    for (const c of cases.pinReset) expect(pinReset(c.requestedAt, c.now), c.name).toEqual(c.expect);
  });
  it('pinValid', () => {
    for (const [pin, ok] of cases.pinValid) expect(pinValid(pin), pin).toBe(ok);
  });
});

describe('plan helpers', () => {
  it('writes counts sorted and drops series that left the queue', () => {
    expect(countsJson({ b: 2, a: 30, gone: 3, c: 0 }, ['b', 'a', 'c'])).toBe('{"a":20,"b":2}');
  });
  it('catches up after a month away', () => {
    const now = Date.UTC(2026, 11, 20);
    expect(catchUpDue({ lastRead: now - 31 * 86_400_000, unread: 3, now })).toBe(true);
    expect(catchUpDue({ lastRead: now - 10 * 86_400_000, unread: 3, now })).toBe(false);
    expect(catchUpDue({ lastRead: now - 40 * 86_400_000, unread: 0, now })).toBe(false);
    expect(
      catchUpDue({ lastRead: now - 40 * 86_400_000, unread: 2, now, hiddenAt: now - 40 * 86_400_000 }),
    ).toBe(false);
  });
});
