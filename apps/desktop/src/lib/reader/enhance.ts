/**
 * "Enhance" for low-resolution scans, after iOS `PageEnhance`: a page narrower than it is shown (in device
 * pixels) is sharpened a little, more the more it is upscaled. The webview has no Lanczos, so the browser does
 * the upscaling and a small convolution (an SVG filter, see `EnhanceFilters.svelte`) does the sharpening.
 * Pure helpers here; `enhance` is the action that applies them to an `<img>`.
 */

/** Images within this many pixels of the displayed width are left alone (rounding). */
export const ENHANCE_TOLERANCE = 2;
/** Upscaling past this has nothing left to recover. */
export const ENHANCE_MAX_SCALE = 4;
/** The sharpening reaches full strength at this scale. */
export const ENHANCE_FULL_STRENGTH_SCALE = 3;
/** How many strengths the filter set has (1 = barely upscaled … this = full). */
export const ENHANCE_LEVELS = 4;

/** Whether an image `imageWidth` px wide, shown `displayWidth` device px wide, is enhanced: only when narrower. */
export function needsEnhance(imageWidth: number, displayWidth: number): boolean {
  return imageWidth > 0 && Number.isFinite(displayWidth) && imageWidth + ENHANCE_TOLERANCE < displayWidth;
}

/** The upscale factor, 1…4. */
export function enhanceScale(imageWidth: number, displayWidth: number): number {
  return Math.min(Math.max(displayWidth / imageWidth, 1), ENHANCE_MAX_SCALE);
}

/** 0 = leave alone, else 1…ENHANCE_LEVELS; sharpening grows with the upscale. */
export function enhanceLevel(imageWidth: number, displayWidth: number): number {
  if (!needsEnhance(imageWidth, displayWidth)) return 0;
  const scale = enhanceScale(imageWidth, displayWidth);
  const strength = Math.min(Math.max((scale - 1) / (ENHANCE_FULL_STRENGTH_SCALE - 1), 0), 1);
  return Math.max(1, Math.ceil(strength * ENHANCE_LEVELS));
}

/** The kernel weight of a level: the sharpening range of iOS (0.2…0.45) scaled to a 3x3 cross. */
export function enhanceAmount(level: number): number {
  const strength = Math.min(Math.max(level, 1), ENHANCE_LEVELS) / ENHANCE_LEVELS;
  return 0.12 + (0.3 - 0.12) * strength;
}

/** `feConvolveMatrix` kernel text for a level: identity plus `amount` times a Laplacian. */
export function enhanceKernel(level: number): string {
  const a = enhanceAmount(level);
  const centre = (1 + 4 * a).toFixed(3);
  const side = (-a).toFixed(3);
  return `0 ${side} 0 ${side} ${centre} ${side} 0 ${side} 0`;
}

export const enhanceFilterId = (level: number) => `yorin-enhance-${level}`;

export type EnhanceOptions = { enabled: boolean; filter: string };

/** Keeps `style.filter` of an image: the colour filters, plus the sharpening when it is low resolution. */
export function enhance(node: HTMLImageElement, options: EnhanceOptions) {
  let current = options;
  const apply = () => {
    const parts: string[] = [];
    if (current.filter && current.filter !== 'none') parts.push(current.filter);
    if (current.enabled && node.naturalWidth > 0) {
      const level = enhanceLevel(node.naturalWidth, node.clientWidth * (window.devicePixelRatio || 1));
      if (level > 0) parts.push(`url(#${enhanceFilterId(level)})`);
    }
    node.style.filter = parts.join(' ');
  };
  const observer = typeof ResizeObserver === 'undefined' ? null : new ResizeObserver(apply);
  observer?.observe(node);
  node.addEventListener('load', apply);
  apply();
  return {
    update(next: EnhanceOptions) {
      current = next;
      apply();
    },
    destroy() {
      observer?.disconnect();
      node.removeEventListener('load', apply);
    },
  };
}
