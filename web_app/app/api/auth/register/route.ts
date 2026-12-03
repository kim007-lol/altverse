import { NextRequest, NextResponse } from 'next/server';
import {
  forwardClientIpHeaders,
  getBackendBaseUrl,
  setAuthCookies,
} from '@/lib/bff-cookies';

export async function POST(req: NextRequest) {
  const acceptLanguage =
    req.headers.get('accept-language') ||
    req.cookies.get('altverse_lang')?.value ||
    'en';
  const isId = /^id\b|^in\b/i.test(acceptLanguage.trim());
  try {
    const body = await req.json();

    // Anti-bot Honeypot check
    if (body?._hp && String(body._hp).trim().length > 0) {
      return NextResponse.json(
        {
          success: false,
          message: isId
            ? 'Permintaan ditolak oleh filter anti-bot'
            : 'Request rejected by anti-bot filter',
        },
        { status: 400 },
      );
    }

    if (body?.tos_accepted !== true || body?.age_confirmed !== true) {
      return NextResponse.json(
        {
          success: false,
          message: isId
            ? 'Konfirmasi usia minimal 13 tahun dan setujui Syarat Layanan serta EULA untuk mendaftar.'
            : 'Confirm that you are at least 13 years old and accept the Terms of Service and EULA to sign up.',
        },
        { status: 422 },
      );
    }

    const payload = {
      name: String(body?.name ?? body?.username ?? '').trim(),
      username: String(body?.username ?? body?.name ?? '').trim(),
      email: String(body?.email ?? '').trim(),
      password: String(body?.password ?? ''),
      role: body?.role === 'author' ? 'author' : 'reader',
      tos_accepted: true,
      age_confirmed: true,
    };

    const backendUrl = getBackendBaseUrl();
    const forwardHeaders: Record<string, string> = {
      'Content-Type': 'application/json',
      'Accept-Language': acceptLanguage,
    };
    forwardClientIpHeaders(req, forwardHeaders);

    const resp = await fetch(`${backendUrl}/api/v1/auth/register`, {
      method: 'POST',
      headers: forwardHeaders,
      body: JSON.stringify(payload),
      cache: 'no-store',
    });

    const data = await resp.json().catch(() => ({
      success: false,
      message: isId ? 'Respons server tidak valid' : 'Invalid server response',
    }));

    if (!resp.ok || data?.success === false) {
      return NextResponse.json(data, { status: resp.status || 400 });
    }

    const inner = data?.data ?? data;
    const accessToken = inner?.access_token ?? inner?.token;
    const refreshToken = inner?.refresh_token;
    const user = inner?.user ?? inner;

    const safeResponse = NextResponse.json(
      {
        success: true,
        message: data?.message ?? (isId ? 'Registrasi berhasil' : 'Registration successful'),
        data: { user },
      },
      { status: 201 },
    );

    if (accessToken) {
      setAuthCookies(safeResponse, accessToken, refreshToken);
    }
    return safeResponse;
  } catch {
    return NextResponse.json(
      {
        success: false,
        message: isId
          ? 'Gagal menghubungi server registrasi'
          : 'Failed to reach the registration server',
      },
      { status: 502 },
    );
  }
}
