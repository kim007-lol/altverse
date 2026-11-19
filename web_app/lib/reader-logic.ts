export interface ModernRenderCheckInput {
  auType?: string | null;
  auScript?: {
    checkpoints?: unknown[];
    scenes?: unknown[];
    nodes?: unknown[];
    flow?: { scenes?: unknown[] } | null;
  } | null;
  phoneConfig?: Record<string, unknown> | null;
  pages?: unknown[] | null;
}

const IGNORED_PHONE_META_KEYS = new Set([
  "has_passcode",
  "passcode_length",
  "passcode",
  "passcode_clue",
  "frame",
  "theme",
  "device",
  "time",
  "battery",
  "carrier",
  "wallpaper",
  "show_status_bar",
  "owner_name",
  "owner_avatar",
]);

function hasNonEmptyConfigValue(val: unknown): boolean {
  if (val === null || val === undefined || val === "" || val === false) {
    return false;
  }
  if (typeof val === "string") return val.trim().length > 0;
  if (typeof val === "number") return Number.isFinite(val);
  if (typeof val === "boolean") return val;
  if (Array.isArray(val)) return val.some(hasNonEmptyConfigValue);
  if (typeof val === "object") {
    return Object.values(val as Record<string, unknown>).some(hasNonEmptyConfigValue);
  }
  return false;
}

function hasSubstantiveModernPhoneData(phoneConfig?: Record<string, unknown> | null): boolean {
  if (!phoneConfig || typeof phoneConfig !== "object") return false;
  return Object.entries(phoneConfig).some(
    ([key, val]) => !IGNORED_PHONE_META_KEYS.has(key) && hasNonEmptyConfigValue(val)
  );
}

/**
 * Determines whether an episode should open ModernPhonePlayer instead of image-page reader.
 * Uploaded visual pages stay readable when no modern script or phone app content exists.
 */
export function shouldRenderModernPlayer({
  auType,
  auScript,
  phoneConfig,
  pages,
}: ModernRenderCheckInput): boolean {
  const normalizedType = String(auType || "").trim().toLowerCase();
  if (normalizedType === "classic") return false;

  const hasScriptContent = Boolean(
    (Array.isArray(auScript?.checkpoints) && auScript.checkpoints.length > 0) ||
      (Array.isArray(auScript?.scenes) && auScript.scenes.length > 0) ||
      (Array.isArray(auScript?.nodes) && auScript.nodes.length > 0) ||
      (Array.isArray(auScript?.flow?.scenes) && auScript.flow.scenes.length > 0)
  );
  const hasPhoneData = hasSubstantiveModernPhoneData(phoneConfig);
  const hasPages = Array.isArray(pages) && pages.length > 0;

  if (hasPages) {
    return normalizedType === "modern" && (hasScriptContent || hasPhoneData);
  }
  return normalizedType === "modern" || hasScriptContent || hasPhoneData;
}

export function readerFormatLabel(auType: unknown, locked = false): string {
  const modern = String(auType ?? "").trim().toLowerCase() === "modern";
  if (modern) return locked ? "AU Modern · Simulasi HP" : "AU Modern · Simulasi HP interaktif";
  return locked ? "AU Classic · Cerita visual" : "AU Classic";
}

export function formatEpisodeNumberSegment(epNum: unknown): string {
  if (epNum === null || epNum === undefined || epNum === "") return "";
  const num = Number(epNum);
  if (Number.isFinite(num) && num > 0) {
    return Number.isInteger(num) ? String(num) : String(num);
  }
  const trimmed = String(epNum).trim();
  return /^\d+(\.\d+)?$/.test(trimmed) ? String(Number(trimmed)) : "";
}

export interface EpisodeLike {
  id?: number | string | null;
  episode_number?: number | string | null;
  title?: string | null;
  series_id?: number | string | null;
  series_slug?: string | null;
  series?: {
    id?: number | string | null;
    slug?: string | null;
  } | null;
}

export interface ContinueReadingItemLike {
  id?: number | string | null;
  series_id?: number | string | null;
  series_slug?: string | null;
  slug?: string | null;
  series?: {
    id?: number | string | null;
    slug?: string | null;
  } | null;
  episode?: EpisodeLike | null;
  last_episode?: EpisodeLike | string | null;
  last_episode_id?: number | string | null;
  last_episode_title?: string | null;
  episode_id?: number | string | null;
  episode_number?: number | string | null;
  progress_percentage?: number | string | null;
}

/**
 * Matches the current episode inside the full episode list without colliding DB id vs episode_number.
 */
export function findEpisodeIndex(
  episodes: EpisodeLike[],
  episodeParam: string | number,
  currentEpisodeId = 0
): number {
  if (!Array.isArray(episodes) || episodes.length === 0) return -1;

  const resolvedId = Number(currentEpisodeId);
  if (Number.isFinite(resolvedId) && resolvedId > 0) {
    const byId = episodes.findIndex((e) => Number(e?.id) === resolvedId);
    if (byId >= 0) return byId;
  }

  const paramNum = Number(episodeParam);
  if (Number.isFinite(paramNum)) {
    const byNum = episodes.findIndex((e) => Number(e?.episode_number) === paramNum);
    if (byNum >= 0) return byNum;
  }

  const paramStr = String(episodeParam ?? "").trim();
  return episodes.findIndex(
    (e) =>
      String(e?.episode_number ?? "") === paramStr ||
      String(e?.id ?? "") === paramStr
  );
}

export function buildEpisodeReadHref({
  seriesId,
  seriesSlug,
  episodeNumber,
  episodeId,
}: {
  seriesId?: string | number | null;
  seriesSlug?: string | null;
  episodeNumber?: string | number | null;
  episodeId?: string | number | null;
}): string {
  const seriesSegment = String(seriesSlug || seriesId || "").trim();
  if (!seriesSegment) return "/";

  const numSegment = formatEpisodeNumberSegment(episodeNumber);
  if (numSegment) {
    return `/series/${encodeURIComponent(seriesSegment)}/${encodeURIComponent(numSegment)}`;
  }

  const fallbackEpId = Number(episodeId);
  const safeEpSegment =
    Number.isFinite(fallbackEpId) && fallbackEpId > 0 ? String(fallbackEpId) : "1";
  return `/read/${encodeURIComponent(String(seriesId || seriesSegment))}/${encodeURIComponent(safeEpSegment)}`;
}

export function extractContinueReadingTarget(item: ContinueReadingItemLike): {
  href: string;
  label: string;
  progress: number;
} {
  const rawLastEp = item?.last_episode ?? item?.episode ?? null;
  const epObj = rawLastEp && typeof rawLastEp === "object" ? rawLastEp : null;
  const episodeNumber =
    item?.episode_number ?? epObj?.episode_number ?? null;
  const episodeId =
    item?.last_episode_id ?? epObj?.id ?? item?.episode_id ?? null;

  const href = buildEpisodeReadHref({
    seriesId: item?.series_id ?? item?.series?.id ?? item?.id,
    seriesSlug: item?.series_slug ?? item?.series?.slug ?? item?.slug,
    episodeNumber,
    episodeId,
  });

  const numSegment = formatEpisodeNumberSegment(episodeNumber);
  const label =
    (epObj?.title && String(epObj.title)) ||
    (typeof rawLastEp === "string" && rawLastEp.trim()) ||
    item?.last_episode_title ||
    (numSegment ? `Episode ${numSegment}` : "Lanjut Membaca");

  const rawProgress = Number(item?.progress_percentage ?? 0);
  const progress = Number.isFinite(rawProgress) && rawProgress > 0
    ? Math.min(100, Math.max(8, rawProgress))
    : 45;

  return { href, label, progress };
}
