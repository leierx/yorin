/** A tracker status badge's icon and tint, as iOS `TrackStatusBadge` (0 plan to read … 4 completed). */
export const trackBadge: Record<
  number,
  { icon: string; tone: 'neutral' | 'info' | 'success' | 'warning' | 'danger' }
> = {
  0: { icon: 'bookmark', tone: 'info' },
  1: { icon: 'book', tone: 'success' },
  2: { icon: 'pause', tone: 'warning' },
  3: { icon: 'close', tone: 'danger' },
  4: { icon: 'check', tone: 'success' },
};
