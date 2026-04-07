import { NextRequest, NextResponse } from "next/server";

const BLOCKED_UA_SIGNATURES = [
  "sqlmap",
  "nikto",
  "nuclei",
  "masscan",
  "zgrab",
  "acunetix",
  "nessus",
  "dirbuster",
  "gobuster",
  "havij",
];

const BLOCKED_PATH_PREFIXES = [
  "/.env",
  "/.git",
  "/wp-admin",
  "/wp-login",
  "/phpinfo",
  "/phpmyadmin",
];

type RateBucket = {
  count: number;
  resetAt: number;
};

const ipRateMap = new Map<string, RateBucket>();
const authIpRateMap = new Map<string, RateBucket>();

function isIndonesianRequest(req: NextRequest): boolean {
  const raw =
    req.headers.get("accept-language") ||
    req.cookies.get("altverse_lang")?.value ||
    "en";
  return raw.trim().toLowerCase().startsWith("id");
}

function getClientIp(req: NextRequest): string {
  const cfIp = req.headers.get("cf-connecting-ip");
  if (cfIp) {
    return cfIp.trim();
  }
  const xff = req.headers.get("x-forwarded-for");
  if (xff) {
    return xff.split(",")[0].trim();
  }
  return req.headers.get("x-real-ip") ?? "127.0.0.1";
}

function checkEdgeRateLimit(
  store: Map<string, RateBucket>,
  key: string,
  limit: number,
  windowMs: number
): { allowed: boolean; retryAfterSec: number } {
  const now = Date.now();
  if (store.size > 5000) {
    for (const [k, v] of store.entries()) {
      if (now > v.resetAt) store.delete(k);
    }
  }
  const existing = store.get(key);
  if (!existing || now > existing.resetAt) {
    store.set(key, { count: 1, resetAt: now + windowMs });
    return { allowed: true, retryAfterSec: 0 };
  }
  existing.count += 1;
  if (existing.count > limit) {
    const retryAfterSec = Math.max(1, Math.ceil((existing.resetAt - now) / 1000));
    return { allowed: false, retryAfterSec };
  }
  return { allowed: true, retryAfterSec: 0 };
}

export function middleware(req: NextRequest) {
  const { pathname, search } = req.nextUrl;
  const lowerPath = pathname.toLowerCase();
  const isId = isIndonesianRequest(req);

  // 1. Block path probes and null-byte injections
  if (
    BLOCKED_PATH_PREFIXES.some((prefix) => lowerPath.startsWith(prefix)) ||
    pathname.includes("\0") ||
    search.includes("%00")
  ) {
    return NextResponse.json(
      {
        success: false,
        message: isId
          ? "Akses ditolak oleh sistem keamanan"
          : "Access denied by security policy",
      },
      { status: 403 }
    );
  }

  // 2. Block malicious vulnerability scanner User-Agents
  const ua = (req.headers.get("user-agent") ?? "").toLowerCase();
  if (BLOCKED_UA_SIGNATURES.some((sig) => ua.includes(sig))) {
    return NextResponse.json(
      {
        success: false,
        message: isId
          ? "Scanner terdeteksi dan diblokir"
          : "Automated scanner detected and blocked",
      },
      { status: 403 }
    );
  }

  // 3. CSRF Origin / Sec-Fetch-Site validation on mutating API calls
  const method = req.method.toUpperCase();
  if (
    pathname.startsWith("/api/") &&
    ["POST", "PUT", "PATCH", "DELETE"].includes(method)
  ) {
    const secFetchSite = req.headers.get("sec-fetch-site");
    if (
      secFetchSite &&
      secFetchSite !== "same-origin" &&
      secFetchSite !== "none"
    ) {
      return NextResponse.json(
        {
          success: false,
          message: isId
            ? "Cross-site request ditolak (CSRF Guard)"
            : "Cross-site request rejected (CSRF Guard)",
        },
        { status: 403 }
      );
    }
    const origin = req.headers.get("origin");
    const host = req.headers.get("host");
    if (origin && host) {
      try {
        const originHost = new URL(origin).host;
        if (originHost !== host) {
          return NextResponse.json(
            {
              success: false,
              message: isId
                ? "Origin tidak cocok (CSRF Guard)"
                : "Origin mismatch (CSRF Guard)",
            },
            { status: 403 }
          );
        }
      } catch {
        return NextResponse.json(
          {
            success: false,
            message: isId
              ? "Header Origin tidak valid"
              : "Invalid Origin header",
          },
          { status: 403 }
        );
      }
    }
  }

  // 4. Strict Edge Rate Limiting for Auth vs General API
  const ip = getClientIp(req);
  if (
    pathname === "/api/auth/login" ||
    pathname === "/api/auth/register" ||
    pathname.endsWith("/verify-passcode")
  ) {
    const check = checkEdgeRateLimit(authIpRateMap, ip, 8, 60_000);
    if (!check.allowed) {
      return NextResponse.json(
        {
          success: false,
          message: isId
            ? `Terlalu banyak percobaan. Silakan tunggu ${check.retryAfterSec} detik.`
            : `Too many attempts. Please wait ${check.retryAfterSec} seconds.`,
          retry_after_seconds: check.retryAfterSec,
        },
        {
          status: 429,
          headers: { "Retry-After": String(check.retryAfterSec) },
        }
      );
    }
  } else if (pathname.startsWith("/api/") && !pathname.startsWith("/api/images/")) {
    const check = checkEdgeRateLimit(ipRateMap, ip, 600, 60_000);
    if (!check.allowed) {
      return NextResponse.json(
        {
          success: false,
          message: isId
            ? `Terlalu banyak permintaan. Silakan tunggu ${check.retryAfterSec} detik.`
            : `Too many requests. Please wait ${check.retryAfterSec} seconds.`,
          retry_after_seconds: check.retryAfterSec,
        },
        {
          status: 429,
          headers: { "Retry-After": String(check.retryAfterSec) },
        }
      );
    }
  }

  return NextResponse.next();
}

export const config = {
  matcher: ["/((?!_next/static|_next/image|favicon.ico).*)"],
};
