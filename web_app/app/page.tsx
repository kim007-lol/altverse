"use client";

import React, { useEffect, useRef, useState } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import {
  Flame,
  Sparkles,
  Clock,
  BookOpen,
  ChevronLeft,
  ChevronRight,
  ChevronDown,
  ChevronUp,
  Smartphone,
  MessageSquare,
  LayoutGrid,
  Bell,
  Star,
  UserCheck,
  UserPlus,
  PenTool,
  Rocket,
  Zap,
  FolderPlus,
  Eye,
  Heart,
  Play,
} from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/layout/app-shell";
import { SeriesCard } from "@/components/shared/series-card";
import {
  AddToFolderModal,
  type FolderTargetSeries,
} from "@/components/shared/add-to-folder-modal";
import { extractContinueReadingTarget } from "@/lib/reader-logic";
import {
  apiGet,
  apiPost,
  applyMediaFallbackOnError,
  getCached,
  resolveMediaUrl,
} from "@/lib/api-client";
import { useAuthStore } from "@/lib/auth-store";
import { useThemeStore } from "@/lib/theme-store";
import { useTranslation } from "@/lib/use-translation";

type AuFormat = "all" | "modern" | "classic";
type ShelfTab = "latest" | "new" | "for_you";

export default function HomePage() {
  const router = useRouter();
  const { user } = useAuthStore();
  const tokens = useThemeStore((s) => s.tokens);
  const { t, formatCompactNumber } = useTranslation();

  const cachedFyp = getCached("reader/fyp");

  const extractList = (payload: any): any[] => {
    if (!payload) return [];
    if (Array.isArray(payload)) return payload;
    if (Array.isArray(payload.series)) return payload.series;
    if (Array.isArray(payload.trending)) return payload.trending;
    if (Array.isArray(payload.recommended)) return payload.recommended;
    if (Array.isArray(payload.featured)) return payload.featured;
    if (Array.isArray(payload.latest)) return payload.latest;
    if (Array.isArray(payload.new_releases)) return payload.new_releases;
    if (Array.isArray(payload.items)) return payload.items;
    if (Array.isArray(payload.data)) return payload.data;
    return [];
  };

  const fypData = cachedFyp?.data ?? {};
  const [fyp, setFyp] = useState<any>(fypData);
  const [selectedFormat, setSelectedFormat] = useState<AuFormat>("all");
  const [shelfTab, setShelfTab] = useState<ShelfTab>("latest");
  const [expandMobileTop10, setExpandMobileTop10] = useState(false);
  const [carouselIndex, setCarouselIndex] = useState(0);
  const [featuredPaused, setFeaturedPaused] = useState(false);
  const [prefersReducedMotion, setPrefersReducedMotion] = useState(false);
  const [followingAuthors, setFollowingAuthors] = useState<Set<number>>(
    new Set()
  );
  const [togglingAuthors, setTogglingAuthors] = useState<Set<number>>(
    new Set()
  );
  const [isLoading, setIsLoading] = useState(!cachedFyp?.data);
  const [folderTarget, setFolderTarget] = useState<FolderTargetSeries | null>(
    null
  );

  const touchStartX = useRef<number | null>(null);

  useEffect(() => {
    if (typeof window === "undefined" || !window.matchMedia) return;
    const mq = window.matchMedia("(prefers-reduced-motion: reduce)");
    setPrefersReducedMotion(mq.matches);
    const onChange = (e: MediaQueryListEvent) =>
      setPrefersReducedMotion(e.matches);
    mq.addEventListener?.("change", onChange);
    return () => mq.removeEventListener?.("change", onChange);
  }, []);

  useEffect(() => {
    let mounted = true;
    async function loadFyp() {
      setIsLoading(true);
      try {
        const res = await apiGet("reader/fyp");
        if (!mounted) return;

        if (res.success && res.data) {
          const d = res.data;
          if (Array.isArray(d.popular_authors)) {
            const initialFollowed = new Set<number>();
            d.popular_authors.forEach((a: any) => {
              if (a.is_following) initialFollowed.add(a.id);
            });
            setFollowingAuthors(initialFollowed);
          }
          const allItems = [
            ...(Array.isArray(d.featured) ? d.featured : []),
            ...(Array.isArray(d.trending) ? d.trending : []),
            ...(Array.isArray(d.recommended) ? d.recommended : []),
            ...(Array.isArray(d.latest) ? d.latest : []),
            ...(Array.isArray(d.new_releases) ? d.new_releases : []),
          ];
          const unique = Array.from(
            new Map(allItems.map((item: any) => [item.id, item])).values()
          );

          setFyp({
            ...d,
            featured:
              Array.isArray(d.featured) && d.featured.length > 0
                ? d.featured
                : unique.slice(0, 5),
            trending:
              Array.isArray(d.trending) && d.trending.length > 0
                ? d.trending
                : unique,
            recommended:
              Array.isArray(d.recommended) && d.recommended.length > 0
                ? d.recommended
                : unique,
            new_releases:
              Array.isArray(d.new_releases) && d.new_releases.length > 0
                ? d.new_releases
                : unique,
            latest:
              Array.isArray(d.latest) && d.latest.length > 0
                ? d.latest
                : unique,
          });
        } else {
          const fallback = await apiGet("series?per_page=24");
          if (mounted && fallback.success && fallback.data) {
            const items = Array.isArray(fallback.data)
              ? fallback.data
              : fallback.data.data || [];
            setFyp({
              featured: items.slice(0, 5),
              trending: items,
              recommended: items,
              new_releases: items,
              latest: items,
            });
          }
        }
      } finally {
        if (mounted) setIsLoading(false);
      }
    }
    loadFyp();
    return () => {
      mounted = false;
    };
  }, [user]);

  const filterByFormat = (list: any[]) => {
    if (!Array.isArray(list)) return [];
    const active = list.filter(
      (item) => item && !item.deleted_at && !item.series?.deleted_at
    );
    if (selectedFormat === "all") return active;
    return active.filter((item) => {
      const type = String(
        item?.au_type || item?.series?.au_type || "classic"
      ).toLowerCase();
      return type === selectedFormat;
    });
  };

  const fallbackList = extractList(fyp);
  const featuredRaw =
    Array.isArray(fyp?.featured) && fyp.featured.length > 0
      ? fyp.featured
      : Array.isArray(fyp?.trending) && fyp.trending.length > 0
      ? fyp.trending.slice(0, 5)
      : fallbackList.slice(0, 5);
  const featured = filterByFormat(featuredRaw);

  useEffect(() => {
    if (carouselIndex >= featured.length && featured.length > 0) {
      setCarouselIndex(0);
    }
  }, [featured.length, carouselIndex]);

  useEffect(() => {
    if (featured.length <= 1 || featuredPaused || prefersReducedMotion) return;
    const interval = setInterval(() => {
      setCarouselIndex((prev) => (prev + 1) % featured.length);
    }, 5500);
    return () => clearInterval(interval);
  }, [featured.length, featuredPaused, prefersReducedMotion]);

  const stepBanner = (delta: number) => {
    if (featured.length <= 1) return;
    setCarouselIndex(
      (prev) => (prev + delta + featured.length) % featured.length
    );
  };

  const handleToggleFollow = async (
    e: React.MouseEvent,
    authorId: number
  ) => {
    e.preventDefault();
    e.stopPropagation();
    if (!user) {
      toast.info(t.home.loginToFollowToast);
      router.push("/login");
      return;
    }
    if (user.role === "author") {
      toast.error(t.home.switchToReaderToFollowToast);
      return;
    }
    if (togglingAuthors.has(authorId)) return;

    setTogglingAuthors((prev) => new Set(prev).add(authorId));
    try {
      const isCurrentlyFollowing = followingAuthors.has(authorId);
      const res = await apiPost(`reader/follow/${authorId}/toggle`, {});
      if (res.success) {
        const nextState =
          res.data?.following !== undefined
            ? Boolean(res.data.following)
            : !isCurrentlyFollowing;

        setFollowingAuthors((prev) => {
          const next = new Set(prev);
          if (nextState) {
            next.add(authorId);
            toast.success(t.home.followedCreatorToast);
          } else {
            next.delete(authorId);
            toast.success(t.home.unfollowedCreatorToast);
          }
          return next;
        });
      } else {
        toast.error(res.message || t.home.followToggleFailedToast);
      }
    } finally {
      setTogglingAuthors((prev) => {
        const next = new Set(prev);
        next.delete(authorId);
        return next;
      });
    }
  };

  const continueReading = filterByFormat(fyp?.continue_reading || []);
  const trending = filterByFormat(
    Array.isArray(fyp?.trending) && fyp.trending.length > 0
      ? fyp.trending
      : fallbackList
  ).slice(0, 10);
  const popularAuthors = Array.isArray(fyp?.popular_authors)
    ? fyp.popular_authors
    : [];
  const recommended = filterByFormat(fyp?.recommended || []);
  const newReleases = filterByFormat(fyp?.new_releases || []);
  const latest = filterByFormat(fyp?.latest || []);

  const shelfItems =
    shelfTab === "latest"
      ? latest
      : shelfTab === "new"
      ? newReleases
      : recommended;

  const shelfViewAllHref =
    shelfTab === "for_you" ? "/search?sort=popular" : "/search?sort=latest";

  const activeFeatured = featured[carouselIndex] || featured[0];
  const activeCover = activeFeatured
    ? resolveMediaUrl(
        activeFeatured.cover_url ||
          activeFeatured.cover_image ||
          activeFeatured.thumbnail_url
      )
    : "";
  const activeAuType = String(
    activeFeatured?.au_type || "classic"
  ).toLowerCase();
  const activeGenres = Array.isArray(activeFeatured?.genres)
    ? activeFeatured.genres
    : [];
  const activeGenreLabel =
    typeof activeGenres[0] === "string"
      ? activeGenres[0]
      : activeGenres[0]?.name || activeFeatured?.genre || "";
  const activeAuthorName =
    activeFeatured?.author?.pen_name ||
    activeFeatured?.author?.display_name ||
    activeFeatured?.author?.name ||
    t.common.creatorAltverse;

  // Render a single comic-style ranked row for Top 10 Trending
  const renderRankedRow = (s: any, rank: number) => {
    const cover = resolveMediaUrl(
      s?.cover_url || s?.cover_image || s?.thumbnail_url
    );
    const auType = String(s?.au_type || "classic").toLowerCase();
    const authorName =
      s?.author?.pen_name ||
      s?.author?.display_name ||
      s?.author?.name ||
      s?.author_name ||
      t.common.creatorAltverse;
    const rawGenre = Array.isArray(s?.genres) ? s.genres[0] : s?.genre;
    const genreLabel =
      typeof rawGenre === "string" ? rawGenre : rawGenre?.name || "";
    const views = Number(s?.total_views ?? s?.views_count ?? 0);
    const likes = Number(s?.total_likes ?? s?.likes_count ?? 0);
    const lastEp = Number(s?.last_episode_number ?? s?.episodes_count ?? 0);

    const rankBadgeStyle =
      rank === 1
        ? "bg-amber-400 text-zinc-950 border-amber-500"
        : rank === 2
        ? "bg-slate-300 text-zinc-950 border-slate-400"
        : rank === 3
        ? "bg-amber-700 text-white border-amber-800"
        : "";

    return (
      <Link
        key={s.id ?? rank}
        href={`/series/${s.slug || s.id}`}
        className="pop-card hover-lift p-2.5 sm:p-3 flex items-center gap-3 group transition"
      >
        {/* Rank Column */}
        <div
          className={`w-8 h-8 sm:w-9 sm:h-9 rounded-xl border flex items-center justify-center font-display font-black text-sm shrink-0 tabular-nums ${rankBadgeStyle}`}
          style={
            rank > 3
              ? {
                  backgroundColor: tokens.surfaceAlt,
                  borderColor: tokens.border,
                  color: tokens.textSecondary,
                }
              : undefined
          }
        >
          {rank}
        </div>

        {/* Crisp 3:4 Cover Thumbnail */}
        <div
          style={{
            backgroundColor: tokens.surfaceAlt,
            borderColor: tokens.border,
          }}
          className="w-13 sm:w-14 aspect-[3/4] rounded-lg border overflow-hidden shrink-0"
        >
          {cover ? (
            <img
              src={cover}
              alt={s.title || t.common.untitled}
              loading={rank <= 4 ? "eager" : "lazy"}
              onError={(e) => applyMediaFallbackOnError(e.currentTarget)}
              className="w-full h-full object-cover group-hover:scale-105 transition-transform duration-300"
            />
          ) : (
            <div className="w-full h-full flex items-center justify-center opacity-50">
              <BookOpen className="w-4 h-4" />
            </div>
          )}
        </div>

        {/* Story Metadata */}
        <div className="min-w-0 flex-1 space-y-1">
          <div className="flex items-center gap-1.5 flex-wrap">
            <span
              style={{
                backgroundColor:
                  auType === "modern" ? tokens.accent : tokens.surfaceAlt,
                color: auType === "modern" ? "#ffffff" : tokens.textSecondary,
                borderColor:
                  auType === "modern" ? tokens.accent : tokens.border,
              }}
              className="px-1.5 py-0.5 rounded text-[9.5px] font-extrabold uppercase tracking-wider border inline-flex items-center gap-1"
            >
              {auType === "modern" ? (
                <Smartphone className="w-2.5 h-2.5" />
              ) : (
                <MessageSquare className="w-2.5 h-2.5" />
              )}
              <span>
                {auType === "modern" ? t.common.auModern : t.common.auClassic}
              </span>
            </span>
            {genreLabel && (
              <span
                style={{
                  backgroundColor: tokens.surfaceAlt,
                  color: tokens.textSecondary,
                  borderColor: tokens.border,
                }}
                className="px-1.5 py-0.5 rounded text-[9.5px] font-bold border truncate max-w-[100px]"
              >
                {genreLabel}
              </span>
            )}
            {lastEp > 0 && (
              <span
                style={{ color: tokens.accent }}
                className="text-[10px] font-extrabold tabular-nums"
              >
                {t.common.epShort} {lastEp}
              </span>
            )}
          </div>

          <h3 className="font-display font-extrabold text-sm leading-snug truncate group-hover:underline">
            {s.title || t.common.untitled}
          </h3>

          <div
            style={{ color: tokens.textSecondary }}
            className="flex items-center justify-between gap-2 text-xs"
          >
            <span className="truncate font-medium">
              {t.common.by} {authorName}
            </span>
            <div className="flex items-center gap-2.5 shrink-0 tabular-nums font-semibold">
              <span className="inline-flex items-center gap-1">
                <Eye className="w-3 h-3" />
                {formatCompactNumber(views)}
              </span>
              <span className="inline-flex items-center gap-1">
                <Heart className="w-3 h-3 text-rose-500" />
                {formatCompactNumber(likes)}
              </span>
            </div>
          </div>
        </div>
      </Link>
    );
  };

  return (
    <AppShell>
      <div className="space-y-7 sm:space-y-8">
        {/* Header: Home [AU] + Actions */}
        <div className="flex items-center justify-between gap-3.5">
          <div>
            <div className="flex items-center gap-2.5">
              <h1 className="font-display text-[clamp(1.35rem,2.4vw,1.85rem)] font-extrabold tracking-tight leading-none">
                {t.home.title}
              </h1>
              <span
                style={{
                  backgroundColor: tokens.accent,
                  color: "#ffffff",
                }}
                className="px-2 py-0.5 rounded-md text-[11px] font-black tracking-wider uppercase shadow-[2px_2px_0px_rgba(29,22,17,0.25)]"
              >
                AU
              </span>
            </div>
            <p
              style={{ color: tokens.textSecondary }}
              className="text-xs sm:text-[13px] mt-1"
            >
              {t.home.subtitle}
            </p>
          </div>

          <div className="flex items-center gap-2 shrink-0">
            <Link
              href="/missions"
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
              }}
              className="inline-flex min-h-11 px-3 rounded-xl border-[1.5px] text-amber-500 hover:opacity-85 transition items-center gap-1.5 text-xs font-bold shrink-0"
              title={t.home.missionsAndXp}
            >
              <Star className="w-4 h-4 fill-amber-400 text-amber-400" />
              <span className="hidden sm:inline">{t.home.missionsAndXp}</span>
            </Link>

            <Link
              href="/notifications"
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
              }}
              className="hidden lg:inline-flex min-h-11 min-w-11 rounded-xl border-[1.5px] hover:opacity-85 transition items-center justify-center shrink-0"
              title={t.home.notifications}
              aria-label={t.home.notifications}
            >
              <Bell className="w-4 h-4" />
            </Link>
          </div>
        </div>

        {/* AU Format Filter Pills */}
        <div className="flex items-center gap-2 overflow-x-auto pb-1 no-scrollbar select-none">
          {(
            [
              { key: "all", label: t.home.allFormats, icon: LayoutGrid },
              { key: "modern", label: t.home.auModernPill, icon: Smartphone },
              {
                key: "classic",
                label: t.home.auClassicPill,
                icon: MessageSquare,
              },
            ] as const
          ).map((pill) => {
            const Icon = pill.icon;
            const active = selectedFormat === pill.key;
            return (
              <button
                key={pill.key}
                type="button"
                onClick={() => setSelectedFormat(pill.key)}
                style={{
                  backgroundColor: active ? tokens.accent : tokens.surfaceAlt,
                  color: active ? "#ffffff" : tokens.textPrimary,
                  borderColor: active ? tokens.accent : tokens.border,
                }}
                className="min-h-10 px-3.5 py-2 rounded-xl border-[1.5px] text-xs font-extrabold inline-flex items-center gap-1.5 shrink-0 transition cursor-pointer"
              >
                <Icon className="w-3.5 h-3.5 shrink-0" />
                <span>{pill.label}</span>
              </button>
            );
          })}
        </div>

        {/* 1. Webtoon-Style Featured Hero Carousel Banner */}
        {isLoading && featured.length === 0 ? (
          <div
            style={{
              backgroundColor: tokens.surfaceAlt,
              borderColor: tokens.border,
            }}
            className="rounded-2xl border-[1.5px] min-h-[320px] sm:min-h-[340px] animate-pulse p-6 flex flex-col sm:flex-row items-end sm:items-center gap-6"
          >
            <div className="hidden sm:block w-48 aspect-[3/4] rounded-2xl bg-black/15 shrink-0" />
            <div className="flex-1 space-y-3 w-full">
              <div className="h-5 w-32 rounded-md bg-black/15" />
              <div className="h-8 w-3/4 rounded-lg bg-black/15" />
              <div className="h-4 w-full rounded bg-black/15" />
              <div className="h-11 w-40 rounded-xl bg-black/15 mt-2" />
            </div>
          </div>
        ) : featured.length > 0 && activeFeatured ? (
          <section
            aria-roledescription="carousel"
            aria-label={t.home.featuredBadge}
            style={{ borderColor: tokens.border }}
            className="relative overflow-hidden rounded-2xl border-[1.5px] shadow-[4px_4px_0px_rgba(29,22,17,0.28)] bg-[#14110f] text-white select-none"
            onPointerEnter={() => setFeaturedPaused(true)}
            onPointerLeave={() => setFeaturedPaused(false)}
            onFocusCapture={() => setFeaturedPaused(true)}
            onBlurCapture={(event) => {
              if (!event.currentTarget.contains(event.relatedTarget)) {
                setFeaturedPaused(false);
              }
            }}
            onTouchStart={(e) => {
              touchStartX.current = e.touches[0]?.clientX ?? null;
            }}
            onTouchEnd={(e) => {
              if (touchStartX.current === null) return;
              const endX = e.changedTouches[0]?.clientX ?? touchStartX.current;
              const delta = endX - touchStartX.current;
              touchStartX.current = null;
              if (Math.abs(delta) > 42) {
                stepBanner(delta < 0 ? 1 : -1);
              }
            }}
          >
            {activeCover && (
              <>
                <img
                  key={`bg-mob-${activeFeatured.id}`}
                  src={activeCover}
                  alt=""
                  aria-hidden="true"
                  fetchPriority="high"
                  onError={(e) => applyMediaFallbackOnError(e.currentTarget)}
                  className="sm:hidden absolute inset-0 w-full h-full object-cover object-top"
                />
                <img
                  key={`bg-desk-${activeFeatured.id}`}
                  src={activeCover}
                  alt=""
                  aria-hidden="true"
                  fetchPriority="high"
                  onError={(e) => applyMediaFallbackOnError(e.currentTarget)}
                  className="hidden sm:block absolute inset-0 w-full h-full object-cover scale-110 blur-xl opacity-50"
                />
              </>
            )}

            <div className="pointer-events-none absolute inset-0 bg-gradient-to-t from-[#120e0b] via-[#120e0b]/60 to-[#120e0b]/20 sm:bg-gradient-to-r sm:from-[#120e0b]/92 sm:via-[#120e0b]/72 sm:to-[#120e0b]/55" />

            {featured.length > 1 && (
              <>
                <button
                  type="button"
                  onClick={() => stepBanner(-1)}
                  aria-label={t.home.prevBanner}
                  className="hidden sm:flex absolute left-3 top-1/2 -translate-y-1/2 z-20 w-10 h-10 rounded-full bg-black/55 hover:bg-black/80 border border-white/20 text-white items-center justify-center backdrop-blur-xs transition cursor-pointer"
                >
                  <ChevronLeft className="w-5 h-5" />
                </button>
                <button
                  type="button"
                  onClick={() => stepBanner(1)}
                  aria-label={t.home.nextBanner}
                  className="hidden sm:flex absolute right-3 top-1/2 -translate-y-1/2 z-20 w-10 h-10 rounded-full bg-black/55 hover:bg-black/80 border border-white/20 text-white items-center justify-center backdrop-blur-xs transition cursor-pointer"
                >
                  <ChevronRight className="w-5 h-5" />
                </button>
              </>
            )}

            <div className="relative z-10 min-h-[340px] sm:min-h-[310px] md:min-h-[340px] flex flex-col justify-end sm:justify-center px-5 pt-28 pb-5 sm:px-16 sm:py-7">
              <div className="flex flex-col sm:flex-row items-start sm:items-center gap-6 lg:gap-8">
                {activeCover && (
                  <Link
                    href={`/series/${activeFeatured.slug || activeFeatured.id}`}
                    className="hidden sm:block w-40 md:w-48 lg:w-52 aspect-[3/4] rounded-2xl overflow-hidden border-2 border-white/25 shrink-0 shadow-[0_14px_34px_rgba(0,0,0,0.55)] hover:scale-[1.03] transition-transform duration-300 bg-black/30"
                  >
                    <img
                      src={activeCover}
                      alt={activeFeatured.title}
                      fetchPriority="high"
                      onError={(e) =>
                        applyMediaFallbackOnError(e.currentTarget)
                      }
                      className="w-full h-full object-cover"
                    />
                  </Link>
                )}

                <div className="flex-1 min-w-0 space-y-2.5 sm:space-y-3 max-w-2xl">
                  <div className="flex flex-wrap items-center gap-2">
                    <span
                      style={{ backgroundColor: tokens.accent }}
                      className="inline-flex items-center gap-1 px-2.5 py-1 rounded-md text-[10px] font-black uppercase tracking-wider text-white shadow-xs"
                    >
                      <Sparkles className="w-3 h-3" />
                      <span>{t.home.featuredBadge}</span>
                    </span>

                    <span className="inline-flex items-center gap-1 px-2.5 py-1 rounded-md text-[10px] font-extrabold uppercase tracking-wider bg-white/15 border border-white/20 text-white backdrop-blur-xs">
                      {activeAuType === "modern" ? (
                        <>
                          <Smartphone className="w-3 h-3" />
                          <span>{t.common.auModern}</span>
                        </>
                      ) : (
                        <>
                          <MessageSquare className="w-3 h-3" />
                          <span>{t.common.auClassic}</span>
                        </>
                      )}
                    </span>

                    {activeGenreLabel && (
                      <span className="px-2.5 py-1 rounded-md text-[10px] font-bold bg-black/50 border border-white/15 text-white/90">
                        {activeGenreLabel}
                      </span>
                    )}
                  </div>

                  <Link
                    href={`/series/${activeFeatured.slug || activeFeatured.id}`}
                    className="block group"
                  >
                    <h2 className="font-display text-xl sm:text-2xl lg:text-3xl font-black leading-tight text-white line-clamp-2 group-hover:underline drop-shadow-xs">
                      {activeFeatured.title}
                    </h2>
                  </Link>

                  <div className="flex flex-wrap items-center gap-x-4 gap-y-1 text-xs font-semibold text-white/80">
                    <span>
                      {t.common.by} {activeAuthorName}
                    </span>
                    <span className="inline-flex items-center gap-1 tabular-nums">
                      <Eye className="w-3.5 h-3.5" />
                      {formatCompactNumber(
                        Number(
                          activeFeatured.total_views ??
                            activeFeatured.views_count ??
                            0
                        )
                      )}
                    </span>
                    <span className="inline-flex items-center gap-1 tabular-nums">
                      <Heart className="w-3.5 h-3.5 text-rose-400" />
                      {formatCompactNumber(
                        Number(
                          activeFeatured.total_likes ??
                            activeFeatured.likes_count ??
                            0
                        )
                      )}
                    </span>
                    {Number(
                      activeFeatured.episodes_count ??
                        activeFeatured.last_episode_number ??
                        0
                    ) > 0 && (
                      <span className="tabular-nums">
                        {Number(
                          activeFeatured.episodes_count ??
                            activeFeatured.last_episode_number
                        )}{" "}
                        {t.home.episodesShort}
                      </span>
                    )}
                  </div>

                  <p className="text-xs sm:text-sm text-white/85 line-clamp-2 leading-relaxed max-w-xl">
                    {activeFeatured.synopsis ||
                      activeFeatured.description ||
                      t.home.featuredFallbackDesc}
                  </p>

                  <div className="pt-1.5 flex flex-wrap items-center gap-2.5">
                    <Link
                      href={`/series/${activeFeatured.slug || activeFeatured.id}`}
                      className="pop-btn-primary min-h-11 px-5 py-2.5 text-xs sm:text-sm inline-flex items-center gap-2"
                    >
                      <BookOpen className="w-4 h-4" />
                      <span>{t.home.readNow}</span>
                    </Link>

                    <button
                      type="button"
                      onClick={() =>
                        setFolderTarget({
                          id: Number(activeFeatured.id),
                          title: String(
                            activeFeatured.title || t.common.untitled
                          ),
                          cover_url: activeFeatured.cover_url,
                          cover_image: activeFeatured.cover_image,
                        })
                      }
                      className="min-h-11 px-4 py-2.5 rounded-xl bg-white/15 hover:bg-white/25 border border-white/25 text-white text-xs font-extrabold inline-flex items-center gap-1.5 backdrop-blur-xs transition cursor-pointer"
                    >
                      <FolderPlus className="w-4 h-4" />
                      <span>{t.home.saveToFolderBtn}</span>
                    </button>
                  </div>
                </div>
              </div>

              {featured.length > 1 && (
                <div className="flex items-center justify-center sm:justify-start sm:pl-[calc(theme(spacing.40)+theme(spacing.6))] md:pl-[calc(theme(spacing.48)+theme(spacing.6))] lg:pl-[calc(theme(spacing.52)+theme(spacing.8))] gap-1.5 pt-4">
                  {featured.map((item: any, idx: number) => {
                    const isCurrent = carouselIndex === idx;
                    return (
                      <button
                        key={item.id ?? idx}
                        type="button"
                        onClick={() => setCarouselIndex(idx)}
                        aria-label={`${t.home.goToBanner} ${idx + 1}`}
                        aria-current={isCurrent ? "true" : undefined}
                        className="py-2 px-0.5 flex items-center cursor-pointer"
                      >
                        <span
                          style={{
                            backgroundColor: isCurrent
                              ? tokens.accent
                              : "rgba(255,255,255,0.45)",
                          }}
                          className={`block h-2 rounded-full transition-all ${
                            isCurrent ? "w-7" : "w-2"
                          }`}
                        />
                      </button>
                    );
                  })}
                </div>
              )}
            </div>
          </section>
        ) : null}

        {/* 2. Continue Reading Strip (Slim, up to 3 recent reads) */}
        {continueReading.length > 0 && (
          <section className="space-y-3">
            <div className="flex items-center justify-between gap-2">
              <h2 className="font-display text-[clamp(1.05rem,1.8vw,1.3rem)] font-black flex items-center gap-2">
                <Clock
                  style={{ color: tokens.accent }}
                  className="w-5 h-5 shrink-0"
                />
                <span>{t.home.continueReading}</span>
              </h2>
              <Link
                href="/library"
                style={{ color: tokens.accent }}
                className="text-xs font-extrabold hover:underline inline-flex items-center gap-1 shrink-0"
              >
                <span>{t.home.viewLibrary}</span>
                <ChevronRight className="w-3.5 h-3.5" />
              </Link>
            </div>

            <div className="grid grid-cols-1 md:grid-cols-3 gap-3.5">
              {continueReading.slice(0, 3).map((item: any, idx: number) => {
                const { href, label, progress } =
                  extractContinueReadingTarget(item);
                const cover = resolveMediaUrl(
                  item.cover_url || item.cover_image || item.series?.cover_url
                );
                return (
                  <Link
                    key={item.series_id ?? item.id ?? idx}
                    href={href}
                    className="pop-card hover-lift p-3 flex items-center gap-3.5 transition"
                  >
                    <div
                      style={{
                        borderColor: tokens.border,
                        backgroundColor: tokens.surfaceAlt,
                      }}
                      className="w-14 h-20 rounded-xl overflow-hidden border-[1.5px] shrink-0"
                    >
                      {cover ? (
                        <img
                          src={cover}
                          alt={item.title || t.common.series}
                          onError={(e) =>
                            applyMediaFallbackOnError(e.currentTarget)
                          }
                          className="w-full h-full object-cover"
                        />
                      ) : (
                        <div className="w-full h-full flex items-center justify-center opacity-50">
                          <BookOpen className="w-5 h-5" />
                        </div>
                      )}
                    </div>
                    <div className="min-w-0 flex-1 space-y-1">
                      <div className="font-display font-extrabold text-sm truncate">
                        {item.title}
                      </div>
                      <div
                        style={{ color: tokens.textSecondary }}
                        className="text-xs font-semibold truncate"
                      >
                        {label}
                      </div>
                      <div className="flex items-center gap-2 pt-0.5">
                        <div
                          style={{ backgroundColor: tokens.surfaceAlt }}
                          className="flex-1 h-2 rounded-full overflow-hidden border border-black/10"
                        >
                          <div
                            className="h-full rounded-full transition-all"
                            style={{
                              width: `${Math.max(6, progress)}%`,
                              backgroundColor: tokens.accent,
                            }}
                          />
                        </div>
                        <span
                          style={{ color: tokens.textSecondary }}
                          className="text-[11px] font-extrabold tabular-nums"
                        >
                          {Math.round(progress)}%
                        </span>
                      </div>
                    </div>
                    <span
                      style={{
                        backgroundColor: tokens.accent,
                        color: "#ffffff",
                      }}
                      className="px-3 py-2 rounded-xl text-xs font-extrabold inline-flex items-center gap-1 shrink-0"
                    >
                      <Play className="w-3 h-3 fill-current" />
                      <span>{t.home.continueBtn}</span>
                    </span>
                  </Link>
                );
              })}
            </div>
          </section>
        )}

        {/* 3. Top 10 Trending - Comic/Webtoon Multi-Row Ranked Chart (2x5 Desktop, Expandable Vertical List Mobile) */}
        <section className="space-y-3.5">
          <div className="flex items-center justify-between gap-2">
            <h2 className="font-display text-[clamp(1.05rem,1.8vw,1.3rem)] font-black flex items-center gap-2">
              <Flame className="w-5 h-5 text-amber-500 shrink-0" />
              <span>{t.home.topTenTitle}</span>
            </h2>
            <Link
              href="/search?sort=trending"
              style={{ color: tokens.accent }}
              className="text-xs font-extrabold hover:underline inline-flex items-center gap-1 shrink-0"
            >
              <span>{t.home.viewAll}</span>
              <ChevronRight className="w-3.5 h-3.5" />
            </Link>
          </div>

          {isLoading && trending.length === 0 ? (
            <div className="grid grid-cols-1 md:grid-cols-2 gap-3">
              {Array.from({ length: 6 }).map((_, i) => (
                <div
                  key={i}
                  style={{
                    backgroundColor: tokens.surfaceAlt,
                    borderColor: tokens.border,
                  }}
                  className="h-24 rounded-2xl border-[1.5px] animate-pulse"
                />
              ))}
            </div>
          ) : trending.length > 0 ? (
            <>
              {/* Desktop: 2 Vertical Columns (#1-#5 Left, #6-#10 Right) */}
              <div className="hidden md:grid md:grid-cols-2 gap-3.5 items-start">
                <div className="space-y-3">
                  {trending
                    .slice(0, 5)
                    .map((s: any, idx: number) => renderRankedRow(s, idx + 1))}
                </div>
                {trending.length > 5 && (
                  <div className="space-y-3">
                    {trending
                      .slice(5, 10)
                      .map((s: any, idx: number) =>
                        renderRankedRow(s, idx + 6)
                      )}
                  </div>
                )}
              </div>

              {/* Mobile: Vertical Ranked List (#1-#5 + Expand #6-#10) */}
              <div className="md:hidden space-y-2.5">
                {(expandMobileTop10 ? trending : trending.slice(0, 5)).map(
                  (s: any, idx: number) => renderRankedRow(s, idx + 1)
                )}
                {trending.length > 5 && (
                  <button
                    type="button"
                    onClick={() => setExpandMobileTop10((v) => !v)}
                    className="pop-btn-outline w-full min-h-11 py-2.5 px-4 text-xs inline-flex items-center justify-center gap-1.5 cursor-pointer"
                  >
                    {expandMobileTop10 ? (
                      <>
                        <ChevronUp className="w-4 h-4" />
                        <span>{t.home.showFewerRanks}</span>
                      </>
                    ) : (
                      <>
                        <ChevronDown className="w-4 h-4" />
                        <span>{t.home.showMoreRanks}</span>
                      </>
                    )}
                  </button>
                )}
              </div>
            </>
          ) : (
            <div
              style={{
                backgroundColor: tokens.surface,
                borderColor: tokens.border,
                color: tokens.textSecondary,
              }}
              className="p-8 rounded-2xl border-[1.5px] text-center text-xs"
            >
              {t.home.noTrendingForFormat}
            </div>
          )}
        </section>

        {/* 4. Story Shelf - Unified Tabbed Multi-Row Comic Grid (Latest / New Releases / For You) */}
        <section className="space-y-4">
          <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
            <div className="flex items-center gap-3 flex-wrap">
              <h2 className="font-display text-[clamp(1.05rem,1.8vw,1.3rem)] font-black flex items-center gap-2">
                <BookOpen
                  style={{ color: tokens.accent }}
                  className="w-5 h-5 shrink-0"
                />
                <span>{t.home.discoverCatalog}</span>
              </h2>

              <div className="flex items-center gap-1.5 overflow-x-auto no-scrollbar">
                {(
                  [
                    { key: "latest", label: t.home.latestUpdates, icon: Zap },
                    {
                      key: "new",
                      label: t.home.newReleases,
                      icon: Sparkles,
                    },
                    { key: "for_you", label: t.home.forYou, icon: Rocket },
                  ] as const
                ).map((tab) => {
                  const Icon = tab.icon;
                  const active = shelfTab === tab.key;
                  return (
                    <button
                      key={tab.key}
                      type="button"
                      onClick={() => setShelfTab(tab.key)}
                      style={{
                        backgroundColor: active
                          ? tokens.accent
                          : tokens.surfaceAlt,
                        color: active ? "#ffffff" : tokens.textPrimary,
                        borderColor: active ? tokens.accent : tokens.border,
                      }}
                      className="min-h-9 px-3 py-1.5 rounded-xl border text-xs font-extrabold inline-flex items-center gap-1.5 shrink-0 cursor-pointer transition"
                    >
                      <Icon className="w-3.5 h-3.5 shrink-0" />
                      <span>{tab.label}</span>
                    </button>
                  );
                })}
              </div>
            </div>

            <Link
              href={shelfViewAllHref}
              style={{ color: tokens.accent }}
              className="text-xs font-extrabold hover:underline inline-flex items-center gap-1 shrink-0 self-start sm:self-auto"
            >
              <span>{t.home.viewAll}</span>
              <ChevronRight className="w-3.5 h-3.5" />
            </Link>
          </div>

          {isLoading && shelfItems.length === 0 ? (
            <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 lg:grid-cols-5 gap-3.5 sm:gap-4">
              {Array.from({ length: 10 }).map((_, i) => (
                <div
                  key={i}
                  style={{
                    backgroundColor: tokens.surfaceAlt,
                    borderColor: tokens.border,
                  }}
                  className="rounded-2xl border-[1.5px] aspect-[3/4] animate-pulse"
                />
              ))}
            </div>
          ) : shelfItems.length > 0 ? (
            <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 lg:grid-cols-5 gap-3.5 sm:gap-4">
              {shelfItems.slice(0, 10).map((s: any, idx: number) => (
                <SeriesCard key={s.id} series={s} priority={idx < 2} />
              ))}
            </div>
          ) : (
            <div
              style={{
                backgroundColor: tokens.surface,
                borderColor: tokens.border,
                color: tokens.textSecondary,
              }}
              className="p-8 rounded-2xl border-[1.5px] text-center text-xs"
            >
              {t.home.noStoriesForTab}
            </div>
          )}
        </section>

        {/* 5. Popular Creators */}
        {(popularAuthors.length > 0 || isLoading) && (
          <section className="space-y-3">
            <div className="flex items-center justify-between gap-2">
              <h2 className="font-display text-[clamp(1.05rem,1.8vw,1.3rem)] font-black flex items-center gap-2">
                <PenTool
                  style={{ color: tokens.accent }}
                  className="w-5 h-5 shrink-0"
                />
                <span>{t.home.popularAuthors}</span>
              </h2>
              <Link
                href="/leaderboard?tab=authors"
                style={{ color: tokens.accent }}
                className="text-xs font-extrabold hover:underline inline-flex items-center gap-1 shrink-0"
              >
                <span>{t.home.authorRankings}</span>
                <ChevronRight className="w-3.5 h-3.5" />
              </Link>
            </div>

            {isLoading && popularAuthors.length === 0 ? (
              <div className="grid grid-cols-2 sm:grid-cols-3 lg:grid-cols-6 gap-3.5">
                {Array.from({ length: 6 }).map((_, i) => (
                  <div
                    key={i}
                    style={{
                      backgroundColor: tokens.surfaceAlt,
                      borderColor: tokens.border,
                    }}
                    className="rounded-2xl border-[1.5px] h-44 animate-pulse"
                  />
                ))}
              </div>
            ) : (
              <div className="flex gap-3.5 overflow-x-auto pb-2 snap-x snap-mandatory no-scrollbar lg:grid lg:grid-cols-6 lg:overflow-visible lg:pb-0">
                {popularAuthors.slice(0, 6).map((author: any) => {
                  const penName =
                    author.pen_name ||
                    author.name ||
                    author.username ||
                    t.common.creatorFallback;
                  const isFollowing = followingAuthors.has(author.id);
                  const isBusy = togglingAuthors.has(author.id);

                  return (
                    <Link
                      key={author.id}
                      href={`/author-profile/${author.id}`}
                      className="pop-card hover-lift p-4 flex flex-col items-center text-center justify-between gap-3 w-44 lg:w-auto shrink-0 snap-start transition"
                    >
                      <div className="flex flex-col items-center gap-2.5 w-full">
                        <div
                          style={{
                            borderColor: tokens.border,
                            backgroundColor: tokens.surfaceAlt,
                          }}
                          className="w-16 h-16 rounded-full border-[1.5px] overflow-hidden shadow-[2px_2px_0px_rgba(29,22,17,0.2)]"
                        >
                          {author.avatar_url ? (
                            <img
                              src={resolveMediaUrl(author.avatar_url)}
                              alt={penName}
                              onError={(e) =>
                                applyMediaFallbackOnError(e.currentTarget)
                              }
                              className="w-full h-full object-cover"
                            />
                          ) : (
                            <div
                              style={{
                                backgroundColor: tokens.accent,
                                color: "#ffffff",
                              }}
                              className="w-full h-full flex items-center justify-center font-black text-lg"
                            >
                              {penName.charAt(0).toUpperCase()}
                            </div>
                          )}
                        </div>

                        <div className="space-y-0.5 min-w-0 w-full">
                          <div className="font-display font-extrabold text-xs sm:text-sm truncate">
                            {penName}
                          </div>
                          <div
                            style={{ color: tokens.textSecondary }}
                            className="text-xs font-semibold uppercase tracking-wider truncate"
                          >
                            {author.author_tier || t.common.creatorFallback}
                          </div>
                        </div>
                      </div>

                      {user?.role !== "author" && user?.id !== author.id ? (
                        <button
                          type="button"
                          onClick={(e) => handleToggleFollow(e, author.id)}
                          disabled={isBusy}
                          style={{
                            backgroundColor: isFollowing
                              ? tokens.surfaceAlt
                              : tokens.accent,
                            color: isFollowing ? tokens.textPrimary : "#ffffff",
                            borderColor: tokens.border,
                          }}
                          className="w-full min-h-10 py-2 px-3 rounded-xl border text-xs font-extrabold inline-flex items-center justify-center gap-1.5 cursor-pointer transition"
                        >
                          {isFollowing ? (
                            <>
                              <UserCheck className="w-3.5 h-3.5 text-emerald-500" />
                              <span>{t.home.following}</span>
                            </>
                          ) : (
                            <>
                              <UserPlus className="w-3.5 h-3.5" />
                              <span>{t.home.follow}</span>
                            </>
                          )}
                        </button>
                      ) : (
                        <div
                          style={{
                            backgroundColor: tokens.surfaceAlt,
                            color: tokens.textSecondary,
                            borderColor: tokens.border,
                          }}
                          className="w-full min-h-10 py-2 px-3 rounded-xl border text-xs font-bold flex items-center justify-center"
                        >
                          {user?.id === author.id
                            ? t.home.yourProfile
                            : t.home.viewWorks}
                        </div>
                      )}
                    </Link>
                  );
                })}
              </div>
            )}
          </section>
        )}
      </div>

      <AddToFolderModal
        open={Boolean(folderTarget)}
        onClose={() => setFolderTarget(null)}
        series={folderTarget}
      />
    </AppShell>
  );
}
