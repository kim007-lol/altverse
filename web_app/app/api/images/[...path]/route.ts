import { NextRequest, NextResponse } from "next/server";
import { ACCESS_COOKIE, getBackendBaseUrl } from "@/lib/bff-cookies";
import {
  cleanSafeImageProxyPath,
  isAcceptedMediaProxyContentType,
  resolveSafeProxyResponseType,
} from "@/lib/proxy-security";

// Domain publik gambar milik sendiri. URL pub-*.r2.dev tidak boleh muncul.
const R2_PUBLIC_BASE =
  process.env.NEXT_PUBLIC_R2_PUBLIC_URL || "https://img.altverse.web.id";

const PRIVATE_CACHE_CONTROL = "private, no-store";

function notFound(method: "GET" | "HEAD", guarded = false): NextResponse {
  // Objek tidak ada = 404 jujur. Placeholder adalah urusan komponen gambar.
  return new NextResponse(method === "HEAD" ? null : "Not Found", {
    status: 404,
    headers: {
      "Content-Type": "text/plain",
      "Cache-Control": guarded ? PRIVATE_CACHE_CONTROL : "public, max-age=60",
    },
  });
}

function isGuardedKey(key: string): boolean {
  return /^(episodes|classic)\//i.test(key) &&
    !/\.(mp3|wav|ogg|m4a|aac|flac|opus)$/i.test(key);
}

async function fetchFirst(req: NextRequest, joinedPath: string, method: "GET" | "HEAD", guarded: boolean) {
  const encodedPath = joinedPath.split("/").map(encodeURIComponent).join("/");
  const backend = `${getBackendBaseUrl()}/images/${encodedPath}`;
  const targets = guarded ? [backend] : [`${R2_PUBLIC_BASE}/${encodedPath}`, backend];
  const headers = new Headers({ Accept: "image/*, audio/*, */*" });
  const accessToken = guarded ? req.cookies.get(ACCESS_COOKIE)?.value : undefined;
  if (accessToken) headers.set("Authorization", `Bearer ${accessToken}`);
  const range = req.headers.get("range");
  if (range) headers.set("Range", range);
  for (const url of targets) {
    try {
      const res = await fetch(url, { method, headers, ...(guarded && { cache: "no-store", redirect: "error" }) });
      if (!res.ok) {
        await res.body?.cancel().catch(() => {});
        continue;
      }
      if (!isAcceptedMediaProxyContentType(res.headers.get("content-type"))) {
        await res.body?.cancel?.().catch(() => {});
        continue;
      }
      return res;
    } catch {
      // coba sumber berikutnya
    }
  }
  return null;
}

async function handle(
  req: NextRequest,
  method: "GET" | "HEAD",
  context: { params: Promise<{ path: string[] }> }
) {
  const { path } = await context.params;
  const joinedPath = cleanSafeImageProxyPath(path);
  if (!joinedPath) return notFound(method);

  const guarded = isGuardedKey(joinedPath);
  const upstream = await fetchFirst(req, joinedPath, method, guarded);
  if (!upstream) return notFound(method, guarded);

  const safeType = resolveSafeProxyResponseType(
    upstream.headers.get("content-type")
  );
  const headers: Record<string, string> = {
    "Content-Type": safeType.contentType,
    "Content-Disposition": safeType.disposition,
    "X-Content-Type-Options": "nosniff",
    "Content-Security-Policy": "default-src 'none'; sandbox",
    "Cache-Control": guarded ? PRIVATE_CACHE_CONTROL : "public, max-age=31536000, immutable",
    ...(guarded ? {} : { "Access-Control-Allow-Origin": "*" }),
  };
  for (const name of ["content-length", "content-range", "accept-ranges"]) {
    const value = upstream.headers.get(name);
    if (value) headers[name] = value;
  }
  if (method === "HEAD") {
    return new NextResponse(null, { status: upstream.status, headers });
  }
  return new NextResponse(upstream.body, { status: upstream.status, headers });
}

export async function GET(
  req: NextRequest,
  context: { params: Promise<{ path: string[] }> }
) {
  return handle(req, "GET", context);
}

export async function HEAD(
  req: NextRequest,
  context: { params: Promise<{ path: string[] }> }
) {
  return handle(req, "HEAD", context);
}
