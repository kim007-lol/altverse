import { NextRequest, NextResponse } from 'next/server';
import {
  ACCESS_COOKIE,
  REFRESH_COOKIE,
  clearAuthCookies,
  forwardClientIpHeaders,
  getBackendBaseUrl,
  refreshTokensFromBackend,
  setAuthCookies,
} from '@/lib/bff-cookies';
import { isSafeApiProxyPath } from '@/lib/proxy-security';

const PRIVATE_RESPONSE_HEADERS = {
  'Cache-Control': 'no-store, private',
  Pragma: 'no-cache',
};

async function handleProxy(
  req: NextRequest,
  context: { params: Promise<{ path: string[] }> },
) {
  const { path } = await context.params;
  const joinedPath = (path ?? []).join('/');

  const acceptLanguage =
    req.headers.get('accept-language') ||
    req.cookies.get('altverse_lang')?.value ||
    'en';
  const isId = acceptLanguage.trim().toLowerCase().startsWith('id');

  // Prevent SSRF, CRLF, host override, or path traversal
  if (!isSafeApiProxyPath(joinedPath)) {
    return NextResponse.json(
      {
        success: false,
        message: isId ? 'Path tidak valid' : 'Invalid request path',
      },
      { status: 400, headers: PRIVATE_RESPONSE_HEADERS },
    );
  }

  const backendUrl = getBackendBaseUrl();
  const isTrackEndpoint =
    joinedPath === 'track/read' || joinedPath === 'track/view';
  const upstreamBase = isTrackEndpoint
    ? `${backendUrl}/${joinedPath}`
    : `${backendUrl}/api/v1/${joinedPath}`;
  const targetUrl = `${upstreamBase}${req.nextUrl.search}`;

  let accessToken = req.cookies.get(ACCESS_COOKIE)?.value;
  const refreshToken = req.cookies.get(REFRESH_COOKIE)?.value;
  let rotated: { accessToken: string; refreshToken?: string } | null = null;

  if (!accessToken && refreshToken) {
    rotated = await refreshTokensFromBackend(refreshToken);
    accessToken = rotated?.accessToken;
  }

  const method = req.method.toUpperCase();
  const contentType = req.headers.get('content-type') ?? '';
  const isBodyMethod = !['GET', 'HEAD'].includes(method);
  const deletesAccount = method === 'DELETE' && joinedPath === 'auth/account';

  // Buffer request body once so we can retry on 401 token refresh
  const rawBody = isBodyMethod ? await req.arrayBuffer() : undefined;

  const buildHeaders = (token?: string) => {
    const h = new Headers();
    if (contentType) h.set('Content-Type', contentType);
    const accept = req.headers.get('accept');
    if (accept) h.set('Accept', accept);
    h.set('Accept-Language', acceptLanguage);
    forwardClientIpHeaders(req, h);
    if (token) h.set('Authorization', `Bearer ${token}`);
    return h;
  };

  try {
    let upstreamResp = await fetch(targetUrl, {
      method,
      headers: buildHeaders(accessToken),
      body: rawBody && rawBody.byteLength > 0 ? rawBody : undefined,
      cache: 'no-store',
    });

    if (upstreamResp.status === 401 && refreshToken && !rotated) {
      rotated = await refreshTokensFromBackend(refreshToken);
      if (rotated?.accessToken) {
        accessToken = rotated.accessToken;
        upstreamResp = await fetch(targetUrl, {
          method,
          headers: buildHeaders(accessToken),
          body: rawBody && rawBody.byteLength > 0 ? rawBody : undefined,
          cache: 'no-store',
        });
      }
    }

    const respContentType =
      upstreamResp.headers.get('content-type') ?? 'application/json';
    const respBytes = await upstreamResp.arrayBuffer();

    // If response is JSON and happens to carry a fresh token (e.g. switch-role / profile), strip raw token
    if (respContentType.includes('application/json')) {
      const text = new TextDecoder().decode(respBytes);
      try {
        const parsed = JSON.parse(text);
        const inner = parsed?.data;
        if (inner && typeof inner === 'object' && !Array.isArray(inner)) {
          if (typeof inner.access_token === 'string') {
            rotated = {
              accessToken: inner.access_token,
              refreshToken:
                typeof inner.refresh_token === 'string'
                  ? inner.refresh_token
                  : rotated?.refreshToken,
            };
            delete inner.access_token;
            delete inner.refresh_token;
          }
        }
        const outRes = NextResponse.json(parsed, {
          status: upstreamResp.status,
          headers: PRIVATE_RESPONSE_HEADERS,
        });
        if (deletesAccount && upstreamResp.ok && parsed?.success !== false) {
          clearAuthCookies(outRes);
        } else if (rotated?.accessToken) {
          setAuthCookies(outRes, rotated.accessToken, rotated.refreshToken);
        }
        return outRes;
      } catch {
        // Fallback if non-standard JSON
      }
    }

    const outHeaders = new Headers(PRIVATE_RESPONSE_HEADERS);
    outHeaders.set('Content-Type', respContentType);
    const disposition = upstreamResp.headers.get('content-disposition');
    if (disposition) outHeaders.set('Content-Disposition', disposition);

    const binaryRes = new NextResponse(upstreamResp.status === 204 ? null : respBytes, {
      status: upstreamResp.status,
      headers: outHeaders,
    });
    if (deletesAccount && upstreamResp.status === 204) {
      clearAuthCookies(binaryRes);
    } else if (rotated?.accessToken) {
      setAuthCookies(binaryRes, rotated.accessToken, rotated.refreshToken);
    }
    return binaryRes;
  } catch {
    return NextResponse.json(
      {
        success: false,
        message: isId
          ? 'Gagal terhubung ke server backend'
          : 'Could not connect to backend server',
      },
      { status: 502, headers: PRIVATE_RESPONSE_HEADERS },
    );
  }
}

export const GET = handleProxy;
export const POST = handleProxy;
export const PUT = handleProxy;
export const PATCH = handleProxy;
export const DELETE = handleProxy;
