import type { LibraryEntry } from '$lib/api/types';

/**
 * Titles compared the way a reader would: case, accents, width, punctuation and spacing don't matter, so
 * "Kaguya-sama: Love Is War" and "kaguya sama love is war" are the same series (iOS `TitleNormalizer`).
 */
export function normalizeTitle(title: string): string {
  // NFKD folds width and splits accents off; letters and digits of any script survive, the rest is dropped so
  // "Re:Zero" and "Re Zero" meet.
  return title
    .normalize('NFKD')
    .toLowerCase()
    .replace(/\p{M}+/gu, '')
    .replace(/[^\p{L}\p{N}]+/gu, '');
}

/**
 * J2K's duplicate check when adding to the library, widened to normalised titles and every source: library entries
 * that are probably the same series as `manga`. Entries on other sources come first.
 */
export function findDuplicates(
  manga: { id: number; sourceId: string; title: string },
  library: LibraryEntry[],
): LibraryEntry[] {
  const wanted = normalizeTitle(manga.title);
  if (!wanted) return [];
  const matches = library.filter((e) => e.id !== manga.id && normalizeTitle(e.title) === wanted);
  return [
    ...matches.filter((e) => e.sourceId !== manga.sourceId),
    ...matches.filter((e) => e.sourceId === manga.sourceId),
  ];
}
