import { NextRequest, NextResponse } from "next/server";
import {
  forwardClientIpHeaders,
  getBackendBaseUrl,
  setAuthCookies,
} from "@/lib/bff-cookies";

export async function POST(req: NextRequest) {
  try {
    const body = await req.json();

    // Anti-bot Honeypot check: if hidden _hp field is filled, reject silently
    if (body?._hp && String(body._hp).trim().length > 0) {
      return NextResponse.json(
        { success: false, message: "Permintaan ditolak oleh filter anti-bot" },
        { status: 400 }
      );
    }

    const email = String(body?.email ?? "").trim();
    const password = String(body?.password ?? "");
    const googleIdToken = body?.id_token ? String(body.id_token) : undefined;
    const googleSignup = Boolean(googleIdToken) && body?.signup === true;
    if (googleSignup && (body?.tos_accepted !== true || body?.age_confirmed !== true)) {
      return NextResponse.json(
        { success: false, message: "Konfirmasi usia minimal 13 tahun dan setujui Syarat Layanan serta EULA untuk mendaftar." },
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
      message: "Respons server tidak valid",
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
          message: "Akun administrator hanya dapat masuk melalui portal Web Admin.",
        },
        { status: 403 }
      );
    }

    if (!accessToken) {
      return NextResponse.json(
        { success: false, message: "Token sesi tidak ditemukan dari server" },
        { status: 500 }
      );
    }

    // Strip tokens from client response so tokens exist ONLY in HttpOnly cookies
    const safeResponse = NextResponse.json({
      success: true,
      message: data?.message ?? "Login berhasil",
      data: {
        user,
        new_account: Boolean(inner?.new_account),
      },
    });

    setAuthCookies(safeResponse, accessToken, refreshToken);
    return safeResponse;
  } catch {
    return NextResponse.json(
      { success: false, message: "Gagal menghubungi server autentikasi" },
      { status: 502 }
    );
  }
}

