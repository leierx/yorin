/** How long one source gets in the global search before it is marked failed and stops blocking (same as iOS). */
export const SOURCE_TIMEOUT_MS = 25_000;

export class SourceTimeout extends Error {
  constructor() {
    super('Timed out');
    this.name = 'SourceTimeout';
  }
}

/** `p`, or a rejection with `SourceTimeout` after `ms` (the late answer is ignored). */
export function withTimeout<T>(p: Promise<T>, ms: number = SOURCE_TIMEOUT_MS): Promise<T> {
  return new Promise<T>((resolve, reject) => {
    const t = setTimeout(() => reject(new SourceTimeout()), ms);
    p.then(
      (v) => {
        clearTimeout(t);
        resolve(v);
      },
      (e) => {
        clearTimeout(t);
        reject(e);
      },
    );
  });
}
