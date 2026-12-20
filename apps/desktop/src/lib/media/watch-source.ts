import type { IconName } from '$lib/ds/components/Icon.svelte';
import type { WatchChoice } from './types';

/** What kind of source a "Watching from" choice is, shown as a small badge beside its name (iOS `WatchSourceKind`). */
export type WatchSourceKind = 'aniyomi' | 'cloudstream' | 'stremio' | 'extension';

export const WATCH_SOURCE_KINDS: WatchSourceKind[] = ['aniyomi', 'cloudstream', 'stremio', 'extension'];

const LABELS: Record<WatchSourceKind, string> = {
  aniyomi: 'Aniyomi',
  cloudstream: 'CloudStream',
  stremio: 'Stremio',
  extension: 'Extension',
};

export function kindLabel(kind: WatchSourceKind): string {
  return LABELS[kind];
}

/**
 * The kind of a choice by its key: `addons` is Stremio, `addon:<row key>` a CloudStream extension, `source:<id>` an
 * Aniyomi extension when `isAniyomi` (an Aniyomi-style extension) else an Extension. Anything else has no kind.
 */
export function kindForChoiceKey(key: string, isAniyomi = false): WatchSourceKind | null {
  if (key === 'addons') return 'stremio';
  if (key.startsWith('addon:')) return 'cloudstream';
  if (key.startsWith('source:')) return isAniyomi ? 'aniyomi' : 'extension';
  return null;
}

/**
 * The kind of the provider a stream came from (`source:<id>` / `addon:<key>`). An `addon:` provider is CloudStream
 * only when it is one of the title's CloudStream choices; any other add-on is a Stremio add-on.
 */
export function kindForProvider(providerId: string, choices: WatchChoice[] = []): WatchSourceKind | null {
  if (providerId.startsWith('addon:')) {
    return choices.some((c) => c.key === providerId) ? 'cloudstream' : 'stremio';
  }
  return kindForChoiceKey(providerId);
}

/** The spoken form: "AnimeUnity, CloudStream". */
export function spokenSource(name: string, kind: WatchSourceKind | null): string {
  return kind ? `${name}, ${kindLabel(kind)}` : name;
}

/** The visible one-line form used where a badge can't go (menu rows): "AnimeUnity · CloudStream". */
export function lineSource(name: string, kind: WatchSourceKind | null): string {
  return kind ? `${name} · ${kindLabel(kind)}` : name;
}

/** The generic icon of a kind, shown when a source has no icon of its own (or it fails to load). */
export function fallbackIcon(kind: WatchSourceKind | null): IconName {
  switch (kind) {
    case 'cloudstream':
      return 'cloud';
    case 'stremio':
      return 'layers';
    case 'aniyomi':
      return 'phone';
    default:
      return 'puzzle';
  }
}

/** The icon to draw: the source's own `iconUrl` unless it failed to load (`failed`), else the kind's generic one. */
export function sourceIcon(
  iconUrl: string | null | undefined,
  kind: WatchSourceKind | null,
  failed: string | null = null,
): { url: string } | { icon: IconName } {
  const url = iconUrl?.trim();
  if (url && url !== failed) return { url };
  return { icon: fallbackIcon(kind) };
}

/** A choice of the title, or the provider a stream came from, as "Playing from" shows it. */
export interface WatchSource {
  name: string;
  kind: WatchSourceKind | null;
  iconUrl: string | null;
}

export function sourceOfChoice(c: WatchChoice): WatchSource {
  return { name: c.name, kind: kindForChoiceKey(c.key), iconUrl: c.iconUrl ?? null };
}

/** The source a playing stream actually came from: the title's choice with that key (its icon) or the stream's own. */
export function sourceOfProvider(
  providerId: string,
  providerName: string,
  choices: WatchChoice[] = [],
): WatchSource {
  const c = choices.find((x) => x.key === providerId);
  return {
    name: providerName || c?.name || '',
    kind: kindForProvider(providerId, choices),
    iconUrl: c?.iconUrl ?? null,
  };
}
