import { describe, expect, it } from 'vitest';
import { WHOLE_PAGE, detectPanels, type Rect } from './panels';

/** Panel detection on synthetic pages: white pages with black-bordered boxes for panels (iOS `PanelDetectionTests`). */
const W = 300;
const H = 450;
const box = (x: number, y: number, w: number, h: number): Rect => ({ x, y, w, h });

function page(boxes: Rect[], background = 255, ink = 0): Uint8Array {
  const gray = new Uint8Array(W * H).fill(background);
  for (const b of boxes) {
    for (let y = b.y; y < b.y + b.h; y++) {
      for (let x = b.x; x < b.x + b.w; x++) {
        const border = x < b.x + 3 || x >= b.x + b.w - 3 || y < b.y + 3 || y >= b.y + b.h - 3;
        gray[y * W + x] = border ? ink : 230;
      }
    }
  }
  return gray;
}

/** Whether a found panel (fractions) is the box: its middle inside it, left and bottom edges close. */
function matches(found: Rect, b: Rect) {
  const cx = (found.x + found.w / 2) * W;
  const cy = (found.y + found.h / 2) * H;
  return (
    cx >= b.x &&
    cx <= b.x + b.w &&
    cy >= b.y &&
    cy <= b.y + b.h &&
    Math.abs(found.x * W - b.x) < 12 &&
    Math.abs((found.y + found.h) * H - (b.y + b.h)) < 12
  );
}

function expectOrder(found: Rect[], boxes: Rect[]) {
  expect(found).toHaveLength(boxes.length);
  boxes.forEach((b, i) => expect(matches(found[i]!, b), `panel ${i}`).toBe(true));
}

const grid = [box(20, 20, 120, 195), box(160, 20, 120, 195), box(20, 235, 120, 195), box(160, 235, 120, 195)];

describe('panel detection', () => {
  it('reads a 2x2 grid left to right, and right to left in manga mode', () => {
    expectOrder(detectPanels(page(grid), W, H, false), [grid[0]!, grid[1]!, grid[2]!, grid[3]!]);
    expectOrder(detectPanels(page(grid), W, H, true), [grid[1]!, grid[0]!, grid[3]!, grid[2]!]);
  });

  it('reads three rows top to bottom, each in reading order', () => {
    const boxes = [
      box(20, 20, 260, 120),
      box(20, 160, 80, 130),
      box(120, 160, 160, 130),
      box(20, 310, 260, 120),
    ];
    expectOrder(detectPanels(page(boxes), W, H, false), boxes);
    expectOrder(detectPanels(page(boxes), W, H, true), [boxes[0]!, boxes[2]!, boxes[1]!, boxes[3]!]);
  });

  it('reads a tall panel beside two stacked ones by column', () => {
    const boxes = [box(20, 20, 120, 410), box(160, 20, 120, 195), box(160, 235, 120, 195)];
    expectOrder(detectPanels(page(boxes), W, H, true), [boxes[1]!, boxes[2]!, boxes[0]!]);
  });

  it('drops specks like page numbers', () => {
    const gray = page(grid);
    for (let y = 438; y < 442; y++) for (let x = 148; x < 152; x++) gray[y * W + x] = 0;
    expect(detectPanels(gray, W, H, false)).toHaveLength(4);
  });

  it('works on black gutters too', () => {
    expect(detectPanels(page(grid, 0, 255), W, H, false)).toHaveLength(4);
  });

  it('gives the whole page without gutters, on a blank page and on a single panel', () => {
    const art = new Uint8Array(W * H);
    for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) art[y * W + x] = 60 + ((x + y) % 120);
    expect(detectPanels(art, W, H, true)).toEqual(WHOLE_PAGE);
    expect(detectPanels(new Uint8Array(W * H).fill(255), W, H, false)).toEqual(WHOLE_PAGE);
    expect(detectPanels(page([box(20, 20, 260, 410)]), W, H, false)).toEqual(WHOLE_PAGE);
  });

  it('gives fractions of the page with a bit of margin', () => {
    const found = detectPanels(page(grid), W, H, false);
    for (const r of found) {
      expect(r.x).toBeGreaterThanOrEqual(0);
      expect(r.y).toBeGreaterThanOrEqual(0);
      expect(r.x + r.w).toBeLessThanOrEqual(1);
      expect(r.y + r.h).toBeLessThanOrEqual(1);
    }
    expect(found[0]!.x * W).toBeLessThan(20);
    expect((found[0]!.x + found[0]!.w) * W).toBeGreaterThan(140);
  });
});

import { panelView, stepPanel } from './panels';

describe('stepping through panels', () => {
  it('goes forward through the panels, then turns', () => {
    expect(stepPanel(null, 4, true)).toEqual({ kind: 'panel', index: 0 });
    expect(stepPanel(2, 4, true)).toEqual({ kind: 'panel', index: 3 });
    expect(stepPanel(3, 4, true)).toEqual({ kind: 'turn' });
  });
  it('goes back through them to the whole page, then turns', () => {
    expect(stepPanel(2, 4, false)).toEqual({ kind: 'panel', index: 1 });
    expect(stepPanel(0, 4, false)).toEqual({ kind: 'panel', index: null });
    expect(stepPanel(null, 4, false)).toEqual({ kind: 'turn' });
  });
  it('turns on a page without panels', () => {
    expect(stepPanel(null, 1, true)).toEqual({ kind: 'turn' });
    expect(stepPanel(null, 0, false)).toEqual({ kind: 'turn' });
  });
  it('zooms a panel to fill the stage, centred and within the limits', () => {
    const v = panelView({ x: 0, y: 0, w: 0.5, h: 0.5 }, { w: 400, h: 600 }, { w: 400, h: 600 });
    expect(v.s).toBe(2);
    expect(v.x).toBeCloseTo(200 - 100 * 2);
    expect(v.y).toBeCloseTo(300 - 150 * 2);
    expect(panelView({ x: 0, y: 0, w: 0.05, h: 0.05 }, { w: 400, h: 600 }, { w: 400, h: 600 }).s).toBe(4);
  });
});
