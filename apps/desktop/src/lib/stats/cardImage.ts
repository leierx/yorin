import { commands } from '$lib/ipc/bindings';
import { isTauri } from '$lib/platform';

/** What a shareable card shows: a recap or a year in review. */
export type CardSpec = {
  kicker: string;
  title: string;
  headline?: string;
  numbers: { value: string; unit: string; change?: string }[];
  /** Top series: name and "12 ch". */
  list: { name: string; value: string }[];
  /** Per-day (or per-month) heights. */
  bars: number[];
  chips: string[];
  /** Covers of the top series (loaded images, so the canvas stays clean); drawn instead of the list. */
  covers?: CardCover[];
};

export type CardCover = { image: HTMLImageElement | null; label: string };

/** The card's size in points, drawn at 3x: a 1080 x 1350 post, as the iOS `RecapShareCard`. */
export const CARD = { width: 360, height: 450, scale: 3 } as const;

const css = (name: string, fallback: string) =>
  (typeof document !== 'undefined' &&
    getComputedStyle(document.documentElement).getPropertyValue(name).trim()) ||
  fallback;

function roundRect(c: CanvasRenderingContext2D, x: number, y: number, w: number, h: number, r: number) {
  c.beginPath();
  c.roundRect(x, y, w, h, r);
}

function fit(c: CanvasRenderingContext2D, text: string, width: number): string {
  if (c.measureText(text).width <= width) return text;
  let t = text;
  while (t.length > 1 && c.measureText(`${t}…`).width > width) t = t.slice(0, -1);
  return `${t}…`;
}

/** Draws the card on a canvas in the app's accent and returns it. */
export function drawCard(spec: CardSpec): HTMLCanvasElement {
  const canvas = document.createElement('canvas');
  canvas.width = CARD.width * CARD.scale;
  canvas.height = CARD.height * CARD.scale;
  const c = canvas.getContext('2d')!;
  c.scale(CARD.scale, CARD.scale);
  const accent = css('--color-primary', '#6c5ce7');
  const g = c.createLinearGradient(0, 0, CARD.width, CARD.height);
  g.addColorStop(0, accent);
  g.addColorStop(1, '#101018');
  c.fillStyle = g;
  c.fillRect(0, 0, CARD.width, CARD.height);
  // Darken so the white text reads on light accents too.
  const shade = c.createLinearGradient(0, 0, 0, CARD.height);
  shade.addColorStop(0, 'rgba(0,0,0,0.3)');
  shade.addColorStop(1, 'rgba(0,0,0,0.15)');
  c.fillStyle = shade;
  c.fillRect(0, 0, CARD.width, CARD.height);
  c.fillStyle = 'rgba(255,255,255,0.07)';
  c.beginPath();
  c.arc(CARD.width - 20, 10, 130, 0, Math.PI * 2);
  c.fill();

  const font = css('--font-sans', 'system-ui, sans-serif');
  const pad = 22;
  const inner = CARD.width - pad * 2;
  c.fillStyle = '#fff';
  c.textBaseline = 'alphabetic';

  c.globalAlpha = 0.8;
  c.font = `800 11px ${font}`;
  c.fillText(spec.kicker.toUpperCase(), pad, pad + 12);
  c.globalAlpha = 1;
  c.font = `600 15px ${font}`;
  c.fillText(spec.title, pad, pad + 32);
  c.textAlign = 'right';
  c.font = `800 15px ${font}`;
  c.fillText('Yorin', CARD.width - pad, pad + 14);
  c.textAlign = 'left';

  let y = pad + 62;
  if (spec.headline) {
    c.font = `700 19px ${font}`;
    c.fillText(fit(c, spec.headline, inner), pad, y);
    y += 22;
  }
  y += 6;
  const gap = 8;
  const bw = (inner - gap * 2) / 3;
  spec.numbers.slice(0, 3).forEach((n, i) => {
    const x = pad + i * (bw + gap);
    c.fillStyle = 'rgba(255,255,255,0.12)';
    roundRect(c, x, y, bw, 58, 12);
    c.fill();
    c.fillStyle = '#fff';
    c.font = `700 24px ${font}`;
    c.fillText(fit(c, n.value, bw - 20), x + 10, y + 30);
    c.globalAlpha = 0.8;
    c.font = `500 11px ${font}`;
    c.fillText(n.unit, x + 10, y + 47);
    if (n.change) {
      c.font = `700 10px ${font}`;
      c.fillText(n.change, x + 10 + c.measureText(n.unit).width + 5, y + 47);
    }
    c.globalAlpha = 1;
  });
  y += 58 + 24;

  if (spec.covers?.length) {
    // Like iOS: a strip of the top series' covers, the first larger, each with its chapter count.
    let x = pad;
    spec.covers.slice(0, 5).forEach((cover, rank) => {
      const w = rank === 0 ? 64 : 52;
      const h = w * 1.5;
      const top = y - 8 + (64 * 1.5 - h);
      c.save();
      roundRect(c, x, top, w, h, 8);
      c.clip();
      c.fillStyle = 'rgba(255,255,255,0.22)';
      c.fillRect(x, top, w, h);
      if (cover.image) c.drawImage(cover.image, x, top, w, h);
      c.restore();
      c.fillStyle = '#fff';
      c.globalAlpha = 0.8;
      c.font = `600 9px ${font}`;
      c.fillText(cover.label, x, top + h + 12);
      c.globalAlpha = 1;
      x += w + 8;
    });
  } else
    spec.list.slice(0, 5).forEach((row, i) => {
      c.globalAlpha = i === 0 ? 1 : 0.88;
      c.font = `${i === 0 ? 700 : 600} 13px ${font}`;
      c.textAlign = 'left';
      c.fillText(fit(c, `${i + 1}  ${row.name}`, inner - 56), pad, y + i * 21);
      c.textAlign = 'right';
      c.font = `600 11px ${font}`;
      c.globalAlpha = 0.8;
      c.fillText(row.value, CARD.width - pad, y + i * 21);
    });
  c.globalAlpha = 1;
  c.textAlign = 'left';

  // Bars bottom-left, genre chips bottom-right.
  const baseY = CARD.height - pad;
  const barsW = spec.chips.length ? inner - 120 : inner;
  const max = Math.max(1, ...spec.bars);
  const slot = barsW / Math.max(spec.bars.length, 1);
  spec.bars.forEach((v, i) => {
    const h = Math.max(2, (v / max) * 38);
    c.fillStyle = v === 0 ? 'rgba(255,255,255,0.18)' : 'rgba(255,255,255,0.9)';
    roundRect(c, pad + i * slot, baseY - h, Math.max(slot - 1.5, 1), h, 1.5);
    c.fill();
  });
  c.font = `600 10px ${font}`;
  const chips = spec.chips.slice(0, 3);
  chips.forEach((chip, i) => {
    const w = Math.min(c.measureText(chip).width + 14, 112);
    const x = CARD.width - pad - w;
    const cy = baseY - 18 - (chips.length - 1 - i) * 22;
    c.fillStyle = 'rgba(255,255,255,0.16)';
    roundRect(c, x, cy, w, 18, 9);
    c.fill();
    c.fillStyle = '#fff';
    c.fillText(fit(c, chip, w - 12), x + 7, cy + 12.5);
  });
  return canvas;
}

export const cardBlob = (spec: CardSpec): Promise<Blob> =>
  new Promise((resolve, reject) =>
    drawCard(spec).toBlob(
      (b) => (b ? resolve(b) : reject(new Error('The picture could not be made'))),
      'image/png',
    ),
  );

async function base64(blob: Blob): Promise<string> {
  const bytes = new Uint8Array(await blob.arrayBuffer());
  let s = '';
  for (let i = 0; i < bytes.length; i += 0x8000) s += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  return btoa(s);
}

/** Saves the card as a PNG: the save dialog in the app, a download in the browser. Returns where, or null if cancelled. */
export async function saveCard(spec: CardSpec, fileName: string): Promise<string | null> {
  const blob = await cardBlob(spec);
  if (isTauri) {
    const path = await commands.dialogSaveFile('Save recap picture', fileName);
    if (!path) return null;
    await commands.fileWriteBase64(path, await base64(blob));
    return path;
  }
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url;
  a.download = fileName;
  a.click();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
  return fileName;
}

/** Copies the card to the clipboard as an image. */
export async function copyCard(spec: CardSpec): Promise<void> {
  const blob = await cardBlob(spec);
  await navigator.clipboard.write([new ClipboardItem({ 'image/png': blob })]);
}

/** Loads cover pictures (as data URLs from the core) into images a canvas can draw; missing covers stay null. */
export async function loadCovers(
  items: { url: string | null | Promise<string | null>; label: string }[],
): Promise<CardCover[]> {
  return Promise.all(
    items.map(async ({ url: pending, label }) => {
      const url = await Promise.resolve(pending).catch(() => null);
      if (!url) return { image: null, label };
      const image = new Image();
      image.src = url;
      try {
        await image.decode();
        return { image, label };
      } catch {
        return { image: null, label };
      }
    }),
  );
}
