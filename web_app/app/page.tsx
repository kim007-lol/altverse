"use client";

import React, { useEffect, useState } from "react";
import Link from "next/link";
import {
  Flame,
  Sparkles,
  Clock,
  Gift,
  BookOpen,
  ChevronRight,
  Compass,
  Wand2,
} from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/layout/app-shell";
import { SeriesCard } from "@/components/shared/series-card";
import {
  apiGet,
  apiPost,
  getCached,
  resolveMediaUrl,
} from "@/lib/api-client";
import { useAuthStore } from "@/lib/auth-store";
import { useThemeStore } from "@/lib/theme-store";

export default function HomePage() {
  const { user, refreshProfile } = useAuthStore();
  const tokens = useThemeStore((s) => s.getTokens());

  // Instant 0ms seed from cache if already visited
  const cachedFyp = getCached("reader/fyp");
  const cachedPublicSeries = getCached("series");
  const cachedGenres = getCached("public/genres");

  const extractList = (payload: any): any[] => {
    if (!payload) return [];
    if (Array.isArray(payload)) return payload;
    if (Array.isArray(payload.series)) return payload.series;
    if (Array.isArray(payload.recommended)) return payload.recommended;
    if (Array.isArray(payload.trending)) return payload.trending;
    if (Array.isArray(payload.items)) return payload.items;
    if (Array.isArray(payload.data)) return payload.data;
    return [];
  };

  const initialList =
    extractList(cachedFyp?.data).length > 0
      ? extractList(cachedFyp?.data)
      : extractList(cachedPublicSeries?.data);

  const [seriesList, setSeriesList] = useState<any[]>(initialList);
  const [featuredList, setFeaturedList] = useState<any[]>(() => {
    const fypData = cachedFyp?.data;
    if (fypData && Array.isArray(fypData.trending) && fypData.trending.length > 0) {
      return fypData.trending;
    }
    return initialList.slice(0, 5);
  });
  const [genres, setGenres] = useState<any[]>(() =>
    Array.isArray(cachedGenres?.data) ? cachedGenres.data : []
  );
  const [selectedGenre, setSelectedGenre] = useState<string>("all");
  const [continueReading, setContinueReading] = useState<any[]>(() => {
    const hist = getCached("reader/history");
    return extractList(hist?.data);
  });
  const [dailyStatus, setDailyStatus] = useState<any>(() => {
    return getCached("wallet/daily-status")?.data ?? null;
  });
  const [isClaimingDaily, setIsClaimingDaily] = useState(false);
  const [isLoading, setIsLoading] = useState<boolean>(initialList.length === 0);

  useEffect(() => {
    let mounted = true;

    async function loadHome() {
      const requests: Promise<any>[] = [
        apiGet("public/genres"),
        apiGet("series", { per_page: 24 }),
      ];
      if (user) {
        requests.push(apiGet("reader/fyp"));
        requests.push(apiGet("reader/history", { per_page: 4 }));
        requests.push(apiGet("wallet/daily-status"));
      }

      const results = await Promise.all(requests);
      if (!mounted) return;

      const [genresRes, pubSeriesRes, fypRes, histRes, dailyRes] = results;

      if (genresRes?.success && Array.isArray(genresRes.data)) {
        setGenres(genresRes.data);
      }

      const pubList = extractList(pubSeriesRes?.data);
      const fypPayload = fypRes?.data;
      const fypRec = extractList(fypPayload);
      const fypTrending = Array.isArray(fypPayload?.trending)
        ? fypPayload.trending
        : [];

      const merged = fypRec.length > 0 ? fypRec : pubList;
      setSeriesList(merged);
      setFeaturedList(
        fypTrending.length > 0 ? fypTrending : merged.slice(0, 5)
      );

      if (histRes?.success) {
        setContinueReading(extractList(histRes.data).slice(0, 4));
      }
      if (dailyRes?.success && dailyRes.data) {
        setDailyStatus(dailyRes.data);
      }
      setIsLoading(false);
    }

    loadHome();
    return () => {
      mounted = false;
    };
  }, [user]);

  const handleClaimDaily = async () => {
    if (!user) {
      toast.info("Silakan masuk untuk klaim hadiah harian");
      return;
    }
    setIsClaimingDaily(true);
    try {
      const [coinRes] = await Promise.all([
        apiPost("wallet/daily-reward", {}),
        apiPost("daily-login", {}).catch(() => null),
      ]);
      if (coinRes.success) {
        toast.success(coinRes.message || "Hadiah harian berhasil diklaim!");
        setDailyStatus({ ...dailyStatus, claimed_today: true, can_claim: false });
        await refreshProfile();
      } else {
        toast.info(coinRes.message || "Hadiah harian sudah diklaim hari ini");
        setDailyStatus({ ...dailyStatus, claimed_today: true, can_claim: false });
      }
    } finally {
      setIsClaimingDaily(false);
    }
  };

  const filteredSeries =
    selectedGenre === "all"
      ? seriesList
      : seriesList.filter((s) => {
          const gs = Array.isArray(s?.genres) ? s.genres : [];
          return gs.some(
            (g: any) =>
              String(g?.slug || g?.name || g?.id).toLowerCase() ===
              selectedGenre.toLowerCase()
          );
        });

  const heroSeries = featuredList[0] ?? seriesList[0];

  return (
    <AppShell>
      <div className="space-y-8">
        {/* ─── Top Hero Spotlight & Daily Claim Bar ─── */}
        <div className="grid grid-cols-1 lg:grid-cols-3 gap-5">
          {/* Hero Banner */}
          <div className="lg:col-span-2 pop-card relative overflow-hidden p-6 sm:p-8 flex flex-col justify-between min-h-[240px]">
            {heroSeries ? (
              <div className="flex flex-col sm:flex-row items-start sm:items-center justify-between gap-6 z-10">
                <div className="space-y-3 max-w-xl">
                  <span
                    style={{
                      backgroundColor: tokens.accent,
                      color: "#fff",
                    }}
                    className="inline-flex items-center gap-1.5 px-3 py-1 rounded-full text-[11px] font-extrabold uppercase tracking-wider"
                  >
                    <Flame className="w-3.5 h-3.5" />
                    <span>Sorotan Pilihan Hari Ini</span>
                  </span>
                  <h1 className="font-display text-2xl sm:text-3xl font-extrabold leading-tight">
                    {heroSeries.title}
                  </h1>
                  <p
                    style={{ color: tokens.textSecondary }}
                    className="text-xs sm:text-sm line-clamp-3 leading-relaxed"
                  >
                    {heroSeries.synopsis ||
                      heroSeries.description ||
                      "Selami dunia cerita Alternative Universe & komik pilihan terbaik di Altverse."}
                  </p>
                  <div className="pt-2 flex flex-wrap items-center gap-3">
                    <Link
                      href={`/series/${heroSeries.id}`}
                      className="pop-btn-primary px-5 py-2.5 text-xs inline-flex items-center gap-2"
                    >
                      <BookOpen className="w-4 h-4" />
                      <span>Baca Sekarang</span>
                    </Link>
                    <Link
                      href="/search"
                      style={{
                        backgroundColor: tokens.surfaceAlt,
                        borderColor: tokens.border,
                      }}
                      className="px-4 py-2.5 rounded-xl border text-xs font-bold inline-flex items-center gap-1.5 hover:opacity-80"
                    >
                      <Compass className="w-4 h-4" />
                      <span>Eksplor Semua</span>
                    </Link>
                  </div>
                </div>

                {(heroSeries.cover_url || heroSeries.cover_image) && (
                  <Link
                    href={`/series/${heroSeries.id}`}
                    className="w-28 sm:w-36 aspect-[3/4] rounded-2xl overflow-hidden border-2 shrink-0 shadow-lg hover:scale-105 transition"
                    style={{ borderColor: tokens.border }}
                  >
                    <img
                      src={resolveMediaUrl(
                        heroSeries.cover_url || heroSeries.cover_image
                      )}
                      alt={heroSeries.title}
                      className="w-full h-full object-cover"
                    />
                  </Link>
                )}
              </div>
            ) : (
              <div className="space-y-3">
                <h1 className="font-display text-2xl font-extrabold">
                  Selamat Datang di Altverse Web
                </h1>
                <p style={{ color: tokens.textSecondary }} className="text-sm">
                  Platform baca komik, AU Klasik, dan AU Modern Phone interaktif.
                </p>
              </div>
            )}
          </div>

          {/* Daily Reward & Studio Quick Card */}
          <div className="pop-card p-5 flex flex-col justify-between space-y-4">
            <div className="space-y-2">
              <div className="flex items-center justify-between">
                <span
                  style={{ color: tokens.accent }}
                  className="text-xs font-extrabold uppercase tracking-wider flex items-center gap-1.5"
                >
                  <Gift className="w-4 h-4" />
                  <span>Check-In & Bonus Harian</span>
                </span>
                {dailyStatus?.streak ? (
                  <span className="px-2 py-0.5 rounded-full text-[11px] font-bold bg-amber-500/20 text-amber-400">
                    Streak {dailyStatus.streak} Hari
                  </span>
                ) : null}
              </div>
              <h2 className="font-display text-lg font-extrabold">
                Klaim Koin & XP Harianmu
              </h2>
              <p
                style={{ color: tokens.textSecondary }}
                className="text-xs leading-relaxed"
              >
                Login setiap hari untuk mengumpulkan koin buka episode terkunci dan naikkan Tier Reader-mu di Leaderboard.
              </p>
            </div>

            <div className="space-y-2.5">
              <button
                onClick={handleClaimDaily}
                disabled={
                  isClaimingDaily || dailyStatus?.claimed_today === true
                }
                className="pop-btn-primary w-full py-2.5 text-xs flex items-center justify-center gap-2 cursor-pointer"
              >
                <Sparkles className="w-4 h-4" />
                <span>
                  {dailyStatus?.claimed_today
                    ? "Hadiah Hari Ini Sudah Diklaim"
                    : isClaimingDaily
                    ? "Mengklaim..."
                    : "Klaim Hadiah Harian"}
                </span>
              </button>

              <Link
                href="/author/dashboard"
                style={{
                  backgroundColor: tokens.surfaceAlt,
                  borderColor: tokens.border,
                }}
                className="w-full py-2 px-3 rounded-xl border text-xs font-bold flex items-center justify-between hover:opacity-90 transition"
              >
                <span className="flex items-center gap-2">
                  <Wand2
                    style={{ color: tokens.accent }}
                    className="w-4 h-4"
                  />
                  <span>Buka AU Builder Studio</span>
                </span>
                <ChevronRight className="w-4 h-4" />
              </Link>
            </div>
          </div>
        </div>

        {/* ─── Continue Reading Row (if user has history) ─── */}
        {continueReading.length > 0 && (
          <section className="space-y-3">
            <div className="flex items-center justify-between">
              <h2 className="font-display text-lg font-extrabold flex items-center gap-2">
                <Clock style={{ color: tokens.accent }} className="w-5 h-5" />
                <span>Lanjutkan Membaca</span>
              </h2>
              <Link
                href="/library"
                style={{ color: tokens.accent }}
                className="text-xs font-bold hover:underline flex items-center gap-1"
              >
                <span>Lihat Riwayat</span>
                <ChevronRight className="w-3.5 h-3.5" />
              </Link>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-3.5">
              {continueReading.map((item: any, idx: number) => {
                const s = item?.series ?? item;
                const ep = item?.episode;
                const seriesId = s?.id ?? item?.series_id;
                const episodeId = ep?.id ?? item?.episode_id;
                const href =
                  seriesId && episodeId
                    ? `/read/${seriesId}/${episodeId}`
                    : `/series/${seriesId}`;
                return (
                  <Link
                    key={item?.id ?? idx}
                    href={href}
                    className="pop-card p-3 flex items-center gap-3 hover:opacity-90 transition"
                  >
                    <div
                      style={{ backgroundColor: tokens.surfaceAlt }}
                      className="w-12 h-16 rounded-lg overflow-hidden shrink-0"
                    >
                      {(s?.cover_url || s?.cover_image) && (
                        <img
                          src={resolveMediaUrl(s.cover_url || s.cover_image)}
                          alt={s?.title || "Series"}
                          className="w-full h-full object-cover"
                        />
                      )}
                    </div>
                    <div className="min-w-0 flex-1">
                      <div className="text-xs font-extrabold truncate">
                        {s?.title || item?.series_title || "Karya"}
                      </div>
                      <div
                        style={{ color: tokens.accent }}
                        className="text-[11px] font-bold truncate mt-0.5"
                      >
                        {ep?.title ||
                          `Episode ${ep?.episode_number ?? item?.episode_number ?? 1}`}
                      </div>
                      <div
                        style={{ color: tokens.textSecondary }}
                        className="text-[10px] mt-1"
                      >
                        Halaman {(item?.last_page ?? 0) + 1}
                      </div>
                    </div>
                  </Link>
                );
              })}
            </div>
          </section>
        )}

        {/* ─── Genre Filter Bar ─── */}
        <section className="space-y-4">
          <div className="flex items-center justify-between gap-4 flex-wrap">
            <div>
              <h2 className="font-display text-xl font-extrabold">
                For You Page (FYP) & Katalog Karya
              </h2>
              <p style={{ color: tokens.textSecondary }} className="text-xs">
                Pilih genre untuk menyaring komik, AU Klasik, dan AU Modern secara instan
              </p>
            </div>
          </div>

          <div className="flex items-center gap-2 overflow-x-auto pb-1">
            <button
              onClick={() => setSelectedGenre("all")}
              style={{
                backgroundColor:
                  selectedGenre === "all" ? tokens.accent : tokens.surface,
                color: selectedGenre === "all" ? "#fff" : tokens.textPrimary,
                borderColor:
                  selectedGenre === "all" ? tokens.accent : tokens.border,
              }}
              className="px-3.5 py-1.5 rounded-full border text-xs font-bold shrink-0 cursor-pointer transition"
            >
              Semua Genre
            </button>
            {genres.map((g: any) => {
              const slug = String(g.slug || g.name);
              const active = selectedGenre === slug;
              return (
                <button
                  key={g.id ?? slug}
                  onClick={() => setSelectedGenre(slug)}
                  style={{
                    backgroundColor: active ? tokens.accent : tokens.surface,
                    color: active ? "#fff" : tokens.textPrimary,
                    borderColor: active ? tokens.accent : tokens.border,
                  }}
                  className="px-3.5 py-1.5 rounded-full border text-xs font-bold shrink-0 cursor-pointer transition"
                >
                  {g.name}
                </button>
              );
            })}
          </div>

          {/* Series Grid */}
          {isLoading ? (
            <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 lg:grid-cols-5 gap-4">
              {Array.from({ length: 10 }).map((_, i) => (
                <div
                  key={i}
                  style={{ backgroundColor: tokens.surface }}
                  className="aspect-[3/4] rounded-2xl animate-pulse"
                />
              ))}
            </div>
          ) : filteredSeries.length === 0 ? (
            <div className="pop-card p-10 text-center space-y-2">
              <BookOpen
                style={{ color: tokens.textSecondary }}
                className="w-8 h-8 mx-auto opacity-50"
              />
              <div className="font-display font-bold text-sm">
                Belum ada karya pada kategori ini
              </div>
              <p style={{ color: tokens.textSecondary }} className="text-xs">
                Coba pilih genre lain atau buat karya pertamamu di Author Studio!
              </p>
            </div>
          ) : (
            <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 lg:grid-cols-5 gap-4">
              {filteredSeries.map((s: any) => (
                <SeriesCard key={s.id} series={s} />
              ))}
            </div>
          )}
        </section>
      </div>
    </AppShell>
  );
}

