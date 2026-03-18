"use client";

import React from "react";
import Link from "next/link";
import { Eye, Heart, Smartphone, MessageSquare, BookOpen } from "lucide-react";
import { applyMediaFallbackOnError, resolveMediaUrl } from "@/lib/api-client";
import { useThemeStore } from "@/lib/theme-store";
import { useTranslation } from "@/lib/use-translation";

export interface SeriesCardProps {
  series: any;
  rank?: number;
  priority?: boolean;
  className?: string;
  actionSlot?: React.ReactNode;
}

export function SeriesCard({
  series,
  rank,
  priority = false,
  className = "",
  actionSlot,
}: SeriesCardProps) {
  const tokens = useThemeStore((s) => s.tokens);
  const { t, formatNumber } = useTranslation();
  const id = series?.id ?? series?.series_id;
  const title = series?.title || t.common.untitled;
  const cover = resolveMediaUrl(
    series?.cover_url || series?.cover_image || series?.thumbnail_url
  );
  const authorName =
    series?.author?.pen_name ||
    series?.author?.display_name ||
    series?.author?.name ||
    series?.author?.username ||
    series?.author_name ||
    t.common.creatorAltverse;
  const views = Number(series?.total_views ?? series?.views_count ?? 0);
  const likes = Number(series?.total_likes ?? series?.likes_count ?? 0);
  const auType = String(series?.au_type || "classic").toLowerCase();
  const lastEp = Number(
    series?.last_episode_number ?? series?.episodes_count ?? 0
  );
  const genres = Array.isArray(series?.genres) ? series.genres : [];

  const [failedCover, setFailedCover] = React.useState("");
  const imgError = failedCover === cover;

  const rawGenre = genres[0];
  const genreLabel =
    typeof rawGenre === "string"
      ? rawGenre
      : rawGenre?.name || rawGenre?.slug || series?.genre || "";

  const slugOrId = series?.slug || id;
  const hasSourceUrl = Boolean(String(series?.source_url || "").trim());
  const isWattpad = String(series?.source_url || "")
    .toLowerCase()
    .includes("wattpad");

  return (
    <div
      className={`pop-card hover-lift group overflow-hidden flex flex-col transition-all duration-200 shadow-sm hover:shadow-md ${className}`}
    >
      <Link
        href={`/series/${slugOrId}`}
        className="flex-1 flex flex-col focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-offset-1 rounded-t-xl"
      >
        <div
          style={{ backgroundColor: tokens.surfaceAlt }}
          className="relative aspect-[3/4] w-full overflow-hidden"
        >
          {cover && !imgError ? (
            <img
              src={cover}
              alt={title}
              loading={priority ? "eager" : "lazy"}
              fetchPriority={priority ? "high" : "auto"}
              decoding="async"
              onLoad={(event) => {
                if (
                  event.currentTarget.naturalWidth <= 1 ||
                  event.currentTarget.naturalHeight <= 1
                ) {
                  setFailedCover(cover);
                }
              }}
              onError={(e) => {
                if (!applyMediaFallbackOnError(e.currentTarget)) {
                  setFailedCover(cover);
                }
              }}
              className="w-full h-full object-cover transition-transform duration-300 group-hover:scale-[1.04]"
            />
          ) : (
            <div className="w-full h-full flex flex-col items-center justify-center p-4 text-center opacity-70">
              <BookOpen className="w-8 h-8 mb-2" />
              <span className="text-xs font-bold line-clamp-2">{title}</span>
            </div>
          )}

          {/* Subtle bottom vignette for crisp separation */}
          <div className="pointer-events-none absolute inset-x-0 bottom-0 h-14 bg-gradient-to-t from-black/55 via-black/15 to-transparent" />

          {/* Single clean format badge on cover top-left */}
          <div className="absolute top-2 left-2 z-10 pointer-events-none">
            <span
              style={{
                backgroundColor:
                  auType === "modern"
                    ? tokens.accent
                    : "rgba(22, 16, 12, 0.84)",
                color: "#ffffff",
              }}
              className="px-2 py-0.5 rounded-md border border-white/20 text-[10px] font-extrabold uppercase tracking-wider backdrop-blur-xs inline-flex items-center gap-1 shadow-xs"
            >
              {auType === "modern" ? (
                <>
                  <Smartphone className="w-3 h-3 shrink-0" />
                  <span>{t.common.auModern}</span>
                </>
              ) : (
                <>
                  <MessageSquare className="w-3 h-3 shrink-0" />
                  <span>{t.common.auClassic}</span>
                </>
              )}
            </span>
          </div>

          {/* Editorial Top-10 Rank Number */}
          {typeof rank === "number" && rank > 0 && (
            <div
              className="absolute bottom-1.5 left-2.5 z-10 pointer-events-none font-display font-black text-3xl sm:text-4xl leading-none text-white select-none"
              style={{
                textShadow:
                  "0 2px 10px rgba(0,0,0,0.85), 2px 2px 0px rgba(29,22,17,0.9)",
              }}
            >
              {rank}
            </div>
          )}

          {/* Latest episode micro-pill on bottom-right */}
          {lastEp > 0 && (
            <div className="absolute bottom-2 right-2 z-10 pointer-events-none">
              <span className="px-1.5 py-0.5 rounded-md text-[10px] font-extrabold bg-black/75 text-white border border-white/15 backdrop-blur-xs tabular-nums">
                {t.common.epShort} {lastEp}
              </span>
            </div>
          )}
        </div>

        <div className="p-3 flex-1 flex flex-col justify-between gap-2">
          <div className="space-y-1">
            <h3 className="font-display font-extrabold text-[13px] sm:text-sm line-clamp-2 leading-snug group-hover:underline">
              {title}
            </h3>
            <p
              style={{ color: tokens.textSecondary }}
              className="text-xs font-medium truncate"
            >
              {t.common.by} {authorName}
            </p>
            {(genreLabel || hasSourceUrl) && (
              <div className="flex flex-wrap items-center gap-1 pt-0.5">
                {genreLabel && (
                  <span
                    style={{
                      backgroundColor: tokens.surfaceAlt,
                      color: tokens.textSecondary,
                      borderColor: tokens.border,
                    }}
                    className="px-1.5 py-0.5 rounded-md border text-[10px] font-bold truncate max-w-[115px]"
                  >
                    {genreLabel}
                  </span>
                )}
                {hasSourceUrl && (
                  <span className="px-1.5 py-0.5 rounded-md text-[10px] font-bold bg-[#FF6122]/15 text-[#FF6122]">
                    {isWattpad ? t.common.wattpad : t.common.reference}
                  </span>
                )}
              </div>
            )}
          </div>

          <div
            style={{
              color: tokens.textSecondary,
              borderColor: tokens.border,
            }}
            className="flex items-center justify-between text-xs font-semibold pt-2 border-t tabular-nums"
          >
            <span className="flex items-center gap-1">
              <Eye className="w-3.5 h-3.5 shrink-0" />
              <span>{formatNumber(views)}</span>
            </span>
            <span className="flex items-center gap-1">
              <Heart className="w-3.5 h-3.5 text-rose-500 shrink-0" />
              <span>{formatNumber(likes)}</span>
            </span>
          </div>
        </div>
      </Link>

      {actionSlot && (
        <div
          style={{ borderColor: tokens.border }}
          className="px-2.5 pb-2.5 pt-2 border-t"
        >
          {actionSlot}
        </div>
      )}
    </div>
  );
}
