import { NextRequest, NextResponse } from "next/server";
import { getBackendBaseUrl } from "@/lib/bff-cookies";

export async function GET(
  req: NextRequest,
  context: { params: Promise<{ path: string[] }> }
) {
  const { path } = await context.params;
  const joinedPath = (path ?? []).join("/");
  if (!joinedPath || joinedPath.includes("..")) {
    return new NextResponse("Not Found", { status: 404 });
  }

  const backendUrl = getBackendBaseUrl();
  const targetUrl = `${backendUrl}/images/${joinedPath}${req.nextUrl.search}`;

  try {
    const resp = await fetch(targetUrl, {
      headers: {
        Accept: req.headers.get("accept") ?? "*/*",
        ...(req.headers.get("range")
          ? { Range: req.headers.get("range")! }
          : {}),
      },
    });

    if (!resp.ok && resp.status !== 206) {
      return new NextResponse("Media tidak ditemukan", { status: resp.status });
    }

    const headers = new Headers();
    const ct = resp.headers.get("content-type");
    if (ct) headers.set("Content-Type", ct);
    const cl = resp.headers.get("content-length");
    if (cl) headers.set("Content-Length", cl);
    const cr = resp.headers.get("content-range");
    if (cr) headers.set("Content-Range", cr);
    const ar = resp.headers.get("accept-ranges");
    if (ar) headers.set("Accept-Ranges", ar);
    headers.set(
      "Cache-Control",
      "public, max-age=86400, stale-while-revalidate=604800"
    );

    return new NextResponse(resp.body, {
      status: resp.status,
      headers,
    });
  } catch {
    return new NextResponse("Gateway Error", { status: 502 });
  }
}

