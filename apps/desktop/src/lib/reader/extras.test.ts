import { describe, expect, it } from 'vitest';
import { ENHANCE_LEVELS, enhanceKernel, enhanceLevel, enhanceScale, needsEnhance } from './enhance';
import {
  SLEEP_CHAPTER_END,
  sleepFire,
  sleepFireAtChapterEnd,
  sleepIsDue,
  sleepOff,
  sleepRemaining,
  sleepResume,
  sleepSet,
  sleepStatus,
  sleepTitle,
} from './sleepTimer';
import { readerDefaults, sanitizeReaderPrefs } from './prefs';

describe('page enhance', () => {
  it('only touches pages narrower than they are shown', () => {
    expect(needsEnhance(800, 1600)).toBe(true);
    expect(needsEnhance(1600, 1600)).toBe(false);
    expect(needsEnhance(1599, 1600)).toBe(false); // within the tolerance
    expect(needsEnhance(0, 1600)).toBe(false);
    expect(needsEnhance(800, Number.NaN)).toBe(false);
  });

  it('caps the upscale and grows the sharpening with it', () => {
    expect(enhanceScale(100, 1600)).toBe(4);
    expect(enhanceLevel(1600, 1600)).toBe(0);
    expect(enhanceLevel(1500, 1600)).toBe(1);
    expect(enhanceLevel(800, 1600)).toBeLessThan(enhanceLevel(400, 1600));
    expect(enhanceLevel(100, 1600)).toBe(ENHANCE_LEVELS);
  });

  it('builds a 3x3 kernel that sums to one', () => {
    for (let level = 1; level <= ENHANCE_LEVELS; level++) {
      const k = enhanceKernel(level).split(' ').map(Number);
      expect(k).toHaveLength(9);
      expect(k.reduce((a, b) => a + b, 0)).toBeCloseTo(1, 2);
    }
  });

  it('is off by default and survives sanitising', () => {
    expect(readerDefaults.enhancePages).toBe(false);
    expect(sanitizeReaderPrefs({ enhancePages: true }).enhancePages).toBe(true);
    expect(sanitizeReaderPrefs({ enhancePages: 'yes' }).enhancePages).toBe(false);
  });
});

describe('sleep timer', () => {
  const t0 = 1_000_000;
  it('counts down to its deadline and fires once', () => {
    const t = sleepSet(15, t0);
    expect(sleepRemaining(t, t0)).toBe(900);
    expect(sleepIsDue(t, t0 + 899_000)).toBe(false);
    const fired = sleepFire(t, t0 + 900_000);
    expect(fired?.fired).toBe(true);
    expect(sleepFire(fired!, t0 + 901_000)).toBeNull();
  });

  it('resumes with the same timer, and "after this chapter" turns off', () => {
    const fired = sleepFire(sleepSet(30, t0), t0 + 30 * 60_000)!;
    const again = sleepResume(fired, t0 + 2_000_000);
    expect(again.minutes).toBe(30);
    expect(again.fired).toBe(false);
    const chapter = sleepFireAtChapterEnd(sleepSet(SLEEP_CHAPTER_END, t0))!;
    expect(chapter.fired).toBe(true);
    expect(sleepResume(chapter, t0).minutes).toBe(0);
    expect(sleepFireAtChapterEnd(sleepSet(15, t0))).toBeNull();
  });

  it('reads out its state', () => {
    expect(sleepTitle(0)).toBe('Off');
    expect(sleepTitle(45)).toBe('45 min');
    expect(sleepTitle(SLEEP_CHAPTER_END)).toBe('After this chapter');
    expect(sleepStatus(sleepOff(), t0)).toBe('Off');
    expect(sleepStatus(sleepSet(15, t0), t0 + 60_000)).toBe('14 min left');
    expect(sleepStatus(sleepSet(15, t0), t0 + 890_000)).toBe('Less than a minute left');
    expect(sleepStatus(sleepSet(SLEEP_CHAPTER_END, t0), t0)).toBe('Stops after this chapter');
  });
});
