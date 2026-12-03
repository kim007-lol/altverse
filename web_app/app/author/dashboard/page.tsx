"use client";

import React, { useEffect, useState } from "react";
import Link from "next/link";
import {
  LayoutDashboard,
  Layers,
  Film,
  Eye,
  Heart,
  Sparkles,
  Plus,
  Wand2,
  BarChart3,
  Banknote,
  Upload,
  Trash2,
  Award,
  ChevronRight,
} from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/layout/app-shell";
import {
  apiDelete,
  apiGet,
  apiPost,
  getCached,
  invalidateApiCache,
  resolveMediaUrl,
} from "@/lib/api-client";
import { useAuthStore } from "@/lib/auth-store";
import { useThemeStore } from "@/lib/theme-store";
import { useTranslation } from "@/lib/use-translation";

export default function AuthorDashboardPage() {
  const { user, isInitialized, switchRole, refreshProfile } = useAuthStore();
  const tokens = useThemeStore((s) => s.tokens);
  const { t, tr, formatNumber } = useTranslation();

  const cachedDash = getCached("author/dashboard");
  const cachedSeries = getCached("author/series");

  const extractSeries = (d: any): any[] => {
    if (!d) return [];
    if (Array.isArray(d)) return d;
    if (Array.isArray(d.series)) return d.series;
    if (Array.isArray(d.items)) return d.items;
    return [];
  };

  const [dash, setDash] = useState<any>(() => cachedDash?.data ?? {});
  const [seriesList, setSeriesList] = useState<any[]>(() =>
    extractSeries(cachedSeries?.data)
  );
  const [isLoading, setIsLoading] = useState<boolean>(!cachedDash?.data);
  const [isUploadingBanner, setIsUploadingBanner] = useState(false);

  const loadDashboard = async (force = false) => {
    const [dRes, sRes] = await Promise.all([
      apiGet("author/dashboard", undefined, { forceRefresh: force }),
      apiGet("author/series", { per_page: 100 }, { forceRefresh: force }),
    ]);
    if (dRes.success && dRes.data) setDash(dRes.data);
    if (sRes.success) setSeriesList(extractSeries(sRes.data));
    setIsLoading(false);
  };

  useEffect(() => {
    if (!isInitialized) return;
    if (!user) {
      setIsLoading(false);
      return;
    }
    if (user.role !== "author") {
      switchRole("author").then(() => loadDashboard(true));
    } else {
      loadDashboard(true);
    }
  }, [isInitialized, user]);

  const handleBannerUpload = async (file?: File) => {
    if (!file) return;
    setIsUploadingBanner(true);
    try {
      const form = new FormData();
      form.append("banner", file);
      const res = await apiPost("author/banner", form);
      if (res.success) {
        toast.success(t.authorDashboard.bannerUpdatedToast);
        if (user?.id) invalidateApiCache(`reader/author/${user.id}/profile`);
        await refreshProfile();
        loadDashboard(true);
      } else {
        toast.error(res.message || t.authorDashboard.bannerUploadFailedToast);
      }
    } finally {
      setIsUploadingBanner(false);
    }
  };

  const handleDeleteBanner = async () => {
    const res = await apiDelete("author/banner");
    if (res.success) {
      toast.success(t.authorDashboard.bannerDeletedToast);
      if (user?.id) invalidateApiCache(`reader/author/${user.id}/profile`);
      await refreshProfile();
      loadDashboard(true);
    }
  };

  if (!isInitialized) {
    return (
      <AppShell>
        <div className="space-y-6 animate-pulse">
          <div style={{ backgroundColor: tokens.surface }} className="h-12 w-64 rounded-xl" />
          <div style={{ backgroundColor: tokens.surface }} className="h-36 w-full rounded-2xl" />
          <div className="grid grid-cols-2 lg:grid-cols-4 gap-4">
            {Array.from({ length: 4 }).map((_, i) => (
              <div key={i} style={{ backgroundColor: tokens.surface }} className="h-24 rounded-2xl" />
            ))}
          </div>
        </div>
      </AppShell>
    );
  }

  if (!user) {
    return (
      <AppShell>
        <div className="pop-card p-10 text-center space-y-4">
          <Wand2
            style={{ color: tokens.accent }}
            className="w-12 h-12 mx-auto"
          />
          <h1 className="font-display text-xl font-extrabold">
            {t.authorDashboard.guestTitle}
          </h1>
          <Link href="/login" className="pop-btn-primary inline-block px-6 py-2.5 text-xs">
            {t.authorDashboard.signInNow}
          </Link>
        </div>
      </AppShell>
    );
  }

  const stats = dash?.stats ?? dash ?? {};
  const seriesEpisodesSum = seriesList.reduce(
    (sum: number, item: any) => sum + Number(item?.episodes_count ?? 0),
    0
  );
  const totalSeries = Math.max(
    Number(stats.total_series ?? stats.series_count ?? 0),
    seriesList.length
  );
  const totalEpisodes = Math.max(
    Number(stats.total_episodes ?? stats.episodes_count ?? 0),
    seriesEpisodesSum
  );
  const totalViews = Number(stats.total_views ?? stats.views_count ?? 0);
  const totalLikes = Number(stats.total_likes ?? stats.likes_count ?? 0);
  const authorTier = String(
    dash?.author_tier || user?.author_tier || "bronze"
  ).toUpperCase();
  const isPro = Boolean(dash?.is_author_pro ?? user?.is_author_pro);
  const bannerUrl = resolveMediaUrl(dash?.banner_url || user?.banner_url);

  return (
    <AppShell>
      <div className="space-y-6">
        {/* Top Header */}
        <div className="flex flex-wrap items-center justify-between gap-4">
          <div>
            <h1 className="font-display text-2xl font-extrabold flex items-center gap-2">
              <LayoutDashboard
                style={{ color: tokens.accent }}
                className="w-6 h-6"
              />
              <span>{t.authorDashboard.title}</span>
            </h1>
            <p style={{ color: tokens.textSecondary }} className="text-xs">
              {t.authorDashboard.subtitle}
            </p>
          </div>

          <div className="flex items-center gap-2.5">
            <Link
              href="/author/series"
              className="pop-btn-primary px-4 py-2.5 text-xs flex items-center gap-1.5"
            >
              <Plus className="w-4 h-4" />
              <span>{t.authorDashboard.newOrManageSeriesBtn}</span>
            </Link>
            <Link
              href="/author/builder"
              style={{
                backgroundColor: tokens.surface,
                borderColor: tokens.border,
              }}
              className="px-4 py-2.5 rounded-xl border text-xs font-bold flex items-center gap-1.5"
            >
              <Wand2 style={{ color: tokens.accent }} className="w-4 h-4" />
              <span>{t.authorDashboard.auBuilderHubBtn}</span>
            </Link>
          </div>
        </div>

        {/* Author Banner & Tier Card */}
        <div className="pop-card overflow-hidden">
          <div
            style={{ backgroundColor: tokens.surfaceAlt }}
            className="h-32 sm:h-40 w-full relative flex items-end justify-between p-4"
          >
            {bannerUrl && (
              <img
                src={bannerUrl}
                alt={tr("Author Banner", "Banner Author")}
                className="absolute inset-0 w-full h-full object-cover"
              />
            )}
            <div className="relative z-10 flex items-center gap-2">
              <span
                style={{ backgroundColor: tokens.accent, color: "#fff" }}
                className="px-3 py-1 rounded-full text-xs font-extrabold inline-flex items-center gap-1 shadow"
              >
                <Award className="w-3.5 h-3.5" />
                <span>Tier {authorTier}</span>
              </span>
              {isPro && (
                <span className="px-3 py-1 rounded-full text-xs font-extrabold bg-amber-400 text-zinc-950 inline-flex items-center gap-1 shadow">
                  <Sparkles className="w-3.5 h-3.5" />
                  <span>AUTHOR PRO</span>
                </span>
              )}
            </div>

            <div className="relative z-10 flex items-center gap-2">
              <label className="px-3 py-1.5 rounded-xl bg-black/70 text-white text-xs font-bold inline-flex items-center gap-1.5 cursor-pointer hover:bg-black/85">
                <Upload className="w-3.5 h-3.5" />
                <span>{isUploadingBanner ? t.authorDashboard.uploading : t.authorDashboard.changeBannerBtn}</span>
                <input
                  type="file"
                  accept="image/*"
                  className="hidden"
                  onChange={(e) => handleBannerUpload(e.target.files?.[0])}
                />
              </label>
              {bannerUrl && (
                <button
                  onClick={handleDeleteBanner}
                  className="p-1.5 rounded-xl bg-rose-600/85 text-white cursor-pointer"
                  title={t.authorDashboard.deleteBannerTitle}
                >
                  <Trash2 className="w-4 h-4" />
                </button>
              )}
            </div>
          </div>
        </div>

        {/* 4 KPI Stat Cards */}
        <div className="grid grid-cols-2 lg:grid-cols-4 gap-4">
          {[
            {
              label: t.authorDashboard.kpiTotalSeries,
              val: totalSeries,
              icon: Layers,
              color: tokens.accent,
            },
            {
              label: t.authorDashboard.kpiTotalEpisodes,
              val: totalEpisodes,
              icon: Film,
              color: "#38bdf8",
            },
            {
              label: t.authorDashboard.kpiTotalViews,
              val: totalViews,
              icon: Eye,
              color: "#34d399",
            },
            {
              label: t.authorDashboard.kpiTotalLikes,
              val: totalLikes,
              icon: Heart,
              color: "#fb7185",
            },
          ].map((k, idx) => {
            const Icon = k.icon;
            return (
              <div key={idx} className="pop-card p-5 space-y-2">
                <div className="flex items-center justify-between">
                  <span
                    style={{ color: tokens.textSecondary }}
                    className="text-xs font-bold"
                  >
                    {k.label}
                  </span>
                  <Icon style={{ color: k.color }} className="w-5 h-5" />
                </div>
                <div className="font-display text-2xl font-black">
                  {formatNumber(k.val)}
                </div>
              </div>
            );
          })}
        </div>

        {/* Studio Quick Shortcuts */}
        <div className="grid grid-cols-1 sm:grid-cols-3 gap-4">
          <Link
            href="/author/pro"
            className="pop-card p-4 flex items-center justify-between hover:opacity-90"
          >
            <div className="flex items-center gap-3">
              <Sparkles className="w-5 h-5 text-amber-400" />
              <div>
                <div className="text-xs font-extrabold">
                  {isPro ? t.authorDashboard.proActiveTitle : t.authorDashboard.upgradeProTitle}
                </div>
                <div
                  style={{ color: tokens.textSecondary }}
                  className="text-[11px]"
                >
                  {t.authorDashboard.proCardSubtitle}
                </div>
              </div>
            </div>
            <ChevronRight className="w-4 h-4" />
          </Link>

          <Link
            href="/author/analytics"
            className="pop-card p-4 flex items-center justify-between hover:opacity-90"
          >
            <div className="flex items-center gap-3">
              <BarChart3
                style={{ color: tokens.accent }}
                className="w-5 h-5"
              />
              <div>
                <div className="text-xs font-extrabold">{t.authorDashboard.analyticsCardTitle}</div>
                <div
                  style={{ color: tokens.textSecondary }}
                  className="text-[11px]"
                >
                  {t.authorDashboard.analyticsCardSubtitle}
                </div>
              </div>
            </div>
            <ChevronRight className="w-4 h-4" />
          </Link>

          <Link
            href="/author/withdrawals"
            className="pop-card p-4 flex items-center justify-between hover:opacity-90"
          >
            <div className="flex items-center gap-3">
              <Banknote className="w-5 h-5 text-emerald-400" />
              <div>
                <div className="text-xs font-extrabold">{t.authorDashboard.withdrawalsCardTitle}</div>
                <div
                  style={{ color: tokens.textSecondary }}
                  className="text-[11px]"
                >
                  {t.authorDashboard.withdrawalsCardSubtitle}
                </div>
              </div>
            </div>
            <ChevronRight className="w-4 h-4" />
          </Link>
        </div>

        {/* Recent Series List */}
        <section className="pop-card p-5 space-y-4">
          <div className="flex items-center justify-between">
            <h2 className="font-display font-extrabold text-base">
              {t.authorDashboard.mySeriesTitlePrefix} ({seriesList.length})
            </h2>
            <Link
              href="/author/series"
              style={{ color: tokens.accent }}
              className="text-xs font-bold hover:underline"
            >
              {t.authorDashboard.manageAllSeriesLink}
            </Link>
          </div>

          {isLoading && seriesList.length === 0 ? (
            <div className="py-8 text-center text-xs">{t.authorDashboard.loadingSeries}</div>
          ) : seriesList.length === 0 ? (
            <div className="py-8 text-center space-y-3">
              <p style={{ color: tokens.textSecondary }} className="text-xs">
                {t.authorDashboard.emptySeriesText}
              </p>
              <Link
                href="/author/series"
                className="pop-btn-primary inline-block px-5 py-2 text-xs"
              >
                {t.authorDashboard.createFirstSeriesBtn}
              </Link>
            </div>
          ) : (
            <div className="divide-y" style={{ borderColor: tokens.border }}>
              {seriesList.slice(0, 6).map((s: any) => {
                const cover = resolveMediaUrl(s.cover_url || s.cover_image);
                const status = String(s.status || "draft").toLowerCase();
                return (
                  <div
                    key={s.id}
                    className="py-3.5 flex flex-wrap items-center justify-between gap-4"
                  >
                    <div className="flex items-center gap-3.5 min-w-0">
                      <div
                        style={{ backgroundColor: tokens.surfaceAlt }}
                        className="w-12 h-16 rounded-xl overflow-hidden shrink-0"
                      >
                        {cover && (
                          <img
                            src={cover}
                            alt={s.title}
                            className="w-full h-full object-cover"
                          />
                        )}
                      </div>
                      <div className="min-w-0">
                        <div className="text-sm font-extrabold truncate">
                          {s.title}
                        </div>
                        <div
                          style={{ color: tokens.textSecondary }}
                          className="text-[11px] flex items-center gap-2.5 mt-0.5"
                        >
                          <span className="uppercase font-bold">
                            {status === "published" ? t.common.published : status === "draft" ? t.common.draft : status}
                          </span>
                          <span>•</span>
                          <span>{t.authorDashboard.typeLabel} {(s.au_type || "classic").toUpperCase()}</span>
                        </div>
                      </div>
                    </div>

                    <div className="flex items-center gap-2">
                      <Link
                        href={`/author/series/${s.id}/episodes`}
                        className="pop-btn-primary px-3.5 py-2 text-xs"
                      >
                        {t.authorDashboard.manageEpisodesAndStudioBtn}
                      </Link>
                    </div>
                  </div>
                );
              })}
            </div>
          )}
        </section>
      </div>
    </AppShell>
  );
}

