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
const freshCache = new Map<string, CacheEntry>();
const staleCache = new Map<string, CacheEntry>();
const inflightGets = new Map<string, Promise<ApiResponse<any>>>();

function buildCacheKey(
  endpoint: string,
  params?: Record<string, string | number | boolean | undefined | null>
): string {
  const clean = endpoint.replace(/^\/+/, "");
  if (!params) return clean;
  const entries = Object.entries(params)
    .filter(([, v]) => v !== undefined && v !== null && v !== "")
    .sort(([a], [b]) => a.localeCompare(b));
  if (entries.length === 0) return clean;
  const qs = entries
    .map(([k, v]) => `${encodeURIComponent(k)}=${encodeURIComponent(String(v))}`)
    .join("&");
  return `${clean}?${qs}`;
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
  if (!prefix) {
    freshCache.clear();
    return;
  }
  const clean = prefix.replace(/^\/+/, "");
  for (const key of freshCache.keys()) {
    if (key.startsWith(clean)) {
      freshCache.delete(key);
    }
  }
}

export function clearAllApiCaches() {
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
  const message =
    (json && typeof json === "object" && (json.message || json.error)) ||
    (resp.ok ? "OK" : `HTTP ${statusCode}`);

  return {
    success,
    statusCode,
    message: String(message),
    data: payload as T,
    raw: json,
  };
}

export async function apiGet<T = any>(
  endpoint: string,
  params?: Record<string, string | number | boolean | undefined | null>,
  options?: { forceRefresh?: boolean }
): Promise<ApiResponse<T>> {
  const key = buildCacheKey(endpoint, params);
  const now = Date.now();

  if (!options?.forceRefresh) {
    const cached = freshCache.get(key);
    if (cached && now - cached.storedAt < FRESH_TTL_MS) {
      return cached.response as ApiResponse<T>;
    }
  }

  const existing = inflightGets.get(key);
  if (existing) {
    return existing as Promise<ApiResponse<T>>;
  }

  const promise = (async () => {
    try {
      const url = buildProxyUrl(endpoint, params);
      const resp = await fetch(url, {
        method: "GET",
        credentials: "same-origin",
      });
      const parsed = await parseFetchResponse<T>(resp);
      if (parsed.success) {
        const entry: CacheEntry = { response: parsed, storedAt: Date.now() };
        freshCache.set(key, entry);
        staleCache.set(key, entry);
      }
      return parsed;
    } catch {
      const fallback = staleCache.get(key);
      if (fallback) return fallback.response as ApiResponse<T>;
      return {
        success: false,
        statusCode: 0,
        message: "Gagal memuat data dari jaringan",
        data: null as unknown as T,
      };
    } finally {
      inflightGets.delete(key);
    }
  })();

  inflightGets.set(key, promise);
  return promise;
}

export async function apiMutate<T = any>(
  method: "POST" | "PUT" | "PATCH" | "DELETE",
  endpoint: string,
  body?: any
): Promise<ApiResponse<T>> {
  try {
    const url = buildProxyUrl(endpoint);
    const isFormData = typeof FormData !== "undefined" && body instanceof FormData;
    const headers: Record<string, string> = {};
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
    if (parsed.success) {
      freshCache.clear();
    }
    return parsed;
  } catch {
    return {
      success: false,
      statusCode: 0,
      message: "Koneksi gagal saat mengirim perubahan",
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
 * Uploads media file (cover, page, avatar, banner, audio) via multipart/form-data.
 */
export async function apiUploadMedia(
  file: File,
  kind: "cover" | "page" | "music" | "avatar" | "banner" = "page"
): Promise<ApiResponse<{ url: string; key?: string; mime?: string; size?: number }>> {
  const form = new FormData();
  form.append("file", file);
  form.append("kind", kind);
  return apiPost("author/uploads/media", form);
}

/**
 * Resolves any image/audio URL from the database into our same-origin `/api/images/...` proxy
 * so internal backend ports or R2 bucket paths work cleanly in the browser.
 */
export function resolveMediaUrl(raw?: string | null): string {
  if (!raw || typeof raw !== "string") return "";
  const trimmed = raw.trim();
  if (!trimmed) return "";

  if (trimmed.startsWith("data:") || trimmed.startsWith("blob:")) {
    return trimmed;
  }

  // Rewrite backend /images/... or localhost:8080/images/... to same-origin /api/images/...
  if (trimmed.startsWith("/images/")) {
    return `/api${trimmed}`;
  }
  if (trimmed.startsWith("images/")) {
    return `/api/${trimmed}`;
  }

  try {
    const u = new URL(trimmed);
    if (u.pathname.startsWith("/images/")) {
      return `/api${u.pathname}${u.search}`;
    }
    return trimmed;
  } catch {
    // Relative object key (e.g. "covers/abc.webp" or "pages/xyz.jpg")
    const clean = trimmed.replace(/^\/+/, "");
    return `/api/images/${clean}`;
  }
}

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

