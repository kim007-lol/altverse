"use client";

import React from "react";
import Link from "next/link";
import { Eye, Heart, Smartphone, MessageSquare, BookOpen } from "lucide-react";
import { applyMediaFallbackOnError, resolveMediaUrl } from "@/lib/api-client";
import { useThemeStore } from "@/lib/theme-store";

export function SeriesCard({ series }: { series: any }) {
  const tokens = useThemeStore((s) => s.tokens);
  const id = series?.id ?? series?.series_id;
  const title = series?.title || "Tanpa Judul";
  const cover = resolveMediaUrl(
    series?.cover_url || series?.cover_image || series?.thumbnail_url
  );
  const authorName =
    series?.author?.display_name ||
    series?.author?.name ||
    series?.author?.username ||
    series?.author_name ||
    "Kreator Altverse";
  const views = Number(series?.total_views ?? series?.views_count ?? 0);
  const likes = Number(series?.total_likes ?? series?.likes_count ?? 0);
  const auType = String(series?.au_type || "classic").toLowerCase();
  const genres = Array.isArray(series?.genres) ? series.genres : [];

  const [failedCover, setFailedCover] = React.useState("");
  const imgError = failedCover === cover;

  const rawGenre = genres[0];
  const genreLabel =
    typeof rawGenre === "string"
      ? rawGenre
      : rawGenre?.name || rawGenre?.slug || "";

  const slugOrId = series?.slug || id;

  return (
    <Link
      href={`/series/${slugOrId}`}
      className="pop-card group overflow-hidden flex flex-col hover:-translate-y-1 transition-all duration-200 shadow-sm hover:shadow-md"
    >
      <div
        style={{ backgroundColor: tokens.surfaceAlt }}
        className="relative aspect-[3/4] w-full overflow-hidden"
      >
        {cover && !imgError ? (
          <img
            src={cover}
            alt={title}
            loading="lazy"
            onLoad={(event) => {
              if (event.currentTarget.naturalWidth <= 1 || event.currentTarget.naturalHeight <= 1) setFailedCover(cover);
            }}
            onError={(e) => {
              if (!applyMediaFallbackOnError(e.currentTarget)) {
                setFailedCover(cover);
              }
            }}
            className="w-full h-full object-cover group-hover:scale-105 transition-transform duration-300"
          />
        ) : (
          <div className="w-full h-full flex flex-col items-center justify-center p-4 text-center opacity-60">
            <BookOpen className="w-8 h-8 mb-2" />
            <span className="text-xs font-bold line-clamp-2">{title}</span>
          </div>
        )}

        {/* Badges Container (AU Type selalu di atas, info UP Ep selalu di bawahnya) */}
        <div className="absolute top-2.5 left-2.5 flex flex-col items-start gap-1 z-10 pointer-events-none">
          {/* 1. AU Type Badge (Selalu di atas) */}
          <span
            style={{
              backgroundColor:
                auType === "modern" ? tokens.accent : "rgba(24, 18, 14, 0.88)",
              color: "#ffffff",
            }}
            className="px-2 py-0.5 rounded-md border border-white/15 text-[10px] font-extrabold uppercase tracking-wider backdrop-blur-xs flex items-center gap-1 shadow-xs"
          >
            {auType === "modern" ? (
              <>
                <Smartphone className="w-3 h-3" />
                <span>AU Modern</span>
              </>
            ) : (
              <>
                <MessageSquare className="w-3 h-3" />
                <span>AU Classic</span>
              </>
            )}
          </span>

          {/* 2. Latest Episode Update Badge (Di bawah info AU jika ada episode) */}
          {Number(series?.last_episode_number || 0) > 0 && (
            <span
              style={{
                backgroundColor: tokens.accent,
                color: "#ffffff",
              }}
              className="px-1.5 py-0.5 rounded-md text-[9px] font-black uppercase tracking-wider shadow-xs border border-white/20"
            >
              UP · Ep. {Number(series.last_episode_number)}
            </span>
          )}

          {/* 3. Wattpad / Source Reference Indicator */}
          {Boolean(String(series?.source_url || "").trim()) && (
            <span
              style={{
                backgroundColor: "#FF6122",
                color: "#ffffff",
              }}
              className="px-1.5 py-0.5 rounded-md text-[9px] font-black uppercase tracking-wider shadow-xs border border-white/20 flex items-center gap-1"
            >
              <BookOpen className="w-2.5 h-2.5" />
              <span>
                {String(series.source_url).toLowerCase().includes("wattpad")
                  ? "Wattpad"
                  : "Referensi"}
              </span>
            </span>
          )}
        </div>

        {/* Genre Pill */}
        {genreLabel && (
          <div className="absolute bottom-2 left-2 right-2 flex flex-wrap gap-1">
            <span className="px-2 py-0.5 rounded-md text-[10px] font-bold bg-black/70 text-white backdrop-blur-xs truncate">
              {genreLabel}
            </span>
          </div>
        )}
      </div>

      <div className="p-3 flex-1 flex flex-col justify-between space-y-2">
        <div>
          <h3 className="font-display font-extrabold text-sm line-clamp-2 leading-snug group-hover:underline">
            {title}
          </h3>
          <p
            style={{ color: tokens.textSecondary }}
            className="text-[11px] font-medium truncate mt-0.5"
          >
            oleh {authorName}
          </p>
        </div>

        <div
          style={{ color: tokens.textSecondary }}
          className="flex items-center justify-between text-[11px] font-semibold pt-1 border-t"
        >
          <span className="flex items-center gap-1">
            <Eye className="w-3.5 h-3.5" />
            <span>{views.toLocaleString("id-ID")}</span>
          </span>
          <span className="flex items-center gap-1">
            <Heart className="w-3.5 h-3.5 text-rose-500" />
            <span>{likes.toLocaleString("id-ID")}</span>
          </span>
        </div>
      </div>
    </Link>
  );
}

