import { NextRequest, NextResponse } from "next/server";
import {
  ACCESS_COOKIE,
  clearAuthCookies,
  getBackendBaseUrl,
} from "@/lib/bff-cookies";

export async function POST(req: NextRequest) {
  const acceptLanguage =
    req.headers.get("accept-language") ||
    req.cookies.get("altverse_lang")?.value ||
    "en";
  const isId = /^id\b|^in\b/i.test(acceptLanguage.trim());
  const token = req.cookies.get(ACCESS_COOKIE)?.value;
  if (token) {
    try {
      const backendUrl = getBackendBaseUrl();
      await fetch(`${backendUrl}/api/v1/auth/logout`, {
        method: "POST",
        headers: {
          Authorization: `Bearer ${token}`,
          "Accept-Language": acceptLanguage,
        },
        cache: "no-store",
        signal: AbortSignal.timeout(5_000),
      });
    } catch {
      // Ignore upstream error during logout
    }
  }
  const res = NextResponse.json({
    success: true,
    message: isId ? "Berhasil keluar dari sesi" : "Signed out successfully",
  });
  clearAuthCookies(res);
  return res;
}

