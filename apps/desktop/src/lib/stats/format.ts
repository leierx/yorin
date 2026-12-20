/** "3.4 GB", "812 MB", "0 B": decimal units, one decimal from GB up. */
export function formatBytes(bytes: number): string {
  if (!Number.isFinite(bytes) || bytes <= 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  const i = Math.min(Math.floor(Math.log10(bytes) / 3), units.length - 1);
  const v = bytes / 1000 ** i;
  const text = i >= 3 ? v.toFixed(1) : String(Math.round(v));
  return `${text} ${units[i]}`;
}
