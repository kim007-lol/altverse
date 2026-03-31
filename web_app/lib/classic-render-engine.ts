export const CLASSIC_FORMAT_VERSION = 2;
export const CLASSIC_LOGICAL_WIDTH = 540;
export const CLASSIC_PIXEL_RATIO = 2.0;
export const CLASSIC_OUTPUT_WIDTH = 1080;
export const CLASSIC_SAFE_INSET = 30;
export const CLASSIC_FONT_FAMILY = "Inter";
export const CLASSIC_DEFAULT_WATERMARK = "Altverse · Cerita Fiksi";
export const CLASSIC_MAX_WATERMARK_LEN = 48;
export const CLASSIC_MAX_SLIDE_BYTES = 2 * 1024 * 1024;
export const CLASSIC_TARGET_SLIDE_BYTES = 350 * 1024;

export type ClassicAspectRatio = "4:5" | "1:1" | "3:4" | "9:16";

export interface ClassicCanvasDimension {
  ratio: ClassicAspectRatio;
  outputWidth: number;
  outputHeight: number;
  logicalWidth: number;
  logicalHeight: number;
  label: string;
}

export const CLASSIC_ASPECT_RATIOS: Record<ClassicAspectRatio, ClassicCanvasDimension> = {
  "4:5": {
    ratio: "4:5",
    outputWidth: 1080,
    outputHeight: 1350,
    logicalWidth: 540,
    logicalHeight: 675,
    label: "4:5 Portrait (IG Carousel)",
  },
  "1:1": {
    ratio: "1:1",
    outputWidth: 1080,
    outputHeight: 1080,
    logicalWidth: 540,
    logicalHeight: 540,
    label: "1:1 Square",
  },
  "3:4": {
    ratio: "3:4",
    outputWidth: 1080,
    outputHeight: 1440,
    logicalWidth: 540,
    logicalHeight: 720,
    label: "3:4 Tall Portrait",
  },
  "9:16": {
    ratio: "9:16",
    outputWidth: 1080,
    outputHeight: 1920,
    logicalWidth: 540,
    logicalHeight: 960,
    label: "9:16 Story",
  },
};

export const CLASSIC_BANNED_SKINS: ReadonlySet<string> = new Set([
  "bank_transfer",
  "bri_transfer",
  "bca_transfer",
  "mandiri_transfer",
  "bni_transfer",
  "bsi_transfer",
  "gopay_transfer",
  "ovo_transfer",
  "dana_transfer",
  "shopeepay_transfer",
  "qris_receipt",
  "payment_receipt",
  "ktp",
  "sim",
  "paspor",
  "surat_resmi",
  "medical_record",
  "police_report",
]);

const BANNED_SKIN_KEYWORDS = [
  "bank",
  "transfer",
  "qris",
  "receipt",
  "struk",
  "ktp",
  "paspor",
  "invoice",
  "rekening",
  "mutasi",
  "npwp",
  "bpjs",
  "medical_record",
  "police_report",
  "surat_resmi",
];

const SAFE_RASTER_DATA_PREFIXES = [
  "data:image/png;",
  "data:image/jpeg;",
  "data:image/jpg;",
  "data:image/webp;",
  "data:image/gif;",
];

const SAFE_PUBLIC_MEDIA_PREFIXES = [
  "episodes/",
  "covers/",
  "avatars/",
  "banners/",
  "classic/",
  "music/",
  "series/",
  "assets/",
];

export const CLASSIC_LIMITS = {
  maxPanelsPerEpisode: 100,
  maxCharactersPerSeries: 40,
  maxMessagesPerPanel: 40,
  maxRepliesPerPanel: 20,
  maxNotificationsPerPanel: 8,
  maxPhotosPerPanel: 6,
  maxWatermarkLen: 48,
  maxTextLen: 2000,
  maxOutlineLen: 5000,
  maxDocBytes: 262144,
  maxSlideBytes: 2097152,
} as const;

export interface ClassicChatPalette {
  bg: string;
  headerBg: string;
  meBubble: string;
  meText: string;
  otherBubble: string;
  otherText: string;
  subText: string;
}

export const CLASSIC_CHAT_PALETTES: Record<
  string,
  { light: ClassicChatPalette; dark: ClassicChatPalette }
> = {
  imessage_glass: {
    light: { bg: "#FFFFFF", headerBg: "#F8FAFC", meBubble: "#007AFF", meText: "#FFFFFF", otherBubble: "#E9E9EB", otherText: "#111827", subText: "#64748B" },
    dark: { bg: "#000000", headerBg: "#121214", meBubble: "#0A84FF", meText: "#FFFFFF", otherBubble: "#262629", otherText: "#F8FAFC", subText: "#94A3B8" },
  },
  imessage: {
    light: { bg: "#FFFFFF", headerBg: "#F9FAFB", meBubble: "#007AFF", meText: "#FFFFFF", otherBubble: "#E5E5EA", otherText: "#111827", subText: "#6B7280" },
    dark: { bg: "#0B0B0D", headerBg: "#141416", meBubble: "#0A84FF", meText: "#FFFFFF", otherBubble: "#262629", otherText: "#F9FAFB", subText: "#9CA3AF" },
  },
  whatsapp: {
    light: { bg: "#EFEAE2", headerBg: "#F7F8FA", meBubble: "#D9FDD3", meText: "#111B21", otherBubble: "#FFFFFF", otherText: "#111B21", subText: "#667781" },
    dark: { bg: "#0B141A", headerBg: "#1F2C34", meBubble: "#005C4B", meText: "#E9EDEF", otherBubble: "#202C33", otherText: "#E9EDEF", subText: "#8696A0" },
  },
  ig_dm: {
    light: { bg: "#FFFFFF", headerBg: "#FFFFFF", meBubble: "#7C3AED", meText: "#FFFFFF", otherBubble: "#EFEFEF", otherText: "#111827", subText: "#737373" },
    dark: { bg: "#000000", headerBg: "#0A0A0A", meBubble: "#7C3AED", meText: "#FFFFFF", otherBubble: "#262626", otherText: "#FAFAFA", subText: "#A3A3A3" },
  },
  line: {
    light: { bg: "#7494C0", headerBg: "#273142", meBubble: "#8CE26F", meText: "#111827", otherBubble: "#FFFFFF", otherText: "#111827", subText: "#E2E8F0" },
    dark: { bg: "#1A2230", headerBg: "#111827", meBubble: "#06C755", meText: "#FFFFFF", otherBubble: "#2A3441", otherText: "#F8FAFC", subText: "#94A3B8" },
  },
  telegram: {
    light: { bg: "#DCE6F2", headerBg: "#517DA2", meBubble: "#EFFDDE", meText: "#0F172A", otherBubble: "#FFFFFF", otherText: "#0F172A", subText: "#E2E8F0" },
    dark: { bg: "#0E1621", headerBg: "#17212B", meBubble: "#2B5278", meText: "#F8FAFC", otherBubble: "#182533", otherText: "#F8FAFC", subText: "#708499" },
  },
  messenger: {
    light: { bg: "#FFFFFF", headerBg: "#FFFFFF", meBubble: "#0084FF", meText: "#FFFFFF", otherBubble: "#F0F2F5", otherText: "#050505", subText: "#65676B" },
    dark: { bg: "#000000", headerBg: "#121212", meBubble: "#0084FF", meText: "#FFFFFF", otherBubble: "#242526", otherText: "#E4E6EB", subText: "#B0B3B8" },
  },
  discord: {
    light: { bg: "#313338", headerBg: "#2B2D31", meBubble: "#383A40", meText: "#DBDEE1", otherBubble: "#313338", otherText: "#DBDEE1", subText: "#949BA4" },
    dark: { bg: "#1E1F22", headerBg: "#2B2D31", meBubble: "#2B2D31", meText: "#F2F3F5", otherBubble: "#1E1F22", otherText: "#F2F3F5", subText: "#949BA4" },
  },
  kakao: {
    light: { bg: "#BACEE0", headerBg: "#A9BDCE", meBubble: "#FEE500", meText: "#191919", otherBubble: "#FFFFFF", otherText: "#191919", subText: "#475569" },
    dark: { bg: "#1A1D21", headerBg: "#22262B", meBubble: "#FEE500", meText: "#191919", otherBubble: "#2C3035", otherText: "#F1F5F9", subText: "#9CA3AF" },
  },
  bumble_chat: {
    light: { bg: "#FFFFFF", headerBg: "#FFC629", meBubble: "#FFC629", meText: "#1A1A1A", otherBubble: "#F3F4F6", otherText: "#1A1A1A", subText: "#52525B" },
    dark: { bg: "#121214", headerBg: "#241E0F", meBubble: "#FFC629", meText: "#1A1A1A", otherBubble: "#262626", otherText: "#F4F4F5", subText: "#A1A1AA" },
  },
  x_dm: {
    light: { bg: "#FFFFFF", headerBg: "#FFFFFF", meBubble: "#1D9BF0", meText: "#FFFFFF", otherBubble: "#EFF3F4", otherText: "#0F1419", subText: "#536471" },
    dark: { bg: "#000000", headerBg: "#000000", meBubble: "#1D9BF0", meText: "#FFFFFF", otherBubble: "#2F3336", otherText: "#E7E9EA", subText: "#71767B" },
  },
};

export function getClassicCanvasDimensions(
  ratio?: string | null
): ClassicCanvasDimension {
  if (ratio && ratio in CLASSIC_ASPECT_RATIOS) {
    return CLASSIC_ASPECT_RATIOS[ratio as ClassicAspectRatio];
  }
  return CLASSIC_ASPECT_RATIOS["4:5"];
}

export function isBannedClassicSkin(skin?: string | null): boolean {
  if (!skin || typeof skin !== "string") return false;
  const normalized = skin.trim().toLowerCase();
  if (!normalized) return false;
  if (CLASSIC_BANNED_SKINS.has(normalized)) return true;
  if (normalized === "sim") return true;
  return BANNED_SKIN_KEYWORDS.some((kw) => normalized.includes(kw));
}

export function clampWatermarkText(raw?: string | null): string {
  if (!raw || typeof raw !== "string") return CLASSIC_DEFAULT_WATERMARK;
  const cleaned = raw
    .replace(/[\x00-\x1F\x7F\u200B-\u200F\u202A-\u202E\u2066-\u2069\uFEFF]/g, "")
    .trim()
    .slice(0, CLASSIC_MAX_WATERMARK_LEN)
    .trim();
  return cleaned || CLASSIC_DEFAULT_WATERMARK;
}

/**
 * Normalizes any safe image URL/key into a same-origin path when possible so
 * html-to-image canvas capture is CORS-clean in Safari/Chrome and rejects SVG XSS.
 */
export function rewriteMediaForSameOriginCapture(raw?: string | null): string {
  if (!raw || typeof raw !== "string") return "";
  const trimmed = raw.trim();
  if (!trimmed || trimmed.length > 2048) return "";
  if (/[\x00-\x1f\x7f\\]/.test(trimmed) || trimmed.startsWith("//")) return "";

  const lower = trimmed.toLowerCase();
  if (
    lower.startsWith("javascript:") ||
    lower.startsWith("vbscript:") ||
    lower.startsWith("file:") ||
    lower.startsWith("about:")
  ) {
    return "";
  }

  if (lower.startsWith("data:")) {
    return SAFE_RASTER_DATA_PREFIXES.some((prefix) => lower.startsWith(prefix))
      ? trimmed
      : "";
  }

  if (lower.startsWith("blob:")) {
    return trimmed;
  }

  if (trimmed.includes(".r2.dev/")) {
    const [, keyPart] = trimmed.split(".r2.dev/");
    if (!keyPart) return "";
    const cleanKey = keyPart.replace(/^\/+/, "");
    if (!cleanKey || cleanKey.includes("..")) return "";
    const keyLower = cleanKey.toLowerCase();
    if (keyLower.startsWith("proofs/") || keyLower.startsWith("private/")) return "";
    return `/api/images/${cleanKey}`;
  }

  if (lower.startsWith("r2://")) {
    const cleanKey = trimmed.slice(5).replace(/^\/+/, "");
    if (!cleanKey || cleanKey.includes("..")) return "";
    const keyLower = cleanKey.toLowerCase();
    if (keyLower.startsWith("proofs/") || keyLower.startsWith("private/")) return "";
    return `/api/images/${cleanKey}`;
  }

  if (lower.startsWith("http://") || lower.startsWith("https://")) {
    try {
      const parsed = new URL(trimmed);
      const pathname = parsed.pathname.replace(/^\/+/, "");
      if (pathname.includes("..")) return "";
      const pathLower = pathname.toLowerCase();
      if (pathLower.startsWith("api/images/")) {
        return `/${pathname}`;
      }
      const key = pathname.replace(/^(?:api\/(?:v1\/)?images\/+|images\/+)/i, "");
      if (
        SAFE_PUBLIC_MEDIA_PREFIXES.some((prefix) =>
          key.toLowerCase().startsWith(prefix)
        )
      ) {
        return `/api/images/${key}`;
      }
      return trimmed;
    } catch {
      return "";
    }
  }

  if (trimmed.includes("..")) return "";
  if (
    trimmed.startsWith("/api/images/") ||
    trimmed.startsWith("/fonts/") ||
    trimmed.startsWith("/emoji/")
  ) {
    return trimmed;
  }

  const clean = trimmed.replace(/^\/+/, "");
  const objectKey = clean.startsWith("images/") ? clean.slice(7) : clean;
  const keyLower = objectKey.toLowerCase();
  if (keyLower.startsWith("proofs/") || keyLower.startsWith("private/")) {
    return "";
  }
  return `/api/images/${objectKey}`;
}

export interface ClassicCapturedSlide {
  blob: Blob;
  mimeType: "image/webp" | "image/jpeg" | "image/png";
  width: number;
  height: number;
}

let cachedFontEmbedCss: string | null = null;
let cachedFontEmbedPromise: Promise<string> | null = null;

async function ensureInterFontsEmbedded(sampleNode: HTMLElement): Promise<string> {
  if (cachedFontEmbedCss !== null) return cachedFontEmbedCss;
  if (cachedFontEmbedPromise) return cachedFontEmbedPromise;

  cachedFontEmbedPromise = (async () => {
    try {
      if (typeof document !== "undefined" && "fonts" in document) {
        await document.fonts.ready;
      }
      const { getFontEmbedCSS } = await import("html-to-image");
      const css = await getFontEmbedCSS(sampleNode);
      cachedFontEmbedCss = css;
      return css;
    } catch {
      cachedFontEmbedCss = "";
      return "";
    } finally {
      cachedFontEmbedPromise = null;
    }
  })();

  return cachedFontEmbedPromise;
}

function canvasToBlob(
  canvas: HTMLCanvasElement,
  mimeType: string,
  quality: number
): Promise<Blob | null> {
  return new Promise((resolve) => {
    canvas.toBlob((blob) => resolve(blob), mimeType, quality);
  });
}

export async function captureClassicSlideNode(
  node: HTMLElement,
  aspectRatio: ClassicAspectRatio = "4:5",
  options?: { backgroundColor?: string; targetBytes?: number }
): Promise<ClassicCapturedSlide> {
  const dims = getClassicCanvasDimensions(aspectRatio);
  const { toCanvas } = await import("html-to-image");
  const fontEmbedCSS = await ensureInterFontsEmbedded(node);

  const canvas = await toCanvas(node, {
    width: dims.logicalWidth,
    height: dims.logicalHeight,
    pixelRatio: CLASSIC_PIXEL_RATIO,
    cacheBust: false,
    skipAutoScale: true,
    fontEmbedCSS: fontEmbedCSS || undefined,
    backgroundColor: options?.backgroundColor ?? "#FFFFFF",
  });

  const targetBytes = Math.min(
    options?.targetBytes ?? CLASSIC_TARGET_SLIDE_BYTES,
    CLASSIC_MAX_SLIDE_BYTES
  );

  // Try WebP first (smallest payload for R2), falling back to JPEG if Safari returns PNG/null.
  for (const mime of ["image/webp", "image/jpeg"] as const) {
    let lastBlob: Blob | null = null;
    for (const quality of [0.88, 0.8, 0.72, 0.64]) {
      const blob = await canvasToBlob(canvas, mime, quality);
      if (!blob) break;
      // Safari returns image/png when encoding image/webp is unsupported.
      if (mime === "image/webp" && blob.type !== "image/webp") break;
      lastBlob = blob;
      if (blob.size <= targetBytes) {
        return {
          blob,
          mimeType: mime,
          width: dims.outputWidth,
          height: dims.outputHeight,
        };
      }
    }
    if (lastBlob && lastBlob.size <= CLASSIC_MAX_SLIDE_BYTES) {
      return {
        blob: lastBlob,
        mimeType: mime,
        width: dims.outputWidth,
        height: dims.outputHeight,
      };
    }
  }

  const pngFallback = await canvasToBlob(canvas, "image/png", 1.0);
  if (!pngFallback) {
    throw new Error("Gagal merender slide gambar dari kanvas browser.");
  }
  return {
    blob: pngFallback,
    mimeType: "image/png",
    width: dims.outputWidth,
    height: dims.outputHeight,
  };
}

/**
 * Limits concurrent captures to avoid locking mobile/desktop main threads while auto-rendering slides.
 */
export class ClassicRenderQueue {
  private readonly maxConcurrent: number;
  private active = 0;
  private pending: Array<() => void> = [];

  constructor(maxConcurrent = 2) {
    this.maxConcurrent = Math.max(1, maxConcurrent);
  }

  async run<T>(task: () => Promise<T>): Promise<T> {
    if (this.active >= this.maxConcurrent) {
      await new Promise<void>((resolve) => this.pending.push(resolve));
    }
    this.active += 1;
    try {
      return await task();
    } finally {
      this.active -= 1;
      const next = this.pending.shift();
      if (next) next();
    }
  }
}
