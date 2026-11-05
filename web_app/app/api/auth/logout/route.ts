import { NextRequest, NextResponse } from "next/server";
import {
  ACCESS_COOKIE,
  clearAuthCookies,
  getBackendBaseUrl,
} from "@/lib/bff-cookies";

export async function POST(req: NextRequest) {
  const token = req.cookies.get(ACCESS_COOKIE)?.value;
  if (token) {
    try {
      const backendUrl = getBackendBaseUrl();
      await fetch(`${backendUrl}/api/v1/auth/logout`, {
        method: "POST",
        headers: { Authorization: `Bearer ${token}` },
        cache: "no-store",
      });
    } catch {
      // Ignore upstream error during logout
    }
  }
  const res = NextResponse.json({
    success: true,
    message: "Berhasil keluar dari sesi",
  });
  clearAuthCookies(res);
  return res;
}

