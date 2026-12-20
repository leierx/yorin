/** Browse's device-only source preferences (iOS keeps them in UserDefaults, never synced): pinned sources, the last one used. */
const K = {
  pinned: 'yorin.sources.pinned',
  last: 'yorin.sources.lastUsed',
  showPinned: 'yorin.sources.showPinned',
  showLast: 'yorin.sources.showLastUsed',
  onlySearchPinned: 'yorin.sources.onlySearchPinned',
};

const read = <T>(key: string, fallback: T): T => {
  try {
    const v = localStorage.getItem(key);
    return v === null ? fallback : (JSON.parse(v) as T);
  } catch {
    return fallback;
  }
};
const write = (key: string, v: unknown) => {
  try {
    localStorage.setItem(key, JSON.stringify(v));
  } catch {
    /* private mode */
  }
};

/** A source is identified by the address of its browse page (`/sources/<id>`). */
class SourcePrefs {
  pinned = $state<string[]>([]);
  lastUsed = $state<string | null>(null);
  showPinned = $state(true);
  showLast = $state(true);
  /** Settings › Library › Global search: "Only search pinned sources" (off by default). */
  onlySearchPinned = $state(false);
  #loaded = false;

  load() {
    if (this.#loaded || typeof localStorage === 'undefined') return;
    this.#loaded = true;
    this.pinned = read(K.pinned, []);
    this.lastUsed = read(K.last, null);
    this.showPinned = read(K.showPinned, true);
    this.showLast = read(K.showLast, true);
    this.onlySearchPinned = read(K.onlySearchPinned, false);
  }

  isPinned = (key: string | null) => !!key && this.pinned.includes(key);

  toggle(key: string) {
    this.load();
    this.pinned = this.isPinned(key) ? this.pinned.filter((k) => k !== key) : [...this.pinned, key];
    write(K.pinned, this.pinned);
  }

  use(key: string) {
    this.load();
    if (this.lastUsed === key) return;
    this.lastUsed = key;
    write(K.last, key);
  }

  setOnlySearchPinned(on: boolean) {
    this.onlySearchPinned = on;
    write(K.onlySearchPinned, on);
  }

  setShow(which: 'pinned' | 'last', on: boolean) {
    if (which === 'pinned') {
      this.showPinned = on;
      write(K.showPinned, on);
    } else {
      this.showLast = on;
      write(K.showLast, on);
    }
  }
}

export const sourcePrefs = new SourcePrefs();

/** The sources a global search asks: all of them, or (with the option on) just the pinned ones. */
export function searchableSources<T extends { id: string }>(
  list: T[],
  pinned: string[],
  onlyPinned: boolean,
): T[] {
  if (!onlyPinned) return list;
  const ids = pinned.map((h) => h.replace(/^\/sources\//, ''));
  return list.filter((s) => ids.includes(s.id));
}
