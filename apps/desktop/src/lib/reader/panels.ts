/**
 * Panel detection for panel-by-panel reading, a port of iOS `PanelDetector`: the gutters between panels are found
 * on a small greyscale copy of the page with row and column profiles, and the page is cut along them again and
 * again (XY-cut) until no gutter crosses a piece. Pieces too small to be panels (page numbers, stray text) join
 * their nearest panel. When the cut does not look like a comic layout, the whole page is one panel.
 */
export type Rect = { x: number; y: number; w: number; h: number };

/** Pixels at least this light (or at most this dark, on black pages) count as gutter. */
export const LIGHT_THRESHOLD = 200;
export const DARK_THRESHOLD = 55;
/** The share of a gutter line that may still be ink (scan dust, a speech bubble's tail). */
export const INK_ALLOWANCE = 0.01;
/** A gutter is at least this fraction of the page's long side thick. */
export const MINIMUM_GUTTER = 0.006;
/** Pieces under this fraction of the page's area are specks, dropped. */
export const NOISE_AREA = 0.004;
/** Pieces under this fraction of the page's area, or thinner than `MINIMUM_SIDE` of a side, join their nearest panel. */
export const SMALL_AREA = 0.025;
export const MINIMUM_SIDE = 0.06;
/** Panels that cover less of the page than this mean the cut went wrong. */
export const MINIMUM_COVERAGE = 0.45;
/** More panels than this is not a comic layout (a page of text, a texture). */
export const MAXIMUM_PANELS = 16;
/** How far past its border a panel is shown, as a fraction of the page's short side. */
export const PADDING = 0.012;
/** The long side of the copy the page is measured on. */
export const SAMPLE_SIDE = 600;

/** The whole page, the answer when the page has no clear panels. */
export const WHOLE_PAGE: Rect[] = [{ x: 0, y: 0, w: 1, h: 1 }];

type Box = { x: number; y: number; w: number; h: number };
const area = (b: Box) => b.w * b.h;
const union = (a: Box, b: Box): Box => {
  const x = Math.min(a.x, b.x);
  const y = Math.min(a.y, b.y);
  return { x, y, w: Math.max(a.x + a.w, b.x + b.w) - x, h: Math.max(a.y + a.h, b.y + b.h) - y };
};
/** The empty space between two boxes (0 when they touch or overlap). */
const distance = (a: Box, b: Box) =>
  Math.max(0, Math.max(b.x - (a.x + a.w), a.x - (b.x + b.w))) +
  Math.max(0, Math.max(b.y - (a.y + a.h), a.y - (b.y + b.h)));

class Grid {
  readonly darkGutters: boolean;
  constructor(
    readonly gray: Uint8ClampedArray | Uint8Array,
    readonly width: number,
    readonly height: number,
  ) {
    let dark = 0;
    let total = 0;
    for (let x = 0; x < width; x++) {
      for (const y of [0, height - 1]) {
        total++;
        if (gray[y * width + x]! <= DARK_THRESHOLD) dark++;
      }
    }
    for (let y = 0; y < height; y++) {
      for (const x of [0, width - 1]) {
        total++;
        if (gray[y * width + x]! <= DARK_THRESHOLD) dark++;
      }
    }
    this.darkGutters = dark * 2 > total;
  }

  private isGutter(v: number) {
    return this.darkGutters ? v <= DARK_THRESHOLD : v >= LIGHT_THRESHOLD;
  }

  blankRow(y: number, box: Box): boolean {
    const limit = Math.floor(box.w * INK_ALLOWANCE);
    let ink = 0;
    const start = y * this.width;
    for (let x = box.x; x < box.x + box.w; x++) {
      if (!this.isGutter(this.gray[start + x]!) && ++ink > limit) return false;
    }
    return true;
  }

  blankColumn(x: number, box: Box): boolean {
    const limit = Math.floor(box.h * INK_ALLOWANCE);
    let ink = 0;
    for (let y = box.y; y < box.y + box.h; y++) {
      if (!this.isGutter(this.gray[y * this.width + x]!) && ++ink > limit) return false;
    }
    return true;
  }

  /** The box without the gutter around its content; empty when it is all gutter. */
  trimmed(box: Box): Box {
    let top = box.y;
    let bottom = box.y + box.h;
    while (top < bottom && this.blankRow(top, box)) top++;
    while (bottom > top && this.blankRow(bottom - 1, box)) bottom--;
    if (bottom <= top) return { x: box.x, y: box.y, w: 0, h: 0 };
    const rows = { x: box.x, y: top, w: box.w, h: bottom - top };
    let left = rows.x;
    let right = rows.x + rows.w;
    while (left < right && this.blankColumn(left, rows)) left++;
    while (right > left && this.blankColumn(right - 1, rows)) right--;
    return { x: left, y: rows.y, w: right - left, h: rows.h };
  }

  private piece(box: Box, from: number, to: number, rows: boolean): Box {
    return rows
      ? { x: box.x, y: box.y + from, w: box.w, h: to - from }
      : { x: box.x + from, y: box.y, w: to - from, h: box.h };
  }

  /** The pieces of a box between gutters at least `gap` thick, along rows or columns. */
  private split(box: Box, gap: number, rows: boolean): Box[] {
    const length = rows ? box.h : box.w;
    const pieces: Box[] = [];
    let start = 0;
    let blankRun = 0;
    for (let offset = 0; offset < length; offset++) {
      const blank = rows ? this.blankRow(box.y + offset, box) : this.blankColumn(box.x + offset, box);
      if (blank) {
        blankRun++;
        continue;
      }
      if (blankRun >= gap && offset - blankRun > start) {
        pieces.push(this.piece(box, start, offset - blankRun, rows));
        start = offset;
      } else if (blankRun >= gap) {
        start = offset;
      }
      blankRun = 0;
    }
    if (length - blankRun > start) pieces.push(this.piece(box, start, length - blankRun, rows));
    return pieces;
  }

  /** Cuts a box along its gutters, rows first, and hands each panel to `emit` in reading order. */
  cut(box: Box, gap: number, rtl: boolean, emit: (b: Box) => void, depth = 0) {
    if (box.w <= 0 || box.h <= 0) return;
    if (depth >= 12) return emit(box);
    const rows = this.split(box, gap, true);
    if (rows.length > 1) {
      for (const row of rows) this.cut(this.trimmed(row), gap, rtl, emit, depth + 1);
      return;
    }
    const columns = this.split(box, gap, false);
    if (columns.length > 1) {
      for (const column of rtl ? [...columns].reverse() : columns)
        this.cut(this.trimmed(column), gap, rtl, emit, depth + 1);
      return;
    }
    emit(box);
  }
}

/** Drops specks and joins small pieces to their nearest panel, keeping reading order. */
export function mergePieces(boxes: Box[], pageArea: number, width: number, height: number): Box[] {
  const kept = boxes.filter((b) => area(b) >= pageArea * NOISE_AREA);
  const isSmall = (b: Box) =>
    area(b) < pageArea * SMALL_AREA || b.w < width * MINIMUM_SIDE || b.h < height * MINIMUM_SIDE;
  const panels = kept.filter((b) => !isSmall(b));
  if (!panels.length) return kept;
  for (const small of kept.filter(isSmall)) {
    let best = 0;
    for (let i = 1; i < panels.length; i++) {
      if (distance(panels[i]!, small) < distance(panels[best]!, small)) best = i;
    }
    panels[best] = union(panels[best]!, small);
  }
  return panels;
}

/**
 * The panels of a `width` x `height` greyscale page (row major), in reading order: rows top to bottom, panels in
 * a row right to left when `rtl`, left to right otherwise. Rects are fractions of the page (0…1). A page without
 * clear panels gives `WHOLE_PAGE`.
 */
export function detectPanels(
  gray: Uint8ClampedArray | Uint8Array,
  width: number,
  height: number,
  rtl: boolean,
): Rect[] {
  if (width <= 8 || height <= 8 || gray.length < width * height) return WHOLE_PAGE;
  const page = new Grid(gray, width, height);
  const gap = Math.max(2, Math.round(Math.max(width, height) * MINIMUM_GUTTER));
  const found: Box[] = [];
  page.cut(page.trimmed({ x: 0, y: 0, w: width, h: height }), gap, rtl, (b) => found.push(b));
  const pageArea = width * height;
  const merged = mergePieces(found, pageArea, width, height);
  const coverage = merged.reduce((sum, b) => sum + area(b), 0) / pageArea;
  if (merged.length < 2 || merged.length > MAXIMUM_PANELS || coverage < MINIMUM_COVERAGE) return WHOLE_PAGE;
  const pad = Math.min(width, height) * PADDING;
  return merged.map((b) => {
    const minX = Math.max(0, b.x - pad);
    const minY = Math.max(0, b.y - pad);
    const maxX = Math.min(width, b.x + b.w + pad);
    const maxY = Math.min(height, b.y + b.h + pad);
    return { x: minX / width, y: minY / height, w: (maxX - minX) / width, h: (maxY - minY) / height };
  });
}

/** Greyscale from RGBA, transparent pixels counting as white. */
export function toGray(rgba: Uint8ClampedArray, width: number, height: number): Uint8Array {
  const out = new Uint8Array(width * height);
  for (let i = 0; i < out.length; i++) {
    const a = rgba[i * 4 + 3]! / 255;
    const luma = 0.299 * rgba[i * 4]! + 0.587 * rgba[i * 4 + 1]! + 0.114 * rgba[i * 4 + 2]!;
    out[i] = Math.round(luma * a + 255 * (1 - a));
  }
  return out;
}

const cache = new Map<string, Promise<Rect[]>>();
const CACHE_LIMIT = 300;

/** The panels of a page image by url, measured on a small copy and kept (a page shown again needs no detection). */
export function panelsOf(src: string, rtl: boolean): Promise<Rect[]> {
  const key = `${src}|${rtl ? 'rtl' : 'ltr'}`;
  const hit = cache.get(key);
  if (hit) return hit;
  const p = new Promise<Rect[]>((resolve) => {
    const img = new Image();
    img.crossOrigin = 'anonymous';
    img.onload = () => {
      try {
        const scale = Math.min(1, SAMPLE_SIDE / Math.max(img.naturalWidth, img.naturalHeight));
        const w = Math.max(9, Math.round(img.naturalWidth * scale));
        const h = Math.max(9, Math.round(img.naturalHeight * scale));
        const canvas = document.createElement('canvas');
        canvas.width = w;
        canvas.height = h;
        const ctx = canvas.getContext('2d', { willReadFrequently: true });
        if (!ctx) return resolve(WHOLE_PAGE);
        ctx.drawImage(img, 0, 0, w, h);
        resolve(detectPanels(toGray(ctx.getImageData(0, 0, w, h).data, w, h), w, h, rtl));
      } catch {
        resolve(WHOLE_PAGE);
      }
    };
    img.onerror = () => resolve(WHOLE_PAGE);
    img.src = src;
  });
  cache.set(key, p);
  if (cache.size > CACHE_LIMIT) cache.delete(cache.keys().next().value!);
  return p;
}

/** What a panel step does: move to panel `index` (null: back to the whole page), or turn the page. */
export type PanelStep = { kind: 'panel'; index: number | null } | { kind: 'turn' };

/**
 * Next (or previous) panel, as iOS `stepPanel`: from the whole page next goes to the first panel and previous
 * turns the page; past the last panel the page turns; before the first panel previous shows the whole page.
 * A page with a single panel (or none found) just turns.
 */
export function stepPanel(index: number | null, count: number, forward: boolean): PanelStep {
  if (count <= 1) return { kind: 'turn' };
  if (index === null) return forward ? { kind: 'panel', index: 0 } : { kind: 'turn' };
  if (forward) return index + 1 < count ? { kind: 'panel', index: index + 1 } : { kind: 'turn' };
  return { kind: 'panel', index: index > 0 ? index - 1 : null };
}

/** The zoom and offset (`View` of zoom.ts) that fills the stage with a panel, centred, within the zoom limits. */
export function panelView(
  rect: Rect,
  content: { w: number; h: number },
  stage: { w: number; h: number },
  minZoom = 1,
  maxZoom = 4,
): { s: number; x: number; y: number } {
  const pw = rect.w * content.w;
  const ph = rect.h * content.h;
  if (pw <= 0 || ph <= 0) return { s: 1, x: 0, y: 0 };
  const s = Math.min(Math.max(Math.min(stage.w / pw, stage.h / ph), minZoom), maxZoom);
  const midX = (rect.x + rect.w / 2) * content.w;
  const midY = (rect.y + rect.h / 2) * content.h;
  return { s, x: stage.w / 2 - midX * s, y: stage.h / 2 - midY * s };
}
