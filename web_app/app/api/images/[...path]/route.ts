import { NextRequest, NextResponse } from "next/server";
import {
  cleanSafeImageProxyPath,
  isAcceptedMediaProxyContentType,
  resolveSafeProxyResponseType,
} from "@/lib/proxy-security";

// Domain publik gambar milik sendiri. URL pub-*.r2.dev tidak boleh muncul.
const R2_PUBLIC_BASE =
  process.env.NEXT_PUBLIC_R2_PUBLIC_URL || "https://img.altverse.web.id";

const BACKEND_INTERNAL_URL =
  process.env.BACKEND_INTERNAL_URL || "http://127.0.0.1:8080";

function notFound(): NextResponse {
  // Objek tidak ada = 404 jujur. Placeholder adalah urusan komponen gambar.
  return new NextResponse("Not Found", {
    status: 404,
    headers: { "Content-Type": "text/plain", "Cache-Control": "public, max-age=60" },
  });
}

async function fetchFirst(joinedPath: string, method: "GET" | "HEAD") {
  const targets = [
    `${R2_PUBLIC_BASE}/${joinedPath}`,
    `${BACKEND_INTERNAL_URL}/images/${joinedPath}`,
  ];
  for (const url of targets) {
    try {
      const res = await fetch(url, { method, headers: { Accept: "image/*, audio/*, */*" } });
      if (!res.ok) continue;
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
  method: "GET" | "HEAD",
  context: { params: Promise<{ path: string[] }> }
) {
  const { path } = await context.params;
  const joinedPath = cleanSafeImageProxyPath(path);
  if (!joinedPath) return notFound();

  const upstream = await fetchFirst(joinedPath, method);
  if (!upstream) return notFound();

  const safeType = resolveSafeProxyResponseType(
    upstream.headers.get("content-type")
  );
  const headers: Record<string, string> = {
    "Content-Type": safeType.contentType,
    "Content-Disposition": safeType.disposition,
    "X-Content-Type-Options": "nosniff",
    "Content-Security-Policy": "default-src 'none'; sandbox",
    "Cache-Control": "public, max-age=31536000, immutable",
    "Access-Control-Allow-Origin": "*",
  };
  const contentLength = upstream.headers.get("content-length");
  if (contentLength) {
    headers["Content-Length"] = contentLength;
  }
  if (method === "HEAD") {
    return new NextResponse(null, { status: 200, headers });
  }
  return new NextResponse(upstream.body, { status: 200, headers });
}

export async function GET(
  _req: NextRequest,
  context: { params: Promise<{ path: string[] }> }
) {
  return handle("GET", context);
}

export async function HEAD(
  _req: NextRequest,
  context: { params: Promise<{ path: string[] }> }
) {
  return handle("HEAD", context);
}
