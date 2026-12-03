import { NextRequest, NextResponse } from "next/server";
import {
  forwardClientIpHeaders,
  getBackendBaseUrl,
  setAuthCookies,
} from "@/lib/bff-cookies";

export async function POST(req: NextRequest) {
  const acceptLanguage =
    req.headers.get("accept-language") ||
    req.cookies.get("altverse_lang")?.value ||
    "en";
  const isId = /^id\b|^in\b/i.test(acceptLanguage.trim());
  try {
    const body = await req.json();

    // Anti-bot Honeypot check: if hidden _hp field is filled, reject silently
    if (body?._hp && String(body._hp).trim().length > 0) {
      return NextResponse.json(
        {
          success: false,
          message: isId
            ? "Permintaan ditolak oleh filter anti-bot"
            : "Request rejected by anti-bot filter",
        },
        { status: 400 }
      );
    }

    const email = String(body?.email ?? "").trim();
    const password = String(body?.password ?? "");
    const googleIdToken = body?.id_token ? String(body.id_token) : undefined;
    const googleSignup = Boolean(googleIdToken) && body?.signup === true;
    if (googleSignup && (body?.tos_accepted !== true || body?.age_confirmed !== true)) {
      return NextResponse.json(
        {
          success: false,
          message: isId
            ? "Konfirmasi usia minimal 13 tahun dan setujui Syarat Layanan serta EULA untuk mendaftar."
            : "Confirm that you are at least 13 years old and accept the Terms of Service and EULA to sign up.",
        },
        { status: 422 },
      );
    }

    const backendUrl = getBackendBaseUrl();
    const targetEndpoint = googleIdToken
      ? `${backendUrl}/api/v1/auth/google`
      : `${backendUrl}/api/v1/auth/login`;

    const payload = googleIdToken
      ? {
          id_token: googleIdToken,
          signup: googleSignup,
          ...(googleSignup && { tos_accepted: true, age_confirmed: true }),
        }
      : { email, password };

    const forwardHeaders: Record<string, string> = {
      "Content-Type": "application/json",
      "Accept-Language": acceptLanguage,
    };
    forwardClientIpHeaders(req, forwardHeaders);

    const resp = await fetch(targetEndpoint, {
      method: "POST",
      headers: forwardHeaders,
      body: JSON.stringify(payload),
      cache: "no-store",
    });

    const data = await resp.json().catch(() => ({
      success: false,
      message: isId ? "Respons server tidak valid" : "Invalid server response",
    }));

    if (!resp.ok || data?.success === false) {
      const errHeaders: Record<string, string> = {};
      const retryAfter = resp.headers.get("retry-after");
      if (retryAfter) errHeaders["Retry-After"] = retryAfter;
      return NextResponse.json(data, {
        status: resp.status || 401,
        headers: errHeaders,
      });
    }

    const inner = data?.data ?? data;
    const accessToken = inner?.access_token ?? inner?.token;
    const refreshToken = inner?.refresh_token;
    const user = inner?.user ?? inner;

    // Boundary: Akun admin DILARANG masuk ke web reader/author (khusus web admin)
    if (user?.role === "admin") {
      return NextResponse.json(
        {
          success: false,
          message: isId
            ? "Akun administrator hanya dapat masuk melalui portal Web Admin."
            : "Administrator accounts can only sign in through the Web Admin portal.",
        },
        { status: 403 }
      );
    }

    if (!accessToken) {
      return NextResponse.json(
        {
          success: false,
          message: isId
            ? "Token sesi tidak ditemukan dari server"
            : "Session token was not returned by the server",
        },
        { status: 500 }
      );
    }

    // Strip tokens from client response so tokens exist ONLY in HttpOnly cookies
    const safeResponse = NextResponse.json({
      success: true,
      message: data?.message ?? (isId ? "Login berhasil" : "Sign-in successful"),
      data: {
        user,
        new_account: Boolean(inner?.new_account),
      },
    });

    setAuthCookies(safeResponse, accessToken, refreshToken);
    return safeResponse;
  } catch {
    return NextResponse.json(
      {
        success: false,
        message: isId
          ? "Gagal menghubungi server autentikasi"
          : "Failed to reach the authentication server",
      },
      { status: 502 }
    );
  }
}

