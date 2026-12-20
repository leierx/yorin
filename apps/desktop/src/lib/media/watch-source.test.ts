import { describe, expect, it } from 'vitest';
import {
  WATCH_SOURCE_KINDS,
  fallbackIcon,
  kindForChoiceKey,
  kindForProvider,
  kindLabel,
  lineSource,
  sourceIcon,
  sourceOfChoice,
  sourceOfProvider,
  spokenSource,
} from './watch-source';

describe('watch source kind', () => {
  it('maps every choice key', () => {
    expect(kindForChoiceKey('addons')).toBe('stremio');
    expect(kindForChoiceKey('addon:abc')).toBe('cloudstream');
    expect(kindForChoiceKey('source:7', true)).toBe('aniyomi');
    expect(kindForChoiceKey('source:7')).toBe('extension');
    expect(kindForChoiceKey('other')).toBeNull();
  });

  it('has short distinct labels', () => {
    const labels = WATCH_SOURCE_KINDS.map(kindLabel);
    expect(labels).toEqual(['Aniyomi', 'CloudStream', 'Stremio', 'Extension']);
    expect(new Set(labels).size).toBe(labels.length);
  });

  it('speaks the kind after the name', () => {
    expect(spokenSource('AnimeUnity', 'cloudstream')).toBe('AnimeUnity, CloudStream');
    expect(spokenSource('All sources', null)).toBe('All sources');
    expect(lineSource('AnimeUnity', 'cloudstream')).toBe('AnimeUnity · CloudStream');
  });

  it('tells a CloudStream provider from a Stremio add-on by the title choices', () => {
    const choices = [{ key: 'addon:cs', name: 'AnimeUnity', iconUrl: null }];
    expect(kindForProvider('addon:cs', choices)).toBe('cloudstream');
    expect(kindForProvider('addon:other', choices)).toBe('stremio');
    expect(kindForProvider('source:3', choices)).toBe('extension');
  });
});

describe('watch source icon', () => {
  it('uses the own icon, else the kind icon', () => {
    expect(sourceIcon('https://x.test/i.png', 'cloudstream')).toEqual({ url: 'https://x.test/i.png' });
    expect(sourceIcon(null, 'cloudstream')).toEqual({ icon: 'cloud' });
    expect(sourceIcon('  ', 'stremio')).toEqual({ icon: 'layers' });
    expect(sourceIcon('https://x.test/i.png', 'extension', 'https://x.test/i.png')).toEqual({
      icon: 'puzzle',
    });
    expect(fallbackIcon(null)).toBe('puzzle');
  });

  it('describes a choice and a playing provider', () => {
    const choice = { key: 'addon:cs', name: 'AnimeUnity', iconUrl: 'https://x.test/a.png' };
    const choices = [choice];
    expect(sourceOfChoice(choice)).toEqual({
      name: 'AnimeUnity',
      kind: 'cloudstream',
      iconUrl: 'https://x.test/a.png',
    });
    expect(sourceOfProvider('addon:cs', 'AnimeUnity', choices)).toEqual({
      name: 'AnimeUnity',
      kind: 'cloudstream',
      iconUrl: 'https://x.test/a.png',
    });
    expect(sourceOfProvider('addon:x', 'Torrentio', choices)).toEqual({
      name: 'Torrentio',
      kind: 'stremio',
      iconUrl: null,
    });
  });
});
