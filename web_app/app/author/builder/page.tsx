"use client";

import React, { useEffect, useState } from "react";
import Link from "next/link";
import {
  Wand2,
  MessageSquare,
  Smartphone,
  Image as ImageIcon,
  Layers,
  BookOpen,
  Sparkles,
  ExternalLink,
  ArrowRight,
  Coins,
  Plus,
} from "lucide-react";
import { AppShell } from "@/components/layout/app-shell";
import { AppIcon } from "@/components/reader/app-icons";
import {
  apiGet,
  applyMediaFallbackOnError,
  getCached,
  resolveMediaUrl,
} from "@/lib/api-client";
import {
  auSeriesFormat,
  authorStudioPath,
  supportsQuickPageEditor,
} from "@/lib/au-studio-navigation";
import { useThemeStore } from "@/lib/theme-store";
import { useAuthStore } from "@/lib/auth-store";
import { useTranslation } from "@/lib/use-translation";

export default function AuBuilderHubPage() {
  const tokens = useThemeStore((s) => s.tokens);
  const accountId = useAuthStore((s) => s.user?.id);
  const { t, tr } = useTranslation();

  const extractList = (d: any): any[] => {
    if (!d) return [];
    if (Array.isArray(d)) return d;
    if (Array.isArray(d.series)) return d.series;
    if (Array.isArray(d.items)) return d.items;
    if (Array.isArray(d.data)) return d.data;
    return [];
  };

  const cached = getCached("author/series");
  const [seriesList, setSeriesList] = useState<any[]>(() =>
    extractList(cached?.data)
  );
  const [selectedSeriesId, setSelectedSeriesId] = useState<number | null>(null);
  const [episodes, setEpisodes] = useState<any[]>([]);
  const [episodesSeriesId, setEpisodesSeriesId] = useState<number | null>(null);
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState("");
  const [episodeError, setEpisodeError] = useState("");
  const [reload, setReload] = useState(0);

  const selectedSeries = seriesList.find(
    (item) => Number(item.id) === selectedSeriesId
  );
  const selectedFormat = auSeriesFormat(selectedSeries?.au_type);

  useEffect(() => {
    if (!accountId) return;
    let active = true;
    setLoading(true);
    setLoadError("");
    apiGet(
      "author/series",
      { per_page: 100 },
      { forceRefresh: true, allowStaleFallback: false }
    ).then((res) => {
      if (!active) return;
      if (res.success) {
        const list = extractList(res.data);
        setSeriesList(list);
        setSelectedSeriesId((previous) =>
          list.some((s) => Number(s.id) === previous)
            ? previous
            : list.length
            ? Number(list[0].id)
            : null
        );
      } else {
        setLoadError(res.message || t.authorBuilder.loadSeriesError);
      }
      setLoading(false);
    });
    return () => {
      active = false;
    };
  }, [accountId, reload, t.authorBuilder.loadSeriesError]);

  useEffect(() => {
    if (!selectedSeriesId) {
      setEpisodes([]);
      setEpisodesSeriesId(null);
      return;
    }
    let active = true;
    setEpisodeError("");
    setEpisodesSeriesId(null);
    apiGet(
      `author/series/${selectedSeriesId}/episodes`,
      { per_page: 100 },
      { forceRefresh: true }
    )
      .then((res) => {
        if (!active) return;
        if (!res.success)
          setEpisodeError(res.message || t.authorBuilder.loadEpisodesError);
        const list = res.success
          ? Array.isArray(res.data)
            ? res.data
            : Array.isArray(res.data?.episodes)
            ? res.data.episodes
            : Array.isArray(res.data?.data)
            ? res.data.data
            : []
          : [];
        setEpisodes(list);
        setEpisodesSeriesId(selectedSeriesId);
      })
      .catch(() => {
        if (!active) return;
        setEpisodes([]);
        setEpisodeError(t.authorBuilder.loadEpisodesNetworkError);
        setEpisodesSeriesId(selectedSeriesId);
      });
    return () => {
      active = false;
    };
  }, [
    selectedSeriesId,
    reload,
    t.authorBuilder.loadEpisodesError,
    t.authorBuilder.loadEpisodesNetworkError,
  ]);

  return (
    <AppShell>
      <div className="space-y-6">
        {/* Studio Hub Hero Card with Live App Icon Showcase */}
        <section className="pop-card p-5 sm:p-6 overflow-hidden relative">
          <div className="flex flex-col lg:flex-row lg:items-center justify-between gap-5">
            <div className="space-y-2.5 max-w-2xl">
              <div className="inline-flex items-center gap-2 px-2.5 py-1 rounded-full text-[11px] font-extrabold uppercase tracking-wider border"
                style={{
                  backgroundColor: tokens.surfaceAlt,
                  borderColor: tokens.border,
                  color: tokens.accent,
                }}
              >
                <Wand2 className="w-3.5 h-3.5" />
                <span>{tr("AltVerse Creator Studio", "Studio Kreator Altverse")}</span>
              </div>
              <h1 className="font-display text-2xl sm:text-3xl font-extrabold tracking-tight">
                {t.authorBuilder.title}
              </h1>
              <p style={{ color: tokens.textSecondary }} className="text-xs sm:text-sm leading-relaxed">
                {t.authorBuilder.subtitle}
              </p>
              <div className="flex flex-wrap items-center gap-2.5 pt-1">
                <Link
                  href="/author/series"
                  className="pop-btn-primary px-4 py-2.5 text-xs inline-flex items-center gap-1.5"
                >
                  <Plus className="w-4 h-4" />
                  <span>{t.authorBuilder.createOrManageSeriesBtn}</span>
                </Link>
                <Link
                  href="/classic-playground"
                  className="pop-btn-outline px-4 py-2.5 text-xs inline-flex items-center gap-1.5"
                >
                  <Sparkles className="w-3.5 h-3.5" style={{ color: tokens.accent }} />
                  <span>{t.authorBuilder.tryPlaygroundTitle}</span>
                  <ArrowRight className="w-3.5 h-3.5" />
                </Link>
              </div>
            </div>

            {/* Real Phone App Icon Cluster */}
            <div
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
              }}
              className="rounded-2xl border p-3.5 sm:p-4 shrink-0 self-start lg:self-center"
            >
              <div className="grid grid-cols-4 gap-2.5">
                {["whatsapp", "instagram", "x", "messages", "notes", "photos", "phone", "music"].map(
                  (appKey) => (
                    <div
                      key={appKey}
                      className="transition-transform duration-150 hover:scale-110"
                      title={appKey.toUpperCase()}
                    >
                      <AppIcon appKey={appKey} size={40} />
                    </div>
                  )
                )}
              </div>
              <div
                style={{ color: tokens.textSecondary }}
                className="text-[10px] font-bold text-center mt-2.5 tracking-wide uppercase"
              >
                {tr("Built-in Interactive App Skins", "Skin Aplikasi Interaktif Bawaan")}
              </div>
            </div>
          </div>
        </section>

        {/* 3 Studio Modes Visual Overview Cards */}
        <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
          {/* Mode 1: AU Classic */}
          <div className="pop-card p-5 flex flex-col justify-between space-y-4">
            <div className="space-y-2.5">
              <div className="flex items-center justify-between gap-2">
                <div className="flex items-center gap-1.5">
                  <AppIcon appKey="whatsapp" size={30} />
                  <AppIcon appKey="messages" size={30} />
                  <AppIcon appKey="x" size={30} />
                  <AppIcon appKey="instagram" size={30} />
                </div>
                <span
                  style={{
                    backgroundColor: tokens.surfaceAlt,
                    borderColor: tokens.border,
                  }}
                  className="px-2 py-0.5 rounded-md border text-[10px] font-extrabold uppercase"
                >
                  1080px
                </span>
              </div>
              <div className="font-display font-extrabold text-sm flex items-center gap-1.5">
                <MessageSquare style={{ color: tokens.accent }} className="w-4 h-4 shrink-0" />
                <span>{t.authorBuilder.mode1Title}</span>
              </div>
              <p style={{ color: tokens.textSecondary }} className="text-xs leading-relaxed">
                {t.authorBuilder.mode1Desc}
              </p>
            </div>
            <div
              style={{ color: tokens.textSecondary }}
              className="text-[11px] font-semibold pt-2 border-t flex items-center gap-1.5"
            >
              <span>{tr("Swipe & Vertical Carousel Slides", "Slide Carousel Geser & Vertikal")}</span>
            </div>
          </div>

          {/* Mode 2: AU Modern Phone */}
          <div className="pop-card p-5 flex flex-col justify-between space-y-4">
            <div className="space-y-2.5">
              <div className="flex items-center justify-between gap-2">
                <div className="flex items-center gap-1.5">
                  <AppIcon appKey="phone" size={30} />
                  <AppIcon appKey="notes" size={30} />
                  <AppIcon appKey="photos" size={30} />
                  <AppIcon appKey="safari" size={30} />
                </div>
                <span className="px-2 py-0.5 rounded-md text-[10px] bg-amber-400 text-zinc-950 font-black uppercase">
                  {t.authorBuilder.interactiveBadge}
                </span>
              </div>
              <div className="font-display font-extrabold text-sm flex items-center gap-1.5">
                <Smartphone style={{ color: tokens.accent }} className="w-4 h-4 shrink-0" />
                <span>{t.authorBuilder.mode2Title}</span>
              </div>
              <p style={{ color: tokens.textSecondary }} className="text-xs leading-relaxed">
                {t.authorBuilder.mode2Desc}
              </p>
            </div>
            <div
              style={{ color: tokens.textSecondary }}
              className="text-[11px] font-semibold pt-2 border-t flex items-center gap-1.5"
            >
              <span>{tr("PIN Lockscreen, Branches & Endings", "Lockscreen PIN, Cabang & Ending")}</span>
            </div>
          </div>

          {/* Mode 3: Quick Page & BGM */}
          <div className="pop-card p-5 flex flex-col justify-between space-y-4">
            <div className="space-y-2.5">
              <div className="flex items-center justify-between gap-2">
                <div className="flex items-center gap-1.5">
                  <AppIcon appKey="photos" size={30} />
                  <AppIcon appKey="music" size={30} />
                </div>
                <span
                  style={{
                    backgroundColor: tokens.surfaceAlt,
                    borderColor: tokens.border,
                  }}
                  className="px-2 py-0.5 rounded-md border text-[10px] font-extrabold uppercase"
                >
                  {tr("Fast Upload", "Unggah Cepat")}
                </span>
              </div>
              <div className="font-display font-extrabold text-sm flex items-center gap-1.5">
                <ImageIcon className="w-4 h-4 text-sky-400 shrink-0" />
                <span>{t.authorBuilder.mode3Title}</span>
              </div>
              <p style={{ color: tokens.textSecondary }} className="text-xs leading-relaxed">
                {t.authorBuilder.mode3Desc}
              </p>
            </div>
            <div
              style={{ color: tokens.textSecondary }}
              className="text-[11px] font-semibold pt-2 border-t flex items-center gap-1.5"
            >
              <span>{tr("Bulk Image Slides & Background Audio", "Unggah Slide Massal & Musik Latar")}</span>
            </div>
          </div>
        </div>

        {/* Series & Episode Studio Launcher */}
        <section className="pop-card p-5 sm:p-6 space-y-5">
          <div className="space-y-3">
            <div className="flex items-center justify-between gap-2">
              <label className="text-xs font-extrabold uppercase tracking-wider flex items-center gap-1.5">
                <Layers className="w-4 h-4" style={{ color: tokens.accent }} />
                <span>{t.authorBuilder.selectSeriesLabel}</span>
              </label>
              {seriesList.length > 0 && (
                <span
                  style={{ color: tokens.textSecondary }}
                  className="text-[11px] font-bold"
                >
                  {seriesList.length} {tr("series", "seri")}
                </span>
              )}
            </div>

            <div className="flex flex-wrap gap-2.5">
              {loading && (
                <p role="status" className="text-sm py-2">
                  {t.authorBuilder.loadingSeries}
                </p>
              )}
              {!loading && loadError && (
                <div role="alert" className="space-y-2 text-sm">
                  <p>{loadError}</p>
                  <button
                    type="button"
                    className="pop-btn-outline px-3 py-2 text-xs cursor-pointer"
                    onClick={() => setReload((v) => v + 1)}
                  >
                    {t.authorBuilder.retryBtn}
                  </button>
                </div>
              )}
              {!loading && !loadError && seriesList.length === 0 && (
                <div
                  style={{
                    backgroundColor: tokens.surfaceAlt,
                    borderColor: tokens.border,
                  }}
                  className="w-full rounded-2xl border p-6 text-center space-y-3"
                >
                  <p className="text-xs font-semibold">
                    {t.authorBuilder.emptySeriesText}
                  </p>
                  <Link
                    href="/author/series"
                    className="pop-btn-primary inline-flex items-center gap-1.5 px-4 py-2 text-xs"
                  >
                    <Plus className="w-3.5 h-3.5" />
                    <span>{t.authorBuilder.createOrManageSeriesBtn}</span>
                  </Link>
                </div>
              )}

              {seriesList.map((s: any) => {
                const active = selectedSeriesId === Number(s.id);
                const fmt = auSeriesFormat(s.au_type);
                return (
                  <button
                    key={s.id}
                    type="button"
                    onClick={() => {
                      setEpisodes([]);
                      setEpisodesSeriesId(null);
                      setSelectedSeriesId(Number(s.id));
                    }}
                    style={{
                      backgroundColor: active
                        ? tokens.accent
                        : tokens.surfaceAlt,
                      color: active ? "#ffffff" : tokens.textPrimary,
                      borderColor: active ? tokens.accent : tokens.border,
                    }}
                    className="px-3.5 py-2 rounded-xl border text-xs font-bold flex items-center gap-2.5 cursor-pointer transition hover:-translate-y-0.5 shadow-2xs"
                  >
                    {s.cover_url ? (
                      <img
                        src={resolveMediaUrl(s.cover_url)}
                        alt={s.title}
                        onError={(e) => {
                          applyMediaFallbackOnError(e.currentTarget);
                        }}
                        className="w-6 h-7 rounded-md object-cover shrink-0 border border-black/15"
                      />
                    ) : (
                      <div className="w-6 h-7 rounded-md bg-black/15 flex items-center justify-center shrink-0">
                        {fmt === "modern" ? (
                          <Smartphone className="w-3.5 h-3.5" />
                        ) : (
                          <MessageSquare className="w-3.5 h-3.5" />
                        )}
                      </div>
                    )}
                    <div className="text-left min-w-0">
                      <div className="truncate max-w-[180px] font-extrabold">
                        {s.title}
                      </div>
                      <div
                        className={`text-[10px] font-bold uppercase tracking-wider ${
                          active ? "opacity-90" : "opacity-65"
                        }`}
                      >
                        {fmt === "modern" ? "AU Modern" : "AU Classic"}
                      </div>
                    </div>
                  </button>
                );
              })}
            </div>
          </div>

          {selectedSeriesId && (
            <div
              className="space-y-4 pt-4 border-t"
              style={{ borderColor: tokens.border }}
            >
              <div className="flex flex-wrap items-center justify-between gap-2">
                <div className="flex items-center gap-2">
                  <h3 className="font-display font-extrabold text-sm">
                    {t.authorBuilder.selectEpisodeTitlePrefix} ({episodes.length})
                  </h3>
                  {selectedFormat && (
                    <span
                      style={{
                        backgroundColor: tokens.surfaceAlt,
                        borderColor: tokens.border,
                        color: tokens.accent,
                      }}
                      className="px-2 py-0.5 rounded-md border text-[10px] font-extrabold uppercase"
                    >
                      {selectedFormat === "modern" ? "AU Modern" : "AU Classic"}
                    </span>
                  )}
                </div>
                <Link
                  href={`/author/series/${selectedSeriesId}/episodes`}
                  style={{ color: tokens.accent }}
                  className="text-xs font-extrabold hover:underline inline-flex items-center gap-1"
                >
                  <Plus className="w-3.5 h-3.5" />
                  <span>{t.authorBuilder.addNewEpisodeLink}</span>
                </Link>
              </div>

              {episodesSeriesId !== selectedSeriesId ? (
                <div
                  className="py-8 text-center text-xs"
                  style={{ color: tokens.textSecondary }}
                >
                  {t.authorBuilder.loadingEpisodesForSeries}
                </div>
              ) : episodeError ? (
                <div role="alert" className="space-y-2 py-6 text-sm">
                  <p>{episodeError}</p>
                  <button
                    type="button"
                    className="pop-btn-outline px-3 py-2 text-xs cursor-pointer"
                    onClick={() => setReload((v) => v + 1)}
                  >
                    {t.authorBuilder.retryBtn}
                  </button>
                </div>
              ) : episodes.length === 0 ? (
                <div
                  style={{
                    backgroundColor: tokens.surfaceAlt,
                    borderColor: tokens.border,
                  }}
                  className="py-8 px-4 rounded-2xl border text-center text-xs space-y-2"
                >
                  <p>{t.authorBuilder.emptyEpisodesForSeriesPrefix}</p>
                  <Link
                    href={`/author/series/${selectedSeriesId}/episodes`}
                    className="pop-btn-primary inline-flex items-center gap-1.5 px-4 py-2 text-xs"
                  >
                    <Plus className="w-3.5 h-3.5" />
                    <span>{t.authorBuilder.createEpisodeNowLink}</span>
                  </Link>
                </div>
              ) : (
                <div className="grid grid-cols-1 md:grid-cols-2 gap-3.5">
                  {episodes.map((ep: any, idx: number) => {
                    const status = String(ep.status || "draft").toLowerCase();
                    const isExternalEp =
                      selectedFormat === "modern" &&
                      ep.modern_source_type === "external_link";
                    const coinPrice = Number(ep.coin_price ?? ep.price ?? 0);
                    return (
                      <div
                        key={ep.id}
                        style={{
                          backgroundColor: tokens.surfaceAlt,
                          borderColor: tokens.border,
                        }}
                        className="p-4 rounded-2xl border flex flex-col justify-between gap-3.5 hover:shadow-sm transition"
                      >
                        <div className="flex items-start justify-between gap-3">
                          <div className="space-y-1 min-w-0">
                            <div className="flex items-center gap-1.5 flex-wrap">
                              <span
                                style={{
                                  backgroundColor: tokens.surface,
                                  borderColor: tokens.border,
                                  color: tokens.accent,
                                }}
                                className="px-2 py-0.5 rounded-md border text-[10px] font-extrabold"
                              >
                                Ep. {ep.episode_number ?? idx + 1}
                              </span>
                              <span
                                className={`px-2 py-0.5 rounded-md text-[10px] font-extrabold uppercase ${
                                  status === "published"
                                    ? "bg-emerald-500/15 text-emerald-500"
                                    : "bg-amber-500/15 text-amber-500"
                                }`}
                              >
                                {status === "published"
                                  ? t.common.published
                                  : t.common.draft}
                              </span>
                              {coinPrice > 0 && (
                                <span className="px-2 py-0.5 rounded-md bg-amber-500/15 text-amber-500 text-[10px] font-extrabold inline-flex items-center gap-0.5">
                                  <Coins className="w-3 h-3" />
                                  <span>{coinPrice}</span>
                                </span>
                              )}
                            </div>
                            <div className="font-display font-extrabold text-sm truncate">
                              {ep.title || `${t.common.episode} ${idx + 1}`}
                            </div>
                          </div>

                          <div className="shrink-0">
                            <AppIcon
                              appKey={
                                isExternalEp
                                  ? "safari"
                                  : selectedFormat === "modern"
                                  ? "phone"
                                  : "whatsapp"
                              }
                              size={32}
                            />
                          </div>
                        </div>

                        <div className="flex flex-wrap gap-2">
                          {isExternalEp ? (
                            <Link
                              href={`/author/series/${selectedSeriesId}/episodes`}
                              className="pop-btn-outline px-3 py-1.5 text-xs inline-flex items-center gap-1.5"
                            >
                              <ExternalLink className="w-3.5 h-3.5" />
                              <span>
                                {tr("Edit External Link", "Edit Tautan Eksternal")}
                              </span>
                            </Link>
                          ) : selectedFormat === "modern" ? (
                            <Link
                              href={
                                authorStudioPath(
                                  selectedFormat,
                                  ep.id,
                                  selectedSeriesId
                                ) || "/author/series"
                              }
                              className="pop-btn-primary px-3.5 py-1.5 text-xs inline-flex items-center gap-1.5"
                            >
                              <Sparkles className="w-3.5 h-3.5" />
                              <span>{t.authorBuilder.openModernStudioBtn}</span>
                            </Link>
                          ) : selectedFormat === "classic" ? (
                            <Link
                              href={
                                authorStudioPath(
                                  selectedFormat,
                                  ep.id,
                                  selectedSeriesId
                                ) || "/author/series"
                              }
                              className="pop-btn-primary px-3.5 py-1.5 text-xs inline-flex items-center gap-1.5"
                            >
                              <MessageSquare className="w-3.5 h-3.5" />
                              <span>{t.authorBuilder.openClassicStudioBtn}</span>
                            </Link>
                          ) : (
                            <span
                              className="px-3 py-1.5 rounded-xl border text-xs"
                              style={{
                                borderColor: tokens.border,
                                color: tokens.textSecondary,
                              }}
                            >
                              {t.authorBuilder.loadingFormatBadge}
                            </span>
                          )}

                          {supportsQuickPageEditor(selectedFormat) && (
                            <Link
                              href={`/author/episodes/${ep.id}/pages?seriesId=${selectedSeriesId}`}
                              className="pop-btn-outline px-3 py-1.5 text-xs inline-flex items-center gap-1.5"
                            >
                              <BookOpen className="w-3.5 h-3.5 text-sky-400" />
                              <span>{t.authorBuilder.pagesAndBgmBtn}</span>
                            </Link>
                          )}
                        </div>
                      </div>
                    );
                  })}
                </div>
              )}
            </div>
          )}
        </section>
      </div>
    </AppShell>
  );
}
