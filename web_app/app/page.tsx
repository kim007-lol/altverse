"use client";

import React, { useEffect, useState, useRef } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import {
  Flame,
  Sparkles,
  Clock,
  BookOpen,
  ChevronRight,
  ChevronLeft,
  Compass,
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
} from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/layout/app-shell";
import { SeriesCard } from "@/components/shared/series-card";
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

type AuFormat = "all" | "modern" | "classic";

export default function HomePage() {
  const router = useRouter();
  const { user, refreshProfile } = useAuthStore();
  const tokens = useThemeStore((s) => s.tokens);

  const cachedFyp = getCached("reader/fyp");
  const cachedPublicSeries = getCached("series");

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
  const [carouselIndex, setCarouselIndex] = useState(0);
  const [followingAuthors, setFollowingAuthors] = useState<Set<number>>(new Set());
  const [togglingAuthors, setTogglingAuthors] = useState<Set<number>>(new Set());
  const [isLoading, setIsLoading] = useState(!cachedFyp?.data);

  useEffect(() => {
    let mounted = true;
    async function loadFyp() {
      setIsLoading(true);
      try {
        // reader/fyp is public/optional-auth and returns full structured discovery sections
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
            ...(Array.isArray(d.trending) ? d.trending : []),
            ...(Array.isArray(d.recommended) ? d.recommended : []),
            ...(Array.isArray(d.latest) ? d.latest : []),
            ...(Array.isArray(d.featured) ? d.featured : []),
            ...(Array.isArray(d.new_releases) ? d.new_releases : []),
          ];
          const unique = Array.from(
            new Map(allItems.map((item: any) => [item.id, item])).values()
          );

          setFyp({
            ...d,
            trending:
              Array.isArray(d.trending) && d.trending.length > 0
                ? d.trending
                : unique,
            recommended:
              Array.isArray(d.recommended) && d.recommended.length > 0
                ? d.recommended
                : unique,
            latest:
              Array.isArray(d.latest) && d.latest.length > 0
                ? d.latest
                : unique,
            featured:
              Array.isArray(d.featured) && d.featured.length > 0
                ? d.featured
                : unique.slice(0, 5),
          });
        } else {
          // Fallback to general series list
          const fallback = await apiGet("series?per_page=24");
          if (mounted && fallback.success && fallback.data) {
            const items = Array.isArray(fallback.data)
              ? fallback.data
              : fallback.data.data || [];
            setFyp({
              featured: items.slice(0, 5),
              trending: items,
              recommended: items,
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

  // Featured Carousel auto-tick (5s)
  const [featuredPaused, setFeaturedPaused] = useState(false);
  const featured = Array.isArray(fyp?.featured)
    ? fyp.featured
    : Array.isArray(fyp?.trending)
    ? fyp.trending
    : extractList(fyp).slice(0, 5);

  useEffect(() => {
    if (featured.length <= 1 || featuredPaused) return;
    const interval = setInterval(() => {
      setCarouselIndex((prev) => (prev + 1) % featured.length);
    }, 5000);
    return () => clearInterval(interval);
  }, [featured.length, featuredPaused]);

  const filterByFormat = (list: any[]) => {
    if (!Array.isArray(list)) return [];
    const active = list.filter(
      (item) => item && !item.deleted_at && !item.series?.deleted_at
    );
    if (selectedFormat === "all") return active;
    return active.filter((item) => {
      const type = String(item?.au_type || item?.series?.au_type || "classic").toLowerCase();
      return type === selectedFormat;
    });
  };

  const handleToggleFollow = async (e: React.MouseEvent, authorId: number) => {
    e.preventDefault();
    e.stopPropagation();
    if (!user) {
      toast.info("Silakan masuk untuk mengikuti kreator ini");
      router.push("/login");
      return;
    }
    if (user.role === "author") {
      toast.error("Beralih ke mode Reader untuk mengikuti kreator.");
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
            toast.success("Berhasil mengikuti kreator!");
          } else {
            next.delete(authorId);
            toast.success("Berhenti mengikuti kreator");
          }
          return next;
        });
      } else {
        toast.error(res.message || "Gagal mengubah status ikuti");
      }
    } finally {
      setTogglingAuthors((prev) => {
        const next = new Set(prev);
        next.delete(authorId);
        return next;
      });
    }
  };

  const fallbackList = extractList(fyp);
  const continueReading = filterByFormat(fyp?.continue_reading || []);
  const trending = filterByFormat(
    Array.isArray(fyp?.trending) && fyp.trending.length > 0
      ? fyp.trending
      : fallbackList
  );
  const popularAuthors = Array.isArray(fyp?.popular_authors) ? fyp.popular_authors : [];
  const recommended = filterByFormat(
    Array.isArray(fyp?.recommended) && fyp.recommended.length > 0
      ? fyp.recommended
      : fallbackList.slice(0, 6)
  );
  const newReleases = filterByFormat(fyp?.new_releases || []);
  const latest = filterByFormat(
    Array.isArray(fyp?.latest) && fyp.latest.length > 0
      ? fyp.latest
      : fallbackList
  );

  const activeFeatured = featured[carouselIndex] || featured[0];

  return (
    <AppShell>
      <div className="space-y-6">
        {/* ─── Header: Home [AU] + Actions ─── */}
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-4">
          <div>
            <div className="flex items-center gap-2.5">
              <h1 className="font-display text-2xl font-extrabold tracking-tight">
                Home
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
            <p style={{ color: tokens.textSecondary }} className="text-xs mt-0.5">
              Find your next favorite AU story
            </p>
          </div>

          <div className="flex items-center gap-2">
            <Link
              href="/missions"
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
              }}
              className="p-2 rounded-xl border-[1.5px] text-amber-500 hover:opacity-80 transition flex items-center gap-1.5 text-xs font-bold"
              title="Misi & Hadiah XP"
            >
              <Star className="w-4 h-4 fill-amber-400 text-amber-400" />
              <span className="hidden sm:inline">Misi & XP</span>
            </Link>

            <Link
              href="/notifications"
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
              }}
              className="p-2 rounded-xl border-[1.5px] hover:opacity-80 transition relative"
              title="Notifikasi"
            >
              <Bell className="w-4 h-4" />
            </Link>
          </div>
        </div>

        {/* ─── AU Format Filter Pills ─── */}
        <div className="flex items-center gap-2 overflow-x-auto pb-1 no-scrollbar select-none">
          <button
            onClick={() => setSelectedFormat("all")}
            style={{
              backgroundColor:
                selectedFormat === "all" ? tokens.accent : tokens.surfaceAlt,
              color: selectedFormat === "all" ? "#ffffff" : tokens.textPrimary,
              borderColor: tokens.border,
            }}
            className="px-3.5 py-1.5 rounded-lg border-[1.5px] text-xs font-extrabold flex items-center gap-1.5 shrink-0 transition cursor-pointer"
          >
            <LayoutGrid className="w-3.5 h-3.5" />
            <span>SEMUA FORMAT</span>
          </button>

          <button
            onClick={() => setSelectedFormat("modern")}
            style={{
              backgroundColor:
                selectedFormat === "modern" ? tokens.accent : tokens.surfaceAlt,
              color:
                selectedFormat === "modern" ? "#ffffff" : tokens.textPrimary,
              borderColor: tokens.border,
            }}
            className="px-3.5 py-1.5 rounded-lg border-[1.5px] text-xs font-extrabold flex items-center gap-1.5 shrink-0 transition cursor-pointer"
          >
            <Smartphone className="w-3.5 h-3.5" />
            <span>AU MODERN (SIMULASI HP)</span>
          </button>

          <button
            onClick={() => setSelectedFormat("classic")}
            style={{
              backgroundColor:
                selectedFormat === "classic" ? tokens.accent : tokens.surfaceAlt,
              color:
                selectedFormat === "classic" ? "#ffffff" : tokens.textPrimary,
              borderColor: tokens.border,
            }}
            className="px-3.5 py-1.5 rounded-lg border-[1.5px] text-xs font-extrabold flex items-center gap-1.5 shrink-0 transition cursor-pointer"
          >
            <MessageSquare className="w-3.5 h-3.5" />
            <span>AU KLASIK (THREAD & CHAT)</span>
          </button>
        </div>

        {/* ─── Featured Carousel ─── */}
        {featured.length > 0 && activeFeatured && (
          <div key={activeFeatured.id} className="pop-card relative overflow-hidden p-6 sm:p-8 flex flex-col justify-between min-h-[250px] shadow-[4px_4px_0px_rgba(29,22,17,0.25)]" onPointerEnter={() => setFeaturedPaused(true)} onPointerLeave={() => setFeaturedPaused(false)} onFocusCapture={() => setFeaturedPaused(true)} onBlurCapture={(event) => { if (!event.currentTarget.contains(event.relatedTarget)) setFeaturedPaused(false); }}>
            <div className="flex flex-col sm:flex-row items-start sm:items-center justify-between gap-6 z-10">
              <div className="space-y-3 max-w-xl">
                <span
                  style={{
                    backgroundColor: tokens.accent,
                    color: "#ffffff",
                  }}
                  className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-md text-[10.5px] font-black uppercase tracking-wider"
                >
                  <Sparkles className="w-3.5 h-3.5" />
                  <span>★ FEATURED</span>
                </span>

                <h2 className="font-display text-2xl sm:text-3xl font-black leading-tight">
                  {activeFeatured.title}
                </h2>

                <p
                  style={{ color: tokens.textSecondary }}
                  className="text-xs sm:text-sm line-clamp-3 leading-relaxed"
                >
                  {activeFeatured.synopsis ||
                    activeFeatured.description ||
                    "Selami kisah seru Alternate Universe dengan pengalaman membaca interaktif di Altverse."}
                </p>

                <div className="pt-2 flex items-center gap-3">
                  <Link
                    href={`/series/${activeFeatured.id}`}
                    className="pop-btn-primary px-5 py-2.5 text-xs inline-flex items-center gap-2"
                  >
                    <BookOpen className="w-4 h-4" />
                    <span>Baca Sekarang</span>
                  </Link>

                  <span
                    style={{
                      backgroundColor: tokens.surfaceAlt,
                      borderColor: tokens.border,
                    }}
                    className="px-3 py-1.5 rounded-lg border text-xs font-bold"
                  >
                    oleh {activeFeatured.author?.pen_name || activeFeatured.author?.name || "Kreator Altverse"}
                  </span>
                </div>
              </div>

              {(activeFeatured.cover_url || activeFeatured.cover_image) && (
                <Link
                  href={`/series/${activeFeatured.id}`}
                  className="w-28 sm:w-36 aspect-[3/4] rounded-xl overflow-hidden border-[1.5px] shrink-0 shadow-[3px_3px_0px_rgba(29,22,17,0.3)] hover:scale-105 transition"
                  style={{ borderColor: tokens.border }}
                >
                  <img
                    src={resolveMediaUrl(
                      activeFeatured.cover_url || activeFeatured.cover_image
                    )}
                    alt={activeFeatured.title}
                    className="w-full h-full object-cover"
                  />
                </Link>
              )}
            </div>

            {/* Dots indicator */}
            {featured.length > 1 && (
              <div className="flex items-center justify-center gap-2 pt-5 z-10">
                {featured.map((_: any, idx: number) => (
                  <button
                    key={idx}
                    onClick={() => setCarouselIndex(idx)}
                    style={{
                      backgroundColor:
                        carouselIndex === idx ? tokens.accent : tokens.border,
                    }}
                    className={`h-2 rounded-full transition-all cursor-pointer ${
                      carouselIndex === idx ? "w-6" : "w-2 opacity-50"
                    }`}
                  />
                ))}
              </div>
            )}
          </div>
        )}

        {/* ─── Continue Reading ─── */}
        {continueReading.length > 0 && (
          <section className="space-y-3">
            <div className="flex items-center justify-between">
              <h2 className="font-display text-lg font-black flex items-center gap-2">
                <Clock style={{ color: tokens.accent }} className="w-5 h-5" />
                <span>Continue Reading</span>
              </h2>
              <Link
                href="/library"
                style={{ color: tokens.accent }}
                className="text-xs font-bold hover:underline flex items-center gap-1"
              >
                <span>Lihat Pustaka</span>
                <ChevronRight className="w-3.5 h-3.5" />
              </Link>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
              {continueReading.map((item: any, idx: number) => {
                const { href, label, progress } = extractContinueReadingTarget(item);
                return (
                  <Link
                    key={item.series_id ?? item.id ?? idx}
                    href={href}
                    className="pop-card p-3.5 flex items-center gap-3.5 hover:scale-[1.01] transition"
                  >
                    <div
                      style={{ borderColor: tokens.border }}
                      className="w-14 h-18 rounded-lg overflow-hidden border-[1.5px] shrink-0 bg-zinc-200"
                    >
                      <img
                        src={resolveMediaUrl(item.cover_url || item.cover_image)}
                        alt={item.title}
                        onError={(e) => {
                          applyMediaFallbackOnError(e.currentTarget);
                        }}
                        className="w-full h-full object-cover"
                      />
                    </div>
                    <div className="min-w-0 flex-1 space-y-1">
                      <div className="font-display font-extrabold text-xs truncate">
                        {item.title}
                      </div>
                      <div
                        style={{ color: tokens.textSecondary }}
                        className="text-[11px] truncate"
                      >
                        {label}
                      </div>
                      {/* Reading progress bar */}
                      <div className="w-full h-1.5 bg-zinc-300 rounded-full overflow-hidden mt-1.5">
                        <div
                          className="h-full rounded-full"
                          style={{
                            width: `${progress}%`,
                            backgroundColor: tokens.accent,
                          }}
                        />
                      </div>
                    </div>
                  </Link>
                );
              })}
            </div>
          </section>
        )}

        {/* ─── Trending Now ─── */}
        <section className="space-y-3">
          <div className="flex items-center justify-between">
            <h2 className="font-display text-lg font-black flex items-center gap-2">
              <Flame className="w-5 h-5 text-amber-500" />
              <span>Trending Now</span>
            </h2>
            <Link
              href="/search?sort=trending"
              style={{ color: tokens.accent }}
              className="text-xs font-bold hover:underline flex items-center gap-1"
            >
              <span>Lihat Semua</span>
              <ChevronRight className="w-3.5 h-3.5" />
            </Link>
          </div>

          {isLoading && trending.length === 0 ? (
            <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 lg:grid-cols-6 gap-3.5">
              {Array.from({ length: 6 }).map((_, i) => (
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
          ) : trending.length > 0 ? (
            <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 lg:grid-cols-6 gap-3.5">
              {trending.slice(0, 6).map((s: any) => (
                <SeriesCard key={s.id} series={s} />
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
              Belum ada cerita trending untuk format ini. Coba pilih format lain di atas.
            </div>
          )}
        </section>

        {/* ─── Popular Authors ─── */}
        {(popularAuthors.length > 0 || isLoading) && (
          <section className="space-y-3">
            <div className="flex items-center justify-between">
              <h2 className="font-display text-lg font-black flex items-center gap-2">
                <PenTool style={{ color: tokens.accent }} className="w-5 h-5" />
                <span>Popular Authors</span>
              </h2>
              <Link
                href="/leaderboard?tab=authors"
                style={{ color: tokens.accent }}
                className="text-xs font-bold hover:underline flex items-center gap-1"
              >
                <span>Peringkat Author</span>
                <ChevronRight className="w-3.5 h-3.5" />
              </Link>
            </div>

            {isLoading && popularAuthors.length === 0 ? (
              <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 lg:grid-cols-6 gap-3.5">
                {Array.from({ length: 4 }).map((_, i) => (
                  <div
                    key={i}
                    style={{
                      backgroundColor: tokens.surfaceAlt,
                      borderColor: tokens.border,
                    }}
                    className="rounded-2xl border-[1.5px] h-36 animate-pulse"
                  />
                ))}
              </div>
            ) : (
              <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 lg:grid-cols-6 gap-3.5">
                {popularAuthors.map((author: any) => {
                  const penName =
                    author.pen_name || author.name || author.username || "Creator";
                  const isFollowing = followingAuthors.has(author.id);
                  const isBusy = togglingAuthors.has(author.id);

                  return (
                    <Link
                      key={author.id}
                      href={`/author-profile/${author.id}`}
                      className="pop-card p-4 flex flex-col items-center text-center space-y-2.5 hover:scale-[1.02] transition"
                    >
                      <div
                        style={{ borderColor: tokens.border }}
                        className="w-16 h-16 rounded-full border-[1.5px] overflow-hidden bg-zinc-200 shadow-[2px_2px_0px_rgba(29,22,17,0.2)]"
                      >
                        {author.avatar_url ? (
                          <img
                            src={resolveMediaUrl(author.avatar_url)}
                            alt={penName}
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
                        <div className="font-display font-extrabold text-xs truncate">
                          {penName}
                        </div>
                        <div
                          style={{ color: tokens.textSecondary }}
                          className="text-[10px] font-semibold uppercase tracking-wider"
                        >
                          {author.author_tier || "Author"}
                        </div>
                      </div>

                      {user?.role !== "author" && user?.id !== author.id ? (
                        <button
                          onClick={(e) => handleToggleFollow(e, author.id)}
                          disabled={isBusy}
                          style={{
                            backgroundColor: isFollowing
                              ? tokens.surfaceAlt
                              : tokens.accent,
                            color: isFollowing ? tokens.textPrimary : "#ffffff",
                            borderColor: tokens.border,
                          }}
                          className="w-full py-1.5 px-2 rounded-lg border text-[11px] font-bold flex items-center justify-center gap-1 cursor-pointer transition"
                        >
                          {isFollowing ? (
                            <>
                              <UserCheck className="w-3 h-3 text-emerald-500" />
                              <span>Mengikuti</span>
                            </>
                          ) : (
                            <>
                              <UserPlus className="w-3 h-3" />
                              <span>Follow</span>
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
                          className="w-full py-1.5 px-2 rounded-lg border text-[11px] font-bold text-center"
                        >
                          {user?.id === author.id ? "Profilmu" : "Lihat Karya →"}
                        </div>
                      )}
                    </Link>
                  );
                })}
              </div>
            )}
          </section>
        )}

        {/* ─── For You (Recommended) ─── */}
        {(recommended.length > 0 || (isLoading && trending.length === 0)) && (
          <section className="space-y-3">
            <div className="flex items-center justify-between">
              <h2 className="font-display text-lg font-black flex items-center gap-2">
                <Rocket style={{ color: tokens.accent }} className="w-5 h-5" />
                <span>For You</span>
              </h2>
            </div>
            {isLoading && recommended.length === 0 ? (
              <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 lg:grid-cols-6 gap-3.5">
                {Array.from({ length: 6 }).map((_, i) => (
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
            ) : (
              <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 lg:grid-cols-6 gap-3.5">
                {recommended.slice(0, 6).map((s: any) => (
                  <SeriesCard key={s.id} series={s} />
                ))}
              </div>
            )}
          </section>
        )}

        {/* ─── New Releases ─── */}
        {newReleases.length > 0 && (
          <section className="space-y-3">
            <div className="flex items-center justify-between">
              <h2 className="font-display text-lg font-black flex items-center gap-2">
                <Sparkles className="w-5 h-5 text-amber-500" />
                <span>New Releases</span>
              </h2>
            </div>
            <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 lg:grid-cols-6 gap-3.5">
              {newReleases.slice(0, 6).map((s: any) => (
                <SeriesCard key={s.id} series={s} />
              ))}
            </div>
          </section>
        )}

        {/* ─── Latest Updates ─── */}
        {(latest.length > 0 || (isLoading && trending.length === 0)) && (
          <section className="space-y-3">
            <div className="flex items-center justify-between">
              <h2 className="font-display text-lg font-black flex items-center gap-2">
                <Zap style={{ color: tokens.accent }} className="w-5 h-5" />
                <span>Latest Updates</span>
              </h2>
            </div>
            {isLoading && latest.length === 0 ? (
              <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 lg:grid-cols-6 gap-3.5">
                {Array.from({ length: 6 }).map((_, i) => (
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
            ) : (
              <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 lg:grid-cols-6 gap-3.5">
                {latest.slice(0, 6).map((s: any) => (
                  <SeriesCard key={s.id} series={s} />
                ))}
              </div>
            )}
          </section>
        )}
      </div>
    </AppShell>
  );
}
