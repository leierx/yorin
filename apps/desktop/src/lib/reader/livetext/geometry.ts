import type { TextBox } from './api';

/** The page image's box inside the live-text view, in CSS pixels. */
export type Frame = { w: number; h: number };

/** Fits an image of `iw` x `ih` into `vw` x `vh` at `zoom` (iOS: fitted to width, then zoom 1 to 4). */
export function fitFrame(iw: number, ih: number, vw: number, vh: number, zoom = 1): Frame {
  if (iw <= 0 || ih <= 0 || vw <= 0 || vh <= 0) return { w: 0, h: 0 };
  const s = Math.min(vw / iw, vh / ih) * zoom;
  return { w: iw * s, h: ih * s };
}

export type LineStyle = { left: number; top: number; width: number; height: number; fontSize: number };

/** A line's box in pixels on `frame`; the font is as tall as the line, so the glyphs sit where the page's do. */
export function lineStyle(box: TextBox, frame: Frame): LineStyle {
  const height = box.h * frame.h;
  return {
    left: box.x * frame.w,
    top: box.y * frame.h,
    width: box.w * frame.w,
    height,
    fontSize: Math.max(4, height * 0.82),
  };
}

/** The horizontal stretch that makes text measured `natural` px wide fill `target` px (clamped: a wild value means a bad measure). */
export function fitScaleX(natural: number, target: number): number {
  if (!(natural > 0) || !(target > 0)) return 1;
  return Math.min(4, Math.max(0.25, target / natural));
}

/** Clamps zoom to iOS' 1 to 4 range. */
export const clampZoom = (z: number) => Math.min(4, Math.max(1, z));

/** Pan limits at `zoom` so the page never leaves the view: the offset runs from `-(extra)` to 0 on each axis. */
export function clampPan(
  x: number,
  y: number,
  frame: Frame,
  vw: number,
  vh: number,
): { x: number; y: number } {
  const lim = (p: number, content: number, view: number) =>
    content <= view ? (view - content) / 2 : Math.min(0, Math.max(view - content, p));
  return { x: lim(x, frame.w, vw), y: lim(y, frame.h, vh) };
}
