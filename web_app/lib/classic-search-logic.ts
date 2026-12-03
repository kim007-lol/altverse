import {
  CLASSIC_DEFAULT_WATERMARK,
  clampWatermarkText,
  getClassicCanvasDimensions,
  isBannedClassicSkin,
  type ClassicAspectRatio,
} from "./classic-render-engine.ts";
import {
  makeClassicUid,
  STATUS_BAR_PRESETS,
  type ClassicPanelDocJson,
  type ClassicPanelRecord,
} from "./classic-studio-logic.ts";

export type ClassicSearchSkinId = "google_search";
export type ClassicGoogleSearchTab = "all" | "images" | "news" | "videos";

export const CLASSIC_SEARCH_LIMITS = {
  maxSuggestions: 8,
  maxSearchResults: 8,
} as const;

export interface ClassicSearchSkinMeta {
  id: ClassicSearchSkinId;
  mode: "search";
  label: string;
  defaultAspectRatio: ClassicAspectRatio;
}

export const CLASSIC_SEARCH_SKINS: readonly ClassicSearchSkinMeta[] = [
  {
    id: "google_search",
    mode: "search",
    label: "Pencarian Google",
    defaultAspectRatio: "4:5",
  },
] as const;

export function normalizeSearchSkin(
  raw?: string | null,
): ClassicSearchSkinId {
  if (!raw || typeof raw !== "string" || isBannedClassicSkin(raw)) {
    return "google_search";
  }
  return "google_search";
}

function sanitizeSearchText(raw: unknown, maxLen: number): string {
  if (typeof raw !== "string" && typeof raw !== "number") return "";
  const cleaned = String(raw)
    .replace(/<script[\s\S]*?>[\s\S]*?<\/script>/gi, "")
    .replace(/<style[\s\S]*?>[\s\S]*?<\/style>/gi, "")
    .replace(/<[^>]+>/g, "")
    .replace(/\u2014/g, "-")
    .replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]/g, "")
    .trim();
  return cleaned.length > maxLen ? cleaned.slice(0, maxLen) : cleaned;
}

export interface ClassicSearchResultItem {
  id: string;
  siteName: string;
  displayUrl: string;
  title: string;
  snippet: string;
  dateText?: string;
}

export interface ClassicGoogleSearchDoc {
  query: string;
  activeTab: ClassicGoogleSearchTab;
  showSuggestions: boolean;
  suggestions: string[];
  searchResults: ClassicSearchResultItem[];
}

export function normalizeGoogleSearchTab(raw: unknown): ClassicGoogleSearchTab {
  const s = typeof raw === "string" ? raw.trim().toLowerCase() : "";
  if (s === "images" || s === "news" || s === "videos") return s;
  return "all";
}

export function extractGoogleSearchDoc(
  docJson: Record<string, any> | undefined,
): ClassicGoogleSearchDoc {
  const d = docJson || {};
  const suggestions: string[] = Array.isArray(d.suggestions)
    ? d.suggestions
        .slice(0, CLASSIC_SEARCH_LIMITS.maxSuggestions)
        .map((s: unknown) => sanitizeSearchText(s, 120))
        .filter(Boolean)
    : [];

  const searchResults: ClassicSearchResultItem[] = Array.isArray(
    d.searchResults,
  )
    ? d.searchResults
        .slice(0, CLASSIC_SEARCH_LIMITS.maxSearchResults)
        .filter((item: unknown): item is Record<string, any> =>
          Boolean(item && typeof item === "object"),
        )
        .map((item, idx) => ({
          id: sanitizeSearchText(item.id || `sr_${idx + 1}`, 40),
          siteName:
            sanitizeSearchText(item.siteName ?? "Berita Fiksi", 60) ||
            "Berita Fiksi",
          displayUrl:
            sanitizeSearchText(item.displayUrl ?? "berita-fiksi.id", 120) ||
            "berita-fiksi.id",
          title:
            sanitizeSearchText(item.title ?? "Hasil Pencarian", 140) ||
            "Hasil Pencarian",
          snippet: sanitizeSearchText(item.snippet ?? "", 320),
          dateText: sanitizeSearchText(item.dateText, 32) || undefined,
        }))
    : [];

  return {
    query: sanitizeSearchText(
      d.query ?? "cara melupakan mantan satu divisi",
      140,
    ),
    activeTab: normalizeGoogleSearchTab(d.activeTab),
    showSuggestions: Boolean(d.showSuggestions),
    suggestions,
    searchResults,
  };
}

export function createStarterSearchPanel(
  aspectRatio: ClassicAspectRatio = "4:5",
  watermarkText: string = CLASSIC_DEFAULT_WATERMARK,
  theme: "light" | "dark" = "light",
): ClassicPanelRecord {
  const ratio = getClassicCanvasDimensions(aspectRatio).ratio;
  const docJson: ClassicPanelDocJson = {
    statusBar: { ...STATUS_BAR_PRESETS.malam_2115 },
    watermarkText: clampWatermarkText(watermarkText),
    showWatermark: true,
    query: "cara melupakan orang yang tiap hari ketemu di kantor",
    activeTab: "all",
    showSuggestions: false,
    suggestions: [
      "cara melupakan orang yang tiap hari ketemu di kantor",
      "cara melupakan orang yang gak pernah jadi milik kita",
      "kenapa mantan makin cakep pas udah putus",
      "tanda orang masih sayang tapi gengsi",
    ],
    searchResults: [
      {
        id: makeClassicUid("sr"),
        siteName: "Jurnal Psikologi Pop",
        displayUrl: "psikologipop.id > artikel > relasi",
        title: "5 Cara Tetap Profesional Saat Satu Tim dengan Masa Lalu",
        snippet:
          "Menjaga jarak emosional bukan berarti menghindar total. Mulai dari membatasi obrolan di luar jam kerja dan fokus pada target harian.",
        dateText: "2 hari lalu",
      },
      {
        id: makeClassicUid("sr"),
        siteName: "Ruang Cerita Urban",
        displayUrl: "ruangcerita.id > forum > kantor",
        title: "Cerita Warganet: Bertahan Kerja Satu Divisi Bareng Mantan",
        snippet:
          "Bagian paling berat bukan saat rapat pagi, melainkan ketika tiba-tiba kebagian lembur di ruangan yang sama.",
        dateText: "1 minggu lalu",
      },
      {
        id: makeClassicUid("sr"),
        siteName: "Kopi & Pikiran",
        displayUrl: "kopipikiran.id > esai",
        title: "Kenapa Rasa Penasaran Lebih Susah Hilang daripada Rasa Suka?",
        snippet:
          "Otak manusia cenderung mengingat cerita yang belum sempat selesai dibanding yang sudah punya penutup jelas.",
      },
    ],
  };

  return {
    client_uid: makeClassicUid("search"),
    sort_order: 1,
    mode: "search",
    skin: "google_search",
    theme,
    aspect_ratio: ratio,
    needs_rerender: true,
    doc_json: docJson,
  };
}
