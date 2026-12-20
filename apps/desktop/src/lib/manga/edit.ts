import type { MangaSourceInfo } from '$lib/api/types';

/** What the edit sheet holds, as typed. */
export type EditFields = {
  title: string;
  author: string;
  artist: string;
  description: string;
  genres: string[];
  status: number;
};

/** The genres in a typed string (comma-separated), trimmed, without blanks. */
export function parseGenres(text: string): string[] {
  return text
    .split(',')
    .map((g) => g.trim())
    .filter(Boolean);
}

/** A genre starts with a capital, as J2K's dialog does. */
export function capitalizeGenre(g: string): string {
  return g.charAt(0).toUpperCase() + g.slice(1);
}

/** Whether any field differs from what the source says (blank fields mean "as the source", so they don't count). */
export function differs(f: EditFields, s: MangaSourceInfo): boolean {
  const text = (v: string, orig: string | null) => {
    const t = v.trim();
    return t !== '' && t !== (orig ?? '');
  };
  const tags = f.genres.map((g) => g.trim()).filter(Boolean);
  return (
    text(f.title, s.title) ||
    text(f.author, s.author) ||
    text(f.artist, s.artist) ||
    text(f.description, s.description) ||
    (tags.length > 0 && tags.join('\n') !== s.genres.join('\n')) ||
    f.status !== s.status
  );
}
