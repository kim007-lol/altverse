import type { MetadataRoute } from "next";

export default function robots(): MetadataRoute.Robots {
  const site = (process.env.NEXT_PUBLIC_APP_URL || "https://altverse.web.id").replace(/\/+$/, "");
  return {
    rules: {
      userAgent: "*",
      allow: "/",
      disallow: ["/api/", "/author/", "/wallet", "/profile", "/settings"],
    },
    sitemap: `${site}/sitemap.xml`,
  };
}
