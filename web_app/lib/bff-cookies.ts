import { NextResponse } from "next/server";

export const ACCESS_COOKIE = "altverse_access_token";
export const REFRESH_COOKIE = "altverse_refresh_token";

export function getBackendBaseUrl(): string {
  const raw = process.env.BACKEND_INTERNAL_URL || "http://127.0.0.1:8080";
  return raw.replace(/\/+$/, "");
}

export function forwardClientIpHeaders(
  req: { headers: { get: (name: string) => string | null } },
  headers: Record<string, string> | Headers
) {
  const cfIp = req.headers.get("cf-connecting-ip")?.trim();
  const xff = req.headers.get("x-forwarded-for")?.trim();
  const realIp = req.headers.get("x-real-ip")?.trim();
  const firstIp =
    cfIp || (xff ? xff.split(",")[0].trim() : "") || realIp || "127.0.0.1";
  const setHeader = (k: string, v: string) => {
    if (headers instanceof Headers) headers.set(k, v);
    else headers[k] = v;
  };
  if (cfIp) setHeader("CF-Connecting-IP", cfIp);
  setHeader("X-Forwarded-For", xff || firstIp);
}

export function setAuthCookies(
  res: NextResponse,
  accessToken: string,
  refreshToken?: string
) {
  const isProd = process.env.NODE_ENV === "production";
  res.cookies.set(ACCESS_COOKIE, accessToken, {
    httpOnly: true,
    sameSite: "lax",
    secure: isProd,
    path: "/",
    maxAge: 60 * 60 * 24, // 24h cookie carrier; JWT expiry enforced by backend + auto-refresh
  });

  if (refreshToken) {
    res.cookies.set(REFRESH_COOKIE, refreshToken, {
      httpOnly: true,
      sameSite: "lax",
      secure: isProd,
      path: "/",
      maxAge: 60 * 60 * 24 * 7, // 7 days
    });
  }
}

export function clearAuthCookies(res: NextResponse) {
  res.cookies.set(ACCESS_COOKIE, "", {
    httpOnly: true,
    sameSite: "lax",
    path: "/",
    maxAge: 0,
  });
  res.cookies.set(REFRESH_COOKIE, "", {
    httpOnly: true,
    sameSite: "lax",
    path: "/",
    maxAge: 0,
  });
}

export async function refreshTokensFromBackend(
  refreshToken: string
): Promise<{ accessToken: string; refreshToken?: string } | null> {
  try {
    const backendUrl = getBackendBaseUrl();
    const resp = await fetch(`${backendUrl}/api/v1/auth/refresh`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ refresh_token: refreshToken }),
      cache: "no-store",
    });
    if (!resp.ok) return null;
    const json = await resp.json();
    const payload = json?.data ?? json;
    const accessToken = payload?.access_token ?? payload?.token;
    const nextRefresh = payload?.refresh_token;
    if (!accessToken || typeof accessToken !== "string") return null;
    return {
      accessToken,
      refreshToken: typeof nextRefresh === "string" ? nextRefresh : undefined,
    };
  } catch {
    return null;
  }
}

