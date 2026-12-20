import { describe, expect, it } from 'vitest';
import {
  arranged,
  layoutDefaults,
  layoutFor,
  merged,
  otherTitle,
  pinned,
  resetLayout,
  sanitizeLayout,
  sanitizeTitlePages,
  shownButtons,
  titlePageDefaults,
  visibleMenu,
  withLayout,
  withSame,
  type TitleAction,
} from './layout';

describe('title page layouts', () => {
  it('defaults follow iOS', () => {
    expect(layoutDefaults('manga').barButtons).toEqual(['library', 'tracking', 'webView']);
    expect(layoutDefaults('movies').barButtons).toEqual(['library', 'tracking', 'trailer', 'webView']);
    expect(layoutDefaults('books').topShare).toBe(true);
  });

  it('the bar shows what applies, without Share at the top right, up to the style maximum', () => {
    const l = {
      ...layoutDefaults('manga'),
      barButtons: ['library', 'share', 'trailer', 'tracking', 'webView', 'edit'] as TitleAction[],
    };
    const available = new Set<TitleAction>(['library', 'share', 'tracking', 'webView', 'edit']);
    expect(shownButtons(l, available)).toEqual(['library', 'tracking', 'webView', 'edit']);
    expect(shownButtons({ ...l, topShare: false }, available)).toEqual([
      'library',
      'share',
      'tracking',
      'webView',
      'edit',
    ]);
    expect(shownButtons({ ...l, topShare: false, barStyle: 'tiles' }, available)).toHaveLength(4);
  });

  it('pins actions that are not in the bar, never Share at the top right', () => {
    expect(pinned(['library', 'tracking'], true)).toEqual([
      'webView',
      'trailer',
      'download',
      'selectChapters',
      'edit',
    ]);
    expect(pinned(['library'], false)).toContain('share');
  });

  it('arranges and hides the menu', () => {
    const l = { ...layoutDefaults('manga'), menuOrder: ['migrate', 'gone'], menuHidden: ['recommend'] };
    const defaults = ['selectChapters', 'edit', 'migrate', 'recommend', 'markAllRead'];
    expect(arranged(l, defaults)).toEqual(['migrate', 'selectChapters', 'edit', 'recommend', 'markAllRead']);
    expect(visibleMenu(l, defaults)).toEqual(['migrate', 'markAllRead']);
  });

  it('merges a reorder of the shown ones into the full list', () => {
    expect(merged(['a', 'b', 'c', 'd'], ['a', 'c'], ['c', 'a'])).toEqual(['c', 'b', 'a', 'd']);
  });

  it('shows another title only when it differs', () => {
    expect(otherTitle('Shingeki', 'Attack on Titan', true)).toBe('Attack on Titan');
    expect(otherTitle('Café', ' cafe ', true)).toBeNull();
    expect(otherTitle('A', 'B', false)).toBeNull();
    expect(otherTitle('A', null, true)).toBeNull();
  });

  it('reads leniently', () => {
    const l = sanitizeLayout(
      { barStyle: 'neon', barButtons: ['library', 'hologram', 'edit', 'edit'], topShare: 3 },
      'manga',
    );
    expect(l.barStyle).toBe('connected');
    expect(l.barButtons).toEqual(['library', 'edit']);
    expect(l.topShare).toBe(true);
    expect(sanitizeTitlePages(null)).toEqual(titlePageDefaults);
  });

  it('same for every type shares one layout and keeps the edits when it goes off', () => {
    let p = withSame(titlePageDefaults, 'anime', true);
    expect(layoutFor(p, 'books')).toEqual(layoutDefaults('anime'));
    p = withLayout(p, 'books', { ...layoutDefaults('books'), iconColor: 'white' });
    expect(layoutFor(p, 'manga').iconColor).toBe('white');
    p = withSame(p, 'manga', false);
    expect(p.manga.iconColor).toBe('white');
    expect(resetLayout(p, 'manga').manga).toEqual(layoutDefaults('manga'));
  });
});
