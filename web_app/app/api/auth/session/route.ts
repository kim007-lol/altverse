import { NextRequest, NextResponse } from 'next/server';
import {
  ACCESS_COOKIE,
  REFRESH_COOKIE,
  clearAuthCookies,
  getBackendBaseUrl,
  refreshTokensFromBackend,
  setAuthCookies,
} from '@/lib/bff-cookies';

export async function GET(req: NextRequest) {
  let accessToken = req.cookies.get(ACCESS_COOKIE)?.value;
  const refreshToken = req.cookies.get(REFRESH_COOKIE)?.value;
  let rotated: { accessToken: string; refreshToken?: string } | null = null;

  if (!accessToken && refreshToken) {
    rotated = await refreshTokensFromBackend(refreshToken);
    accessToken = rotated?.accessToken;
  }

  if (!accessToken) {
    return NextResponse.json({
      success: true,
      data: { authenticated: false, user: null },
    });
  }

  try {
    const backendUrl = getBackendBaseUrl();
    let resp = await fetch(`${backendUrl}/api/v1/auth/me`, {
      method: 'GET',
      headers: { Authorization: `Bearer ${accessToken}` },
      cache: 'no-store',
    });

    if (resp.status === 401 && refreshToken && !rotated) {
      rotated = await refreshTokensFromBackend(refreshToken);
      if (rotated?.accessToken) {
        accessToken = rotated.accessToken;
        resp = await fetch(`${backendUrl}/api/v1/auth/me`, {
          method: 'GET',
          headers: { Authorization: `Bearer ${accessToken}` },
          cache: 'no-store',
        });
      }
    }

    if (!resp.ok) {
      if (resp.status === 429 || resp.status >= 500) {
        return NextResponse.json(
          {
            success: false,
            transient: true,
            data: { authenticated: false, user: null },
          },
          { status: resp.status }
        );
      }
      const unauthRes = NextResponse.json({
        success: true,
        data: { authenticated: false, user: null },
      });
      if (resp.status === 401) {
        clearAuthCookies(unauthRes);
      }
      return unauthRes;
    }

    const json = await resp.json();
    const user = json?.data?.user ?? json?.data ?? null;

    if (user?.role === "admin") {
      const unauthRes = NextResponse.json({
        success: true,
        data: { authenticated: false, user: null },
      });
      clearAuthCookies(unauthRes);
      return unauthRes;
    }

    const okRes = NextResponse.json({
      success: true,
      data: { authenticated: Boolean(user), user },
    });

    if (rotated?.accessToken) {
      setAuthCookies(okRes, rotated.accessToken, rotated.refreshToken);
    }
    return okRes;
  } catch {
    return NextResponse.json({
      success: false,
      data: { authenticated: false, user: null },
    });
  }
}
