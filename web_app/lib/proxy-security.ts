const SAFE_PUBLIC_MEDIA_PREFIXES = [
  "episodes/",
  "avatars/",
  "banners/",
  "covers/",
  "classic/",
  "music/",
  "assets/",
  "series/",
  "wallpapers/",
];

const SAFE_RASTER_DATA_PREFIXES = [
  "data:image/png;base64,",
  "data:image/jpeg;base64,",
  "data:image/jpg;base64,",
  "data:image/webp;base64,",
  "data:image/gif;base64,",
];

const SAFE_INLINE_MIME_PREFIXES = [
  "image/jpeg",
  "image/png",
  "image/webp",
  "image/gif",
  "image/avif",
  "audio/mpeg",
  "audio/mp4",
  "audio/aac",
  "audio/ogg",
  "audio/wav",
  "audio/x-wav",
];

/**
 * Fixed-capacity LRU map backed by JavaScript Map insertion order.
 */
export class BoundedLRUMap<V> {
  private readonly maxEntries: number;
  private readonly store = new Map<string, V>();

  constructor(maxEntries = 200) {
    this.maxEntries = Math.max(1, maxEntries);
  }

  get size(): number {
    return this.store.size;
  }

  get(key: string): V | undefined {
    const val = this.store.get(key);
    if (val === undefined) return undefined;
    // Refresh recency in O(1) without extra allocations.
    this.store.delete(key);
    this.store.set(key, val);
    return val;
  }

  set(key: string, val: V): void {
    if (this.store.has(key)) {
      this.store.delete(key);
    }
    this.store.set(key, val);
    if (this.store.size > this.maxEntries) {
      const oldestKey = this.store.keys().next().value;
      if (oldestKey !== undefined) {
        this.store.delete(oldestKey);
      }
    }
  }

  delete(key: string): boolean {
    return this.store.delete(key);
  }

  keys(): IterableIterator<string> {
    return this.store.keys();
  }

  clear(): void {
    this.store.clear();
  }
}

export function resolveMediaUrl(raw?: string | null): string {
  if (!raw || typeof raw !== "string") return "";
  const trimmed = raw.trim();
  if (!trimmed || trimmed.length > 2048) return "";

  if (/[\x00-\x1f\x7f\\]/.test(trimmed) || trimmed.startsWith("//")) {
    return "";
  }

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
    return SAFE_RASTER_DATA_PREFIXES.some((p) => lower.startsWith(p))
      ? trimmed
      : "";
  }

  if (lower.startsWith("blob:")) {
    return trimmed;
  }

  if (trimmed.includes(".r2.dev/")) {
    const parts = trimmed.split(".r2.dev/");
    if (parts[1]) {
      const cleanKey = parts[1].replace(/^\/+/, "");
      if (cleanKey.includes("..")) return "";
      return `/api/images/${cleanKey}`;
    }
  }

  if (lower.startsWith("r2://")) {
    const key = trimmed.slice(5).replace(/^\/+/, "");
    if (!key || key.includes("..")) return "";
    return `/api/images/${key}`;
  }

  if (lower.startsWith("http://") || lower.startsWith("https://")) {
    try {
      const parsed = new URL(trimmed);
      const cleanPath = parsed.pathname.replace(/^\/+/, "");
      const aureaderMatch = cleanPath.match(/^aureader\/(.+)$/i);
      const apiImageMatch = cleanPath.match(/^api\/(?:v1\/)?images\/(.+)$/i);
      const rawImagesMatch =
        parsed.hostname !== "img.altverse.web.id"
          ? cleanPath.match(/^images\/(.+)$/i)
          : null;
      const proxiedKey =
        aureaderMatch?.[1] || apiImageMatch?.[1] || rawImagesMatch?.[1] || "";
      if (proxiedKey) {
        const safeKey = cleanSafeImageProxyPath(proxiedKey.split("/").filter(Boolean));
        if (safeKey) return `/api/images/${safeKey}`;
      }
    } catch {
      // biarkan fallback ke URL asli jika parsing URL gagal
    }
    return trimmed;
  }

  if (trimmed.includes("..")) return "";
  const clean = trimmed.replace(/^\/+/, "");
  const objectKey = clean.replace(/^(?:api\/(?:v1\/)?images|images)\/+/i, "");

  if (
    objectKey.toLowerCase().startsWith("proofs/") ||
    objectKey.toLowerCase().startsWith("private/")
  ) {
    return "";
  }

  return `/api/images/${objectKey}`;
}

export function safeCssUrl(rawUrl?: string | null): string {
  if (!rawUrl || typeof rawUrl !== "string") return "";
  const resolved = resolveMediaUrl(rawUrl);
  if (!resolved) return "";
  if (/[\r\n"'()<>;\\`]/.test(resolved)) return "";
  return `url("${resolved}")`;
}

export function cleanSafeImageProxyPath(
  pathSegments: string[] | undefined
): string | null {
  const rawPath = (pathSegments ?? []).join("/");
  if (
    !rawPath ||
    rawPath.length > 512 ||
    rawPath.includes("..") ||
    /[\\?#\x00-\x1f\x7f]/.test(rawPath)
  ) {
    return null;
  }
  const clean = rawPath.replace(/^images\//, "").replace(/^\/+/, "");
  const lower = clean.toLowerCase();
  const hasAllowedPrefix = SAFE_PUBLIC_MEDIA_PREFIXES.some((prefix) =>
    lower.startsWith(prefix)
  );
  return hasAllowedPrefix ? clean : null;
}

export function isSafeApiProxyPath(joinedPath: string): boolean {
  if (!joinedPath || joinedPath.length > 512 || joinedPath.startsWith("/")) {
    return false;
  }
  const lower = joinedPath.toLowerCase();
  if (
    joinedPath.includes("..") ||
    joinedPath.includes("//") ||
    /[\\@?#\x00-\x1f\x7f]/.test(joinedPath) ||
    lower.includes("%00") ||
    lower.includes("%2e%2e")
  ) {
    return false;
  }
  return true;
}

export function resolveSafeProxyResponseType(upstreamContentType?: string | null): {
  contentType: string;
  disposition: "inline" | "attachment";
} {
  const base = (upstreamContentType || "")
    .split(";")[0]
    .trim()
    .toLowerCase();
  if (SAFE_INLINE_MIME_PREFIXES.includes(base)) {
    return { contentType: base, disposition: "inline" };
  }
  return { contentType: "application/octet-stream", disposition: "attachment" };
}


/**
 * Computes a same-origin /api/images/ fallback URL when an external R2/CDN URL fails to load.
 * Returns "" if the URL is already same-origin or not a safe public media key.
 */
export function resolveMediaFallbackUrl(rawUrl?: string | null): string {
  if (!rawUrl || typeof rawUrl !== "string") return "";
  const trimmed = rawUrl.trim();
  if (!trimmed || trimmed.startsWith("/api/images/")) return "";
  const lower = trimmed.toLowerCase();
  if (!lower.startsWith("http://") && !lower.startsWith("https://")) return "";
  try {
    const parsed = new URL(trimmed);
    const segments = parsed.pathname.replace(/^\/+/, "").split("/").filter(Boolean);
    const safeKey = cleanSafeImageProxyPath(segments);
    return safeKey ? `/api/images/${safeKey}` : "";
  } catch {
    return "";
  }
}

/**
 * Rejects non-media responses (e.g. 200 OK HTML/JSON soft-404 pages) in the image proxy.
 */
export function isAcceptedMediaProxyContentType(
  contentType: string | null | undefined
): boolean {
  if (!contentType) return true;
  const mime = contentType.split(";")[0]?.trim().toLowerCase() || "";
  if (!mime) return true;
  return (
    mime.startsWith("image/") ||
    mime.startsWith("audio/") ||
    mime.startsWith("video/") ||
    mime === "application/octet-stream"
  );
}

/**
 * Retries a failed <img> once via same-origin /api/images/ fallback.
 * Returns true if a fallback URL was applied, or false when no fallback remains.
 */
export function applyMediaFallbackOnError(img: {
  dataset: Record<string, string | undefined>;
  currentSrc?: string;
  getAttribute: (name: string) => string | null;
  src: string;
}): boolean {
  if (!img || img.dataset.fallbackTried === "1") return false;
  const current = img.currentSrc || img.getAttribute("src") || img.src || "";
  const fallback = resolveMediaFallbackUrl(current);
  if (!fallback || fallback === current) return false;
  img.dataset.fallbackTried = "1";
  img.src = fallback;
  return true;
}
