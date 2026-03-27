import { formatApiErrorMessage } from "./error-helper";
import { getActiveLocale, translateServerMessage } from "./i18n";
import { useLanguageStore } from "./language-store";
import {
  applyMediaFallbackOnError,
  BoundedLRUMap,
  resolveMediaFallbackUrl,
  resolveMediaUrl,
  safeCssUrl,
} from "./proxy-security";

export {
  applyMediaFallbackOnError,
  resolveMediaUrl,
  resolveMediaFallbackUrl,
  safeCssUrl,
  BoundedLRUMap,
};

export interface ApiResponse<T = any> {
  success: boolean;
  statusCode: number;
  message: string;
  data: T;
  raw?: any;
}

type CacheEntry = {
  response: ApiResponse<any>;
  storedAt: number;
};

const FRESH_TTL_MS = 45_000;
const freshCache = new BoundedLRUMap<CacheEntry>(200);
const staleCache = new BoundedLRUMap<CacheEntry>(400);
let cacheEpoch = 0;
let sessionEpoch = 0;
const inflightGets = new Map<
  string,
  { epoch: number; requestId: object; promise: Promise<ApiResponse<any>> }
>();

function currentRequestLocale(): "en" | "id" {
  try {
    const stateLocale = useLanguageStore?.getState?.()?.locale;
    if (stateLocale === "id" || stateLocale === "en") return stateLocale;
  } catch {
    // ignore
  }
  return getActiveLocale();
}

function buildCacheKey(
  endpoint: string,
  params?: Record<string, string | number | boolean | undefined | null>
): string {
  const clean = endpoint.replace(/^\/+/, "");
  const locale = currentRequestLocale();
  if (!params) return `${locale}:${clean}`;
  const entries = Object.entries(params)
    .filter(([, v]) => v !== undefined && v !== null && v !== "")
    .sort(([a], [b]) => a.localeCompare(b));
  if (entries.length === 0) return `${locale}:${clean}`;
  const qs = entries
    .map(([k, v]) => `${encodeURIComponent(k)}=${encodeURIComponent(String(v))}`)
    .join("&");
  return `${locale}:${clean}?${qs}`;
}

export function buildProxyUrl(
  endpoint: string,
  params?: Record<string, string | number | boolean | undefined | null>
): string {
  const clean = endpoint.replace(/^\/+/, "");
  const searchParams = new URLSearchParams();
  if (params) {
    for (const [k, v] of Object.entries(params)) {
      if (v !== undefined && v !== null && v !== "") {
        searchParams.set(k, String(v));
      }
    }
  }
  const qs = searchParams.toString();
  return `/api/proxy/${clean}${qs ? `?${qs}` : ""}`;
}

/**
 * Synchronously returns cached response (fresh or stale) for instant 0ms screen rendering.
 */
export function getCached<T = any>(
  endpoint: string,
  params?: Record<string, string | number | boolean | undefined | null>
): ApiResponse<T> | null {
  const key = buildCacheKey(endpoint, params);
  return freshCache.get(key)?.response ?? staleCache.get(key)?.response ?? null;
}

export function invalidateApiCache(prefix?: string) {
  cacheEpoch++;
  if (!prefix) {
    freshCache.clear();
    return;
  }
  const clean = prefix.replace(/^\/+/, "");
  for (const key of freshCache.keys()) {
    const stripped = key.replace(/^(?:en|id):/, "");
    if (stripped.startsWith(clean)) {
      freshCache.delete(key);
    }
  }
}

export function clearAllApiCaches() {
  sessionEpoch++;
  cacheEpoch++;
  freshCache.clear();
  staleCache.clear();
  inflightGets.clear();
}

async function parseFetchResponse<T = any>(resp: Response): Promise<ApiResponse<T>> {
  const statusCode = resp.status;
  let json: any = null;
  try {
    json = await resp.json();
  } catch {
    json = null;
  }
  const success = resp.ok && json?.success !== false;
  const payload =
    json && typeof json === "object" && "data" in json ? json.data : json;
  const locale = currentRequestLocale();

  let message =
    (json && typeof json === "object" && (json.message || json.error)) ||
    (resp.ok ? "OK" : `HTTP ${statusCode}`);

  if (!success) {
    message = formatApiErrorMessage(
      { raw: json, data: payload, message, statusCode },
      undefined,
      locale
    );
  }

  const translated = translateServerMessage(String(message), locale) || String(message);

  return {
    success,
    statusCode,
    message: translated,
    data: payload as T,
    raw: json,
  };
}

export async function apiGet<T = any>(
  endpoint: string,
  params?: Record<string, string | number | boolean | undefined | null>,
  options?: { forceRefresh?: boolean; allowStaleFallback?: boolean }
): Promise<ApiResponse<T>> {
  const key = buildCacheKey(endpoint, params);
  const inflightKey = options?.allowStaleFallback === false ? `${key}\0strict` : key;
  const session = sessionEpoch;
  const epoch = cacheEpoch;
  const now = Date.now();

  if (!options?.forceRefresh) {
    const cached = freshCache.get(key);
    if (cached && now - cached.storedAt < FRESH_TTL_MS) {
      return cached.response as ApiResponse<T>;
    }
  }

  const existing = inflightGets.get(inflightKey);
  if (existing?.epoch === epoch) {
    return existing.promise as Promise<ApiResponse<T>>;
  }

  const requestId = {};
  const promise = (async () => {
    const locale = currentRequestLocale();
    try {
      const url = buildProxyUrl(endpoint, params);
      const resp = await fetch(url, {
        method: "GET",
        credentials: "same-origin",
        headers: {
          "Accept-Language": locale,
        },
      });
      const parsed = await parseFetchResponse<T>(resp);
      if (session !== sessionEpoch) return changedSession<T>();
      if (parsed.success && epoch === cacheEpoch) {
        const entry: CacheEntry = { response: parsed, storedAt: Date.now() };
        freshCache.set(key, entry);
        staleCache.set(key, entry);
      }
      return parsed;
    } catch {
      if (session !== sessionEpoch) return changedSession<T>();
      const fallback = staleCache.get(key);
      if (fallback && options?.allowStaleFallback !== false) {
        return fallback.response as ApiResponse<T>;
      }
      return {
        success: false,
        statusCode: 0,
        message: translateServerMessage("Gagal memuat data dari jaringan", locale),
        data: null as unknown as T,
      };
    } finally {
      if (inflightGets.get(inflightKey)?.requestId === requestId) {
        inflightGets.delete(inflightKey);
      }
    }
  })();

  inflightGets.set(inflightKey, { epoch, requestId, promise });
  return promise;
}

function changedSession<T>(): ApiResponse<T> {
  const locale = currentRequestLocale();
  return {
    success: false,
    statusCode: 401,
    message: translateServerMessage(
      "Sesi telah berubah. Muat ulang dengan akun yang sedang aktif.",
      locale
    ),
    data: null as T,
  };
}

export async function apiMutate<T = any>(
  method: "POST" | "PUT" | "PATCH" | "DELETE",
  endpoint: string,
  body?: any
): Promise<ApiResponse<T>> {
  const session = sessionEpoch;
  const locale = currentRequestLocale();
  try {
    const url = buildProxyUrl(endpoint);
    const isFormData = typeof FormData !== "undefined" && body instanceof FormData;
    const headers: Record<string, string> = {
      "Accept-Language": locale,
    };
    if (!isFormData && body !== undefined) {
      headers["Content-Type"] = "application/json";
    }
    const resp = await fetch(url, {
      method,
      credentials: "same-origin",
      headers,
      body:
        body === undefined
          ? undefined
          : isFormData
          ? body
          : JSON.stringify(body),
    });
    const parsed = await parseFetchResponse<T>(resp);
    if (session !== sessionEpoch) return changedSession<T>();
    if (parsed.success) {
      cacheEpoch++;
      freshCache.clear();
      staleCache.clear();
    }
    return parsed;
  } catch {
    return {
      success: false,
      statusCode: 0,
      message: translateServerMessage("Koneksi gagal saat mengirim perubahan", locale),
      data: null as unknown as T,
    };
  }
}

export const apiPost = <T = any>(endpoint: string, body?: any) =>
  apiMutate<T>("POST", endpoint, body);
export const apiPut = <T = any>(endpoint: string, body?: any) =>
  apiMutate<T>("PUT", endpoint, body);
export const apiPatch = <T = any>(endpoint: string, body?: any) =>
  apiMutate<T>("PATCH", endpoint, body);
export const apiDelete = <T = any>(endpoint: string, body?: any) =>
  apiMutate<T>("DELETE", endpoint, body);

/**
 * Uploads media file (cover, page, avatar, banner, audio, wallpaper) via multipart/form-data.
 */
export async function apiUploadMedia(
  file: File,
  kind: "cover" | "page" | "music" | "avatar" | "banner" | "wallpaper" | "icon" | "audio" | "image" = "page"
): Promise<ApiResponse<{ url: string; public_url: string; path: string; key?: string; mime?: string; size?: number }>> {
  const form = new FormData();
  form.append("file", file);
  form.append("kind", kind);
  const res = await apiPost<any>("author/uploads/media", form);
  if (res.success && res.data) {
    const pubUrl =
      res.data.public_url ||
      res.data.url ||
      (res.data.path ? resolveMediaUrl(res.data.path) : "");
    const relPath = res.data.path || res.data.key || "";
    res.data.public_url = pubUrl;
    res.data.url = pubUrl;
    res.data.path = relPath;
  }
  return res as ApiResponse<{ url: string; public_url: string; path: string; key?: string; mime?: string; size?: number }>;
}

const R2_PUBLIC_BASE =
  process.env.NEXT_PUBLIC_R2_PUBLIC_URL ||
  "https://img.altverse.web.id";

export function parseJsonSafe<T = any>(input: any, fallback: T): T {
  if (input === null || input === undefined) return fallback;
  if (typeof input === "object") return input as T;
  if (typeof input === "string") {
    const trimmed = input.trim();
    if (!trimmed) return fallback;
    try {
      return JSON.parse(trimmed) as T;
    } catch {
      return fallback;
    }
  }
  return fallback;
}
