import { NextRequest, NextResponse } from "next/server";
import { getBackendBaseUrl, setAuthCookies } from "@/lib/bff-cookies";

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

    const backendUrl = getBackendBaseUrl();
    const targetEndpoint = googleIdToken
      ? `${backendUrl}/api/v1/auth/google`
      : `${backendUrl}/api/v1/auth/login`;

    const payload = googleIdToken
      ? { id_token: googleIdToken }
      : { email, password };

    const resp = await fetch(targetEndpoint, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "X-Forwarded-For": req.headers.get("x-forwarded-for") ?? "127.0.0.1",
      },
      body: JSON.stringify(payload),
      cache: "no-store",
    });

    const data = await resp.json().catch(() => ({
      success: false,
      message: "Respons server tidak valid",
    }));

    if (!resp.ok || data?.success === false) {
      return NextResponse.json(data, { status: resp.status || 401 });
    }

    const inner = data?.data ?? data;
    const accessToken = inner?.access_token ?? inner?.token;
    const refreshToken = inner?.refresh_token;
    const user = inner?.user ?? inner;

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
      data: { user },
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

