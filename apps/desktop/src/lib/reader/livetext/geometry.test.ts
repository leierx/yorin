import { describe, expect, it } from 'vitest';
import { clampPan, clampZoom, fitFrame, fitScaleX, lineStyle } from './geometry';

describe('live text geometry', () => {
  it('fits the page into the view', () => {
    expect(fitFrame(1000, 1500, 800, 600)).toEqual({ w: 400, h: 600 });
    expect(fitFrame(1000, 500, 800, 600)).toEqual({ w: 800, h: 400 });
    expect(fitFrame(1000, 1500, 800, 600, 2)).toEqual({ w: 800, h: 1200 });
    expect(fitFrame(0, 10, 800, 600)).toEqual({ w: 0, h: 0 });
  });

  it('places a line by fractions of the frame', () => {
    const s = lineStyle({ x: 0.1, y: 0.5, w: 0.5, h: 0.04 }, { w: 400, h: 600 });
    expect(s).toMatchObject({ left: 40, top: 300, width: 200, height: 24 });
    expect(s.fontSize).toBeCloseTo(19.68, 1);
  });

  it('keeps the font readable for tiny boxes', () => {
    expect(lineStyle({ x: 0, y: 0, w: 1, h: 0 }, { w: 10, h: 10 }).fontSize).toBe(4);
  });

  it('stretches measured text to its box, within sane limits', () => {
    expect(fitScaleX(100, 150)).toBe(1.5);
    expect(fitScaleX(0, 150)).toBe(1);
    expect(fitScaleX(10, 1000)).toBe(4);
    expect(fitScaleX(1000, 10)).toBe(0.25);
  });

  it('clamps zoom to 1..4 and the pan to the page', () => {
    expect(clampZoom(0.2)).toBe(1);
    expect(clampZoom(9)).toBe(4);
    const frame = { w: 800, h: 1200 };
    expect(clampPan(50, 50, frame, 400, 600)).toEqual({ x: 0, y: 0 });
    expect(clampPan(-900, -900, frame, 400, 600)).toEqual({ x: -400, y: -600 });
    // A page smaller than the view is centred.
    expect(clampPan(0, 0, { w: 200, h: 300 }, 400, 600)).toEqual({ x: 100, y: 150 });
  });
});
