export interface CarouselSlidePage {
  id: number | string;
  page_number?: number;
  image_path: string;
  panel_id?: number | null;
  panel_uid?: string | null;
  width?: number;
  height?: number;
  mime_type?: string | null;
}

export interface QualifiedReadCheckInput {
  dwellMs: number;
  slidesViewed: number;
  reachedEnd: boolean;
}

export interface ClassicMasterlistPart {
  episode_id: number;
  episode_number: number;
  title: string;
  status: string;
  coin_price: number;
  published_at?: string | null;
  slide_count: number;
  teaser_image?: string;
  first_panel_uid?: string;
}

export interface ClassicMasterlistCast {
  id: number;
  name: string;
  handle: string;
  avatar_path: string;
  badge?: string;
  bio?: string;
  sort_order: number;
}

export interface ClassicMasterlistPayload {
  series_id: number;
  title: string;
  slug: string;
  au_type: string;
  parts: ClassicMasterlistPart[];
  cast: ClassicMasterlistCast[];
}

export function clampSlideIndex(index: number, total: number): number {
  if (!Number.isFinite(total) || total <= 0) return 0;
  if (!Number.isFinite(index)) return 0;
  return Math.max(0, Math.min(Math.trunc(index), total - 1));
}

export function resolvePanelJumpIndex(
  pages: CarouselSlidePage[],
  panelUid?: string | null,
  savedPageNumber?: number | null
): number {
  if (!Array.isArray(pages) || pages.length === 0) return 0;
  const targetUid = typeof panelUid === "string" ? panelUid.trim() : "";
  if (targetUid) {
    const idx = pages.findIndex((p) => String(p.panel_uid || "") === targetUid);
    if (idx >= 0) return idx;
  }
  if (typeof savedPageNumber === "number" && Number.isFinite(savedPageNumber) && savedPageNumber >= 1) {
    return clampSlideIndex(savedPageNumber - 1, pages.length);
  }
  return 0;
}

export function computePreloadSlideIndices(currentIndex: number, total: number): number[] {
  if (!Number.isFinite(total) || total <= 0) return [];
  const center = clampSlideIndex(currentIndex, total);
  const out: number[] = [];
  for (let i = center - 1; i <= center + 1; i += 1) {
    if (i >= 0 && i < total) {
      out.push(i);
    }
  }
  return out;
}

export function isQualifiedCarouselRead(input: QualifiedReadCheckInput): boolean {
  if (input.reachedEnd) return true;
  return input.dwellMs >= 5000 && input.slidesViewed >= 3;
}

export function sanitizeCommentBody(raw: string): string {
  if (typeof raw !== "string") return "";
  let cleaned = raw
    .replace(/<\s*(script|style)[^>]*>[\s\S]*?<\s*\/\s*(script|style)\s*>/gi, " ")
    .replace(/<[^>]*>/g, "");
  // Strip ASCII control chars except newline
  cleaned = cleaned.replace(/[\u0000-\u0009\u000B-\u001F\u007F]/g, " ");
  cleaned = cleaned.replace(/[ \t]{2,}/g, " ").replace(/\n{3,}/g, "\n\n").trim();
  if (cleaned.length > 1000) {
    cleaned = cleaned.slice(0, 1000).trim();
  }
  return cleaned;
}

export function buildPanelSharePath(
  seriesIdentifier: string | number,
  episodeIdentifier: string | number,
  panelUid?: string | null
): string {
  const s = encodeURIComponent(String(seriesIdentifier));
  const e = encodeURIComponent(String(episodeIdentifier));
  const uid = typeof panelUid === "string" ? panelUid.trim() : "";
  if (!uid) {
    return `/series/${s}/${e}`;
  }
  return `/series/${s}/${e}?panel=${encodeURIComponent(uid)}`;
}
