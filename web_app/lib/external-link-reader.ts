export type ExternalRenderMode = "iframe" | "external_card" | "unavailable";

/** Client-side defense only; the Go validator remains authoritative for DNS. */
function parsePublicHttpsUrl(value: unknown, allowOwnDomain: boolean): string | null {
  if (typeof value !== "string" || value.length > 1024 || /[\x00-\x20\\]/.test(value.trim())) return null;
  try {
    const url = new URL(value.trim());
    const host = url.hostname.toLowerCase().replace(/\.+$/, "");
    if (url.protocol !== "https:" || url.username || url.password ||
        (url.port && url.port !== "443") || !host.includes(".") ||
        (!allowOwnDomain && (host === "altverse.web.id" || host.endsWith(".altverse.web.id"))) ||
        /(^|\.)(localhost|local|internal|test|invalid)$/.test(host) ||
        /^[\d.]+$/.test(host) || host.includes(":")) return null;
    return url.toString();
  } catch { return null; }
}

export function safePublicHttpsUrl(value: unknown): string | null {
  return parsePublicHttpsUrl(value, false);
}

export function safeMusicSource(value: unknown): string | null {
  if (typeof value !== "string") return null;
  const raw = value.trim();
  if (!raw) return "";
  if (raw.length > 512 || raw.includes("..") || /[\x00-\x20\x7f\\"'<>`]/.test(raw)) return null;
  if (raw.startsWith("https://")) {
    const safe = parsePublicHttpsUrl(raw, true);
    if (!safe) return null;
    const url = new URL(safe);
    if (url.hash) return null;
    try {
      const path = decodeURIComponent(url.pathname).toLowerCase().replace(/^\//, "");
      if (path.startsWith("proofs/") || path.startsWith("private/") || path.includes("/proofs/")) return null;
    } catch { return null; }
    return safe;
  }
  const key = raw.startsWith("r2://") ? raw.slice(5) : raw;
  if (/[\\?#%]/.test(key)) return null;
  return /^(episodes|avatars|banners|covers|classic|music|assets|wallpapers)\//.test(key) ? raw : null;
}

export function externalReaderDecision(value: Record<string, unknown>, readerOrigin = typeof location === "undefined" ? "" : location.origin) {
  const candidate = safePublicHttpsUrl(value.external_url);
  const url = candidate && new URL(candidate).origin !== readerOrigin ? candidate : null;
  const approved = value.external_review_status === "approved";
  const mode: ExternalRenderMode = !approved || !url ? "unavailable"
    : value.external_embeddable === true ? "iframe" : "external_card";
  return { mode, url: approved ? url : null, domain: approved && url ? new URL(url).hostname : "" };
}

export function accumulateForegroundMs(elapsedMs: number, deltaMs: number, visible: boolean, focused: boolean): number {
  return elapsedMs + (visible && focused ? Math.max(0, Math.min(deltaMs, 2000)) : 0);
}

export const EXTERNAL_READ_DWELL_MS = 15_000;
export const EXTERNAL_FRAME_TIMEOUT_MS = 12_000;
// Third-party SPAs retain their own storage; first-party sources are denied above.
// Forms, popups, downloads and top navigation remain unavailable.
export const EXTERNAL_FRAME_SANDBOX = "allow-scripts allow-same-origin";

export function externalReviewLabel(value: unknown): string {
  return value === "approved" ? "Disetujui" : value === "rejected" ? "Perlu diperbaiki" : "Menunggu peninjauan";
}
