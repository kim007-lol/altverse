import type { ClassicAspectRatio } from "./classic-render-engine.ts";

export type ClassicExportPresetId = "instagram" | "x" | "tiktok";

export interface ClassicExportPreset {
  id: ClassicExportPresetId;
  labelId: string;
  labelEn: string;
  shortLabel: string;
  aspectRatio: ClassicAspectRatio;
  width: number;
  height: number;
  maxSlidesPerCarousel?: number;
  chunkPerPost?: number;
  chunkPerThread?: number;
  guidanceId: string;
  guidanceEn: string;
}

export const CLASSIC_EXPORT_PRESETS: Record<
  ClassicExportPresetId,
  ClassicExportPreset
> = {
  instagram: {
    id: "instagram",
    labelId: "Instagram (4:5 · 1080x1350)",
    labelEn: "Instagram (4:5 · 1080x1350)",
    shortLabel: "Instagram 4:5",
    aspectRatio: "4:5",
    width: 1080,
    height: 1350,
    maxSlidesPerCarousel: 20,
    guidanceId: "Maks 20 slide per carousel IG. Ideal untuk feed portrait 4:5.",
    guidanceEn: "Up to 20 slides per IG carousel. Ideal for 4:5 portrait feeds.",
  },
  x: {
    id: "x",
    labelId: "X / Twitter (4/post · 20/thread)",
    labelEn: "X / Twitter (4/post · 20/thread)",
    shortLabel: "X / Twitter",
    aspectRatio: "4:5",
    width: 1080,
    height: 1350,
    chunkPerPost: 4,
    chunkPerThread: 20,
    guidanceId: "Otomatis dibagi 4 gambar per post dan maks 20 gambar per thread.",
    guidanceEn: "Automatically grouped into 4 images per post and up to 20 per thread.",
  },
  tiktok: {
    id: "tiktok",
    labelId: "TikTok (9:16 · 1080x1920)",
    labelEn: "TikTok (9:16 · 1080x1920)",
    shortLabel: "TikTok 9:16",
    aspectRatio: "9:16",
    width: 1080,
    height: 1920,
    maxSlidesPerCarousel: 35,
    guidanceId: "Rasio vertikal penuh 9:16 (1080x1920) siap untuk TikTok Photo Mode.",
    guidanceEn: "Full vertical 9:16 (1080x1920) ready for TikTok Photo Mode.",
  },
};

export interface EpisodePromoCopyInput {
  seriesTitle: string;
  episodeNumber?: number | string;
  episodeTitle?: string;
  synopsis?: string;
  url?: string;
  locale?: "id" | "en";
}

function cleanPromoText(raw?: string | number | null): string {
  if (raw === null || raw === undefined) return "";
  return String(raw)
    .replace(/\u2014/g, "-")
    .replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]/g, "")
    .trim();
}

export function buildEpisodePromoCopy(input: EpisodePromoCopyInput): string {
  const isId = input.locale !== "en";
  const series = cleanPromoText(input.seriesTitle) || "AU Classic";
  const epNumStr = cleanPromoText(input.episodeNumber);
  const epTitle = cleanPromoText(input.episodeTitle);
  const synopsis = cleanPromoText(input.synopsis);
  const url = cleanPromoText(input.url);

  const epLabel = epNumStr
    ? isId
      ? `Part ${epNumStr}`
      : `Episode ${epNumStr}`
    : "";

  const headlineParts = [series];
  if (epLabel && epTitle) {
    headlineParts.push(`${epLabel}: ${epTitle}`);
  } else if (epTitle) {
    headlineParts.push(epTitle);
  } else if (epLabel) {
    headlineParts.push(epLabel);
  }

  const lines: string[] = [headlineParts.join(" - ")];
  if (synopsis) {
    lines.push("", synopsis);
  }
  if (url) {
    lines.push(
      "",
      isId ? `Baca selengkapnya: ${url}` : `Read full episode: ${url}`,
    );
  }
  return lines.join("\n");
}

export interface ClassicExportFilenameInput {
  slideIndex: number;
  episodeNumber?: number | string;
  episodeTitle?: string;
  seriesTitle?: string;
  ext?: string;
}

function sanitizeFilenameSegment(raw?: string | number | null, maxLen = 48): string {
  if (raw === null || raw === undefined) return "";
  return String(raw)
    .replace(/\u2014/g, "-")
    .replace(/[<>:"/\\|?*]/g, " ")
    .replace(/[\u0000-\u001F\u007F]/g, "")
    .replace(/\s+/g, " ")
    .replace(/^[.\s]+|[.\s]+$/g, "")
    .slice(0, maxLen)
    .trim();
}

export function buildClassicExportFilename(
  input: ClassicExportFilenameInput,
): string {
  const safeSlideNum = Math.max(1, Math.floor(Number(input.slideIndex) || 1));
  const padded = String(safeSlideNum).padStart(2, "0");
  const safeExt =
    String(input.ext || "png")
      .toLowerCase()
      .replace(/[^a-z0-9]/g, "") || "png";

  const epTitle = sanitizeFilenameSegment(input.episodeTitle, 44);
  const epNumRaw = sanitizeFilenameSegment(input.episodeNumber, 12);
  const partSegment = epNumRaw ? `Part ${epNumRaw}` : "";
  const series = sanitizeFilenameSegment(input.seriesTitle, 44);

  const segments = [padded];
  if (epTitle) segments.push(epTitle);
  if (partSegment) segments.push(partSegment);
  if (series) segments.push(series);

  let base = segments.join(" - ");
  if (base.length > 140) {
    base = base.slice(0, 140).replace(/[\s.-]+$/g, "");
  }
  return `${base || padded}.${safeExt}`;
}

export function chunkSlidesForPlatform<T>(
  items: T[],
  presetId: ClassicExportPresetId,
): { threads: T[][][]; posts: T[][] } {
  if (presetId === "x") {
    const perPost = CLASSIC_EXPORT_PRESETS.x.chunkPerPost ?? 4;
    const perThread = CLASSIC_EXPORT_PRESETS.x.chunkPerThread ?? 20;
    const posts: T[][] = [];
    for (let i = 0; i < items.length; i += perPost) {
      posts.push(items.slice(i, i + perPost));
    }
    const postsPerThread = Math.max(1, Math.floor(perThread / perPost));
    const threads: T[][][] = [];
    for (let i = 0; i < posts.length; i += postsPerThread) {
      threads.push(posts.slice(i, i + postsPerThread));
    }
    return { threads, posts };
  }

  const maxPerCarousel =
    CLASSIC_EXPORT_PRESETS[presetId].maxSlidesPerCarousel ?? 20;
  const posts: T[][] = [];
  for (let i = 0; i < items.length; i += maxPerCarousel) {
    posts.push(items.slice(i, i + maxPerCarousel));
  }
  return { threads: posts.length > 0 ? [posts] : [], posts };
}
