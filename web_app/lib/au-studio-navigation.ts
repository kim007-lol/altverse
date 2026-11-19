export type AuSeriesFormat = "classic" | "modern";

export function auSeriesFormat(value: unknown): AuSeriesFormat | null {
  const format = String(value ?? "").trim().toLowerCase();
  return format === "classic" || format === "modern" ? format : null;
}

export function authorStudioPath(
  format: unknown,
  episodeId: number | string,
  seriesId: number | string,
): string | null {
  const normalized = auSeriesFormat(format);
  if (!normalized) return null;
  return `/author/episodes/${episodeId}/${normalized}-studio?seriesId=${seriesId}`;
}

export function supportsQuickPageEditor(format: unknown): boolean {
  return auSeriesFormat(format) === "classic";
}
