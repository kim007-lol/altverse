import { NextRequest, NextResponse } from "next/server";
import {
  ACCESS_COOKIE,
  REFRESH_COOKIE,
  getBackendBaseUrl,
  refreshTokensFromBackend,
  setAuthCookies,
} from "@/lib/bff-cookies";

export async function POST(req: NextRequest) {
  const acceptLanguage =
    req.headers.get("accept-language") ||
    req.cookies.get("altverse_lang")?.value ||
    "en";
  const isId = /^id\b|^in\b/i.test(acceptLanguage.trim());
  try {
    let accessToken = req.cookies.get(ACCESS_COOKIE)?.value;
    const refreshToken = req.cookies.get(REFRESH_COOKIE)?.value;
    let rotated: { accessToken: string; refreshToken?: string } | null = null;

    if (!accessToken && refreshToken) {
      rotated = await refreshTokensFromBackend(refreshToken);
      accessToken = rotated?.accessToken;
    }

    if (!accessToken) {
      return NextResponse.json(
        {
          success: false,
          message: isId
            ? "Sesi tidak ditemukan, silakan login kembali"
            : "Session not found, please sign in again",
        },
        { status: 401 }
      );
    }

    const body = await req.json().catch(() => ({}));
    const backendUrl = getBackendBaseUrl();

    let resp = await fetch(`${backendUrl}/api/v1/auth/switch-role`, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "Accept-Language": acceptLanguage,
        Authorization: `Bearer ${accessToken}`,
      },
      body: JSON.stringify(body),
      cache: "no-store",
    });

    if (resp.status === 401 && refreshToken && !rotated) {
      rotated = await refreshTokensFromBackend(refreshToken);
      if (rotated?.accessToken) {
        accessToken = rotated.accessToken;
        resp = await fetch(`${backendUrl}/api/v1/auth/switch-role`, {
          method: "POST",
          headers: {
            "Content-Type": "application/json",
            "Accept-Language": acceptLanguage,
            Authorization: `Bearer ${accessToken}`,
          },
          body: JSON.stringify(body),
          cache: "no-store",
        });
      }
    }

    const data = await resp.json().catch(() => ({
      success: false,
      message: isId ? "Gagal mengubah peran" : "Failed to switch role",
    }));

    if (!resp.ok || data?.success === false) {
      return NextResponse.json(data, { status: resp.status || 400 });
    }

    const inner = data?.data ?? data;
    const newAccessToken = inner?.access_token ?? inner?.token ?? rotated?.accessToken;
    const newRefreshToken = inner?.refresh_token ?? rotated?.refreshToken;
    const user = inner?.user ?? inner;

    const safeRes = NextResponse.json({
      success: true,
      message: data?.message ?? (isId ? "Peran berhasil diubah" : "Role switched successfully"),
      data: { user, role: user?.role ?? body?.role },
    });

    if (newAccessToken) {
      setAuthCookies(safeRes, newAccessToken, newRefreshToken);
    }
    return safeRes;
  } catch {
    return NextResponse.json(
      {
        success: false,
        message: isId
          ? "Gagal menghubungi server saat ganti peran"
          : "Failed to reach the server while switching role",
      },
      { status: 502 }
    );
  }
}

