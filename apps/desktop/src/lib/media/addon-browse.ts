import type { MediaMode } from './api';
import type { AddonShelf, MediaCard, StremioAddon } from './types';

/**
 * An add-on opened as a source: which add-ons are tiles under a Browse mode (the CloudStream rule of
 * `cloudstream-anime`), and how a shelf pages.
 */

/** Whether an add-on can be opened as a source: enabled, set up, and it lists catalogs. */
export function browsable(a: StremioAddon): boolean {
  return a.enabled && !a.needsSetup && a.resources.includes('catalog');
}

/**
 * The add-ons that list under a mode. A CloudStream extension follows its types (anime-only: Anime; movie/TV only:
 * Movies & TV; mixed: both). Any other add-on lists under Movies & TV, except the built-in ones (Discover has them).
 */
export function addonsFor(addons: StremioAddon[], mode: MediaMode): StremioAddon[] {
  return addons.filter((a) => {
    if (!browsable(a)) return false;
    if (a.cloudStream) return mode === 'anime' ? a.cloudStream.anime : a.cloudStream.moviesTV;
    return mode === 'movies' && !a.builtIn;
  });
}

export function addonHref(key: string): string {
  return `/addon/${encodeURIComponent(key)}`;
}

/** The next `skip` to ask a shelf for: what it holds so far; null when it doesn't page or the last page was empty. */
export function nextSkip(
  shelf: Pick<AddonShelf, 'pages'>,
  loaded: number,
  lastPage: number | null,
): number | null {
  if (!shelf.pages || loaded === 0 || lastPage === 0) return null;
  return loaded;
}

/** `items` followed by the new cards of `page` (a title the shelf already holds is not repeated). */
export function appendPage(items: MediaCard[], page: MediaCard[]): MediaCard[] {
  const seen = new Set(items.map((c) => c.url));
  return [...items, ...page.filter((c) => !seen.has(c.url))];
}

/** Search results from several catalogs of one add-on, one card per title. */
export function mergeResults(lists: MediaCard[][]): MediaCard[] {
  return lists.reduce<MediaCard[]>((all, l) => appendPage(all, l), []);
}
