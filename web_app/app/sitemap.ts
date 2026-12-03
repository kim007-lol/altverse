import { MetadataRoute } from "next";
import { getBackendBaseUrl } from "@/lib/bff-cookies";

const SITE_URL = process.env.NEXT_PUBLIC_APP_URL || "https://altverse.web.id";

// Render saat request agar backend (BACKEND_INTERNAL_URL) bisa dijangkau.
// Saat build Docker tidak ada backend, sehingga sitemap prerendered kehilangan URL series.
export const dynamic = "force-dynamic";

export default async function sitemap(): Promise<MetadataRoute.Sitemap> {
  const routes: MetadataRoute.Sitemap = [
    {
      url: `${SITE_URL}`,
      lastModified: new Date(),
      changeFrequency: "daily",
      priority: 1.0,
    },
    {
      url: `${SITE_URL}/search`,
      lastModified: new Date(),
      changeFrequency: "daily",
      priority: 0.8,
    },
    {
      url: `${SITE_URL}/leaderboard`,
      lastModified: new Date(),
      changeFrequency: "hourly",
      priority: 0.8,
    },
    {
      url: `${SITE_URL}/login`,
      lastModified: new Date(),
      changeFrequency: "monthly",
      priority: 0.5,
    },
    {
      url: `${SITE_URL}/register`,
      lastModified: new Date(),
      changeFrequency: "monthly",
      priority: 0.5,
    },
    {
      url: `${SITE_URL}/privacy`,
      lastModified: new Date(),
      changeFrequency: "monthly",
      priority: 0.6,
    },
    {
      url: `${SITE_URL}/privacy-policy`,
      lastModified: new Date(),
      changeFrequency: "monthly",
      priority: 0.6,
    },
    ...["terms", "eula", "delete-account"].map((route) => ({
      url: `${SITE_URL}/${route}`,
      changeFrequency: "monthly" as const,
      priority: 0.6,
    })),
  ];

  try {
    const backendUrl = getBackendBaseUrl();
    const signal = AbortSignal.timeout(5000);
    const seen = new Set<number>();
    let lastPage = 1;
    for (let page = 1; page <= lastPage; page++) {
      const resp = await fetch(`${backendUrl}/api/v1/series?per_page=50&page=${page}`, {
        cache: "no-store",
        signal,
      });
      if (!resp.ok) throw new Error(`Backend sitemap HTTP ${resp.status}`);
      const json = await resp.json();
      const seriesList = Array.isArray(json?.data)
        ? json.data
        : Array.isArray(json?.data?.series)
        ? json.data.series
        : [];

      if (seriesList.length === 0) break;
      const reportedLastPage = Number(json?.meta?.last_page);
      lastPage = Number.isSafeInteger(reportedLastPage) && reportedLastPage > 0
        ? reportedLastPage : page;
      const previousSize = seen.size;
      for (const s of seriesList) {
        if (s?.id && !seen.has(s.id)) {
          seen.add(s.id);
          routes.push({
            url: `${SITE_URL}/series/${s.id}`,
            lastModified: s.updated_at ? new Date(s.updated_at) : new Date(),
            changeFrequency: "daily",
            priority: 0.9,
          });
        }
      }
      if (seen.size === previousSize) break;
    }
  } catch (err) {
    console.error("Sitemap: gagal mengambil daftar series dari backend", err);
  }

  return routes;
}

