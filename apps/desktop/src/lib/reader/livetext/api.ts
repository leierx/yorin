import { listen } from '@tauri-apps/api/event';
import { commands } from '$lib/ipc/bindings';
import { isTauri } from '$lib/platform';

/** A recognised word or line, as fractions (0 to 1) of the page image. */
export type TextBox = { x: number; y: number; w: number; h: number };
export type TextWord = TextBox & { text: string };
export type TextLine = TextBox & { text: string; words: TextWord[] };
export type LiveTextStatus = { ready: boolean; downloadBytes: number };

/** Live text (iOS: VisionKit): offline OCR in Rust. The models download once, on first use, and stay. */
export interface LiveTextApi {
  status(): Promise<LiveTextStatus>;
  /** Downloads the models; `onProgress` gets 0 to 1. Rejects with the message to show. */
  download(onProgress: (fraction: number) => void): Promise<void>;
  /** The text of a page by its image address. */
  read(src: string): Promise<TextLine[]>;
}

const tauriLiveText: LiveTextApi = {
  status: async () => (await commands.liveTextStatus()) as unknown as LiveTextStatus,
  async download(onProgress) {
    const off = await listen<{ done: number; total: number }>('live-text://progress', (e) =>
      onProgress(e.payload.total > 0 ? e.payload.done / e.payload.total : 0),
    );
    try {
      await commands.liveTextDownload();
    } finally {
      off();
    }
  },
  read: async (src) => (await commands.liveTextRead(src)) as unknown as TextLine[],
};

const wait = (ms: number) => new Promise((r) => setTimeout(r, ms));

/** Browser mock: the models "download" in a moment and every page reads the demo caption the mock pages draw. */
let mockReady = false;
const mockLiveText: LiveTextApi = {
  status: async () => ({ ready: mockReady, downloadBytes: 12_212_656 }),
  async download(onProgress) {
    for (let i = 1; i <= 5; i++) {
      await wait(160);
      onProgress(i / 5);
    }
    mockReady = true;
  },
  async read() {
    await wait(500);
    return MOCK_CAPTION;
  },
};

const word = (text: string, x: number, y: number, w: number, h: number): TextWord => ({ text, x, y, w, h });
/** Where the mock reader pages draw their caption (`pagedSvg` in `../mock.ts`). */
export const MOCK_CAPTION: TextLine[] = [
  {
    text: 'Live text finds words on the page.',
    x: 0.08,
    y: 0.9,
    w: 0.62,
    h: 0.028,
    words: [
      word('Live', 0.08, 0.9, 0.07, 0.028),
      word('text', 0.16, 0.9, 0.07, 0.028),
      word('finds', 0.24, 0.9, 0.09, 0.028),
      word('words', 0.34, 0.9, 0.1, 0.028),
      word('on', 0.45, 0.9, 0.04, 0.028),
      word('the', 0.5, 0.9, 0.06, 0.028),
      word('page.', 0.57, 0.9, 0.13, 0.028),
    ],
  },
  {
    text: 'Select it and copy it with Ctrl or Cmd C.',
    x: 0.08,
    y: 0.935,
    w: 0.7,
    h: 0.028,
    words: [],
  },
];

export const liveTextApi: LiveTextApi = isTauri ? tauriLiveText : mockLiveText;
