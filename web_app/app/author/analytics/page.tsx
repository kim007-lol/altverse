"use client";

import React, { useEffect, useState } from "react";
import Link from "next/link";
import {
  BarChart3,
  Download,
  Eye,
  Heart,
  Layers,
  Film,
  TrendingUp,
  Award,
  CheckCircle2,
} from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/layout/app-shell";
import { apiGet, getCached } from "@/lib/api-client";
import { useAuthStore } from "@/lib/auth-store";
import {
  formatAuthorTierLabel,
  formatTierBenefitLabel,
  formatTierReqLabel,
  getAuthorTierStyle,
} from "@/lib/badge-tier-visuals";
import { useThemeStore } from "@/lib/theme-store";
import { useTranslation } from "@/lib/use-translation";

export default function AuthorAnalyticsPage() {
  const tokens = useThemeStore((s) => s.tokens);
  const { user, switchRole } = useAuthStore();
  const { t, tr, locale, formatNumber } = useTranslation();

  const cachedOv = getCached("author/analytics/overview");
  const [overview, setOverview] = useState<any>(() => cachedOv?.data ?? {});
  const [trend, setTrend] = useState<any[]>([]);
  const [topSeries, setTopSeries] = useState<any[]>([]);
  const [topEpisodes, setTopEpisodes] = useState<any[]>([]);
  const [isLoading, setIsLoading] = useState<boolean>(!cachedOv?.data);
  const [isExporting, setIsExporting] = useState<boolean>(false);
  const [roleBlocked, setRoleBlocked] = useState<boolean>(false);
  const [proGateMessage, setProGateMessage] = useState("");

  const loadAnalytics = async () => {
    setIsLoading(true);
    const [ovRes, trRes, tsRes, teRes] = await Promise.all([
      apiGet("author/analytics/overview", undefined, { forceRefresh: true }),
      apiGet("author/analytics/trend", undefined, { forceRefresh: true }),
      apiGet("author/analytics/top-series", undefined, { forceRefresh: true }),
      apiGet("author/analytics/top-episodes", undefined, { forceRefresh: true }),
    ]);
    if (ovRes.statusCode === 403 || trRes.statusCode === 403) {
      setRoleBlocked(true);
      setIsLoading(false);
      return;
    }
    setRoleBlocked(false);
    if (ovRes.success && ovRes.data) setOverview(ovRes.data);
    if (trRes.success) {
      const td = trRes.data;
      if (Array.isArray(td)) {
        setTrend(td);
      } else if (Array.isArray(td?.trend)) {
        setTrend(td.trend);
      } else if (Array.isArray(td?.views) && Array.isArray(td?.labels)) {
        setTrend(
          td.labels.map((label: string, idx: number) => ({
            label,
            views: Number(td.views[idx] ?? 0),
          }))
        );
      } else {
        setTrend([]);
      }
    }
    if (tsRes.success) {
      setTopSeries(
        Array.isArray(tsRes.data)
          ? tsRes.data
          : Array.isArray(tsRes.data?.series)
          ? tsRes.data.series
          : []
      );
    }
    if (teRes.success) {
      setTopEpisodes(
        Array.isArray(teRes.data)
          ? teRes.data
          : Array.isArray(teRes.data?.episodes)
          ? teRes.data.episodes
          : []
      );
    }
    setIsLoading(false);
  };

  useEffect(() => {
    loadAnalytics();
  }, [user?.role, locale]);

  const handleExportCsv = async () => {
    setIsExporting(true);
    setProGateMessage("");
    try {
      const res = await apiGet("author/analytics/export", { format: "csv" }, { forceRefresh: true });
      if (!res.success) {
        if (res.statusCode === 403) {
          setProGateMessage(
            res.message || t.authorAnalytics.proCsvGateError
          );
        } else {
          toast.error(res.message || t.authorAnalytics.downloadFailedToast);
        }
        return;
      }
      const downloadUrl = res.data?.download_url;
      if (res.success && typeof downloadUrl === "string" && downloadUrl) {
        const a = document.createElement("a");
        a.href = downloadUrl;
        a.download = res.data?.filename || "altverse-analytics.csv";
        a.target = "_blank";
        a.rel = "noopener noreferrer";
        document.body.appendChild(a);
        a.click();
        a.remove();
        toast.success(t.authorAnalytics.reportDownloadedToast);
        return;
      }
      toast.error(t.authorAnalytics.reportNotReadyToast);
    } catch {
      toast.error(t.authorAnalytics.downloadFailedToast);
    } finally {
      setIsExporting(false);
    }
  };

  const stats = overview?.stats ?? overview ?? {};
  const maxTrendVal = Math.max(
    1,
    ...trend.map((pt: any) => Number(pt.views ?? pt.reads ?? pt.count ?? 0))
  );

  return (
    <AppShell>
      <div className="space-y-6">
        <div className="flex flex-wrap items-center justify-between gap-4">
          <div>
            <h1 className="font-display text-2xl font-extrabold flex items-center gap-2">
              <BarChart3
                style={{ color: tokens.accent }}
                className="w-6 h-6"
              />
              <span>{t.authorAnalytics.title}</span>
            </h1>
            <p style={{ color: tokens.textSecondary }} className="text-xs">
              {t.authorAnalytics.subtitle}
            </p>
          </div>

          <button
            type="button"
            onClick={handleExportCsv}
            disabled={isExporting || roleBlocked}
            className="pop-btn-primary px-4 py-2.5 text-xs inline-flex items-center gap-1.5 cursor-pointer disabled:opacity-60"
          >
            <Download className="w-4 h-4" />
            <span>{isExporting ? t.authorAnalytics.preparing : t.authorAnalytics.exportCsvBtn}</span>
          </button>
        </div>

        {roleBlocked && (
          <div className="pop-card p-6 border border-amber-500/40 bg-amber-500/10 flex flex-wrap items-center justify-between gap-4">
            <div className="space-y-1 text-xs">
              <div className="font-extrabold text-amber-400">
                {t.authorAnalytics.authorModeRequiredTitle}
              </div>
              <p style={{ color: tokens.textSecondary }}>
                {t.authorAnalytics.authorModeRequiredDesc}
              </p>
            </div>
            <button
              type="button"
              onClick={async () => {
                const res = await switchRole("author");
                if (res.success) {
                  toast.success(t.authorAnalytics.switchedToAuthorToast);
                  await loadAnalytics();
                } else {
                  toast.error(res.message || t.authorAnalytics.switchToAuthorFailedToast);
                }
              }}
              className="pop-btn-primary px-4 py-2 text-xs cursor-pointer"
            >
              {t.authorAnalytics.activateAuthorModeBtn}
            </button>
          </div>
        )}

        {proGateMessage && (
          <div role="alert" className="pop-card p-5 border border-amber-500/40 bg-amber-500/10 flex flex-wrap items-center justify-between gap-4">
            <div className="space-y-1 text-xs">
              <div className="font-extrabold text-amber-400">{t.authorAnalytics.authorProFeatureTitle}</div>
              <p style={{ color: tokens.textSecondary }}>{proGateMessage}</p>
            </div>
            <Link href="/author/pro" className="pop-btn-primary px-4 py-2 text-xs">
              {t.authorAnalytics.viewAuthorProPlansBtn}
            </Link>
          </div>
        )}

        {isLoading && (
          <div className="grid grid-cols-2 lg:grid-cols-4 gap-4 animate-pulse">
            {Array.from({ length: 4 }).map((_, i) => (
              <div
                key={i}
                style={{ backgroundColor: tokens.surface }}
                className="h-24 rounded-2xl"
              />
            ))}
          </div>
        )}

        {/* KPI Cards */}
        <div className="grid grid-cols-2 lg:grid-cols-4 gap-4">
          {[
            {
              label: t.authorAnalytics.kpiTotalSeries,
              val: Number(stats.total_series ?? 0),
              icon: Layers,
            },
            {
              label: t.authorAnalytics.kpiTotalEpisodes,
              val: Number(stats.total_episodes ?? 0),
              icon: Film,
            },
            {
              label: t.authorAnalytics.kpiTotalViews,
              val: Number(stats.total_views ?? 0),
              icon: Eye,
            },
            {
              label: t.authorAnalytics.kpiTotalLikes,
              val: Number(stats.total_likes ?? 0),
              icon: Heart,
            },
          ].map((k, idx) => {
            const Icon = k.icon;
            return (
              <div key={idx} className="pop-card p-5 space-y-1.5">
                <div className="flex items-center justify-between">
                  <span
                    style={{ color: tokens.textSecondary }}
                    className="text-xs font-bold"
                  >
                    {k.label}
                  </span>
                  <Icon style={{ color: tokens.accent }} className="w-4 h-4" />
                </div>
                <div className="font-display text-2xl font-black">
                  {formatNumber(k.val)}
                </div>
              </div>
            );
          })}
        </div>

        {/* Author Tier & Progression Panel */}
        {!roleBlocked && !isLoading && (
          (() => {
            const currentTier = String(overview?.author_tier || user?.author_tier || "bronze");
            const tierStyle = getAuthorTierStyle(currentTier);
            const tierProgress = overview?.tier_progress ?? {};
            const benefits: string[] = Array.isArray(tierProgress?.benefits)
              ? tierProgress.benefits
              : [];
            const nextTierKey =
              overview?.next_tier ||
              Object.keys(tierProgress).find((k) => k !== "benefits") ||
              "";
            const nextStep = nextTierKey ? tierProgress[nextTierKey] : null;
            const reqMap: Record<string, any> = nextStep?.required ?? {};
            const curMap: Record<string, any> = nextStep?.current ?? {};
            const reqKeys = Object.keys(reqMap);

            return (
              <section className="pop-card p-5 sm:p-6 space-y-4">
                <div className="flex flex-wrap items-center justify-between gap-3">
                  <div className="flex items-center gap-3">
                    <div
                      style={{
                        backgroundColor: tierStyle.badgeBg,
                        borderColor: tierStyle.badgeBorder,
                      }}
                      className="w-11 h-11 rounded-2xl border flex items-center justify-center shrink-0"
                    >
                      <Award
                        className="w-5 h-5"
                        style={{ color: tierStyle.iconColor }}
                      />
                    </div>
                    <div>
                      <div className="flex items-center gap-2 flex-wrap">
                        <h2 className="font-display font-extrabold text-sm">
                          {tr("Creator Tier Progression", "Progres Tier Kreator")}
                        </h2>
                        <span
                          style={{
                            backgroundColor: tierStyle.badgeBg,
                            borderColor: tierStyle.badgeBorder,
                            color: tierStyle.badgeText,
                          }}
                          className="px-2.5 py-0.5 rounded-full border text-[10px] font-extrabold uppercase tracking-wider"
                        >
                          {formatAuthorTierLabel(currentTier, tr)}
                        </span>
                      </div>
                      <p
                        style={{ color: tokens.textSecondary }}
                        className="text-xs mt-0.5"
                      >
                        {nextTierKey
                          ? tr(
                              `Meet the targets below to automatically upgrade to ${formatAuthorTierLabel(nextTierKey, tr)}.`,
                              `Capai target di bawah untuk naik otomatis ke ${formatAuthorTierLabel(nextTierKey, tr)}.`
                            )
                          : tr(
                              "You have reached the highest Creator Tier on AltVerse!",
                              "Kamu sudah mencapai Tier Kreator tertinggi di AltVerse!"
                            )}
                      </p>
                    </div>
                  </div>
                </div>

                {benefits.length > 0 && (
                  <div className="flex flex-wrap gap-2">
                    {benefits.map((b) => (
                      <span
                        key={b}
                        style={{
                          backgroundColor: tokens.surfaceAlt,
                          borderColor: tokens.border,
                        }}
                        className="px-2.5 py-1 rounded-xl border text-[11px] font-bold inline-flex items-center gap-1.5"
                      >
                        <CheckCircle2 className="w-3.5 h-3.5 text-emerald-400 shrink-0" />
                        <span>{formatTierBenefitLabel(b, tr)}</span>
                      </span>
                    ))}
                  </div>
                )}

                {reqKeys.length > 0 && (
                  <div className="grid grid-cols-1 sm:grid-cols-2 gap-3 pt-1">
                    {reqKeys.map((key) => {
                      const reqVal = reqMap[key];
                      const curVal = curMap[key];
                      const isBool = typeof reqVal === "boolean";
                      const met = isBool
                        ? Boolean(curVal)
                        : Number(curVal ?? 0) >= Number(reqVal ?? 1);
                      const pct = isBool
                        ? met
                          ? 100
                          : 0
                        : Math.min(
                            100,
                            Math.round(
                              (Number(curVal ?? 0) /
                                Math.max(1, Number(reqVal ?? 1))) *
                                100
                            )
                          );

                      return (
                        <div
                          key={key}
                          style={{
                            backgroundColor: tokens.surfaceAlt,
                            borderColor: tokens.border,
                          }}
                          className="p-3.5 rounded-xl border space-y-2"
                        >
                          <div className="flex items-center justify-between text-xs font-bold">
                            <span>{formatTierReqLabel(key, tr)}</span>
                            <span className={met ? "text-emerald-400" : ""}>
                              {isBool
                                ? met
                                  ? tr("Completed", "Tercapai")
                                  : tr("Not Yet", "Belum")
                                : `${formatNumber(curVal ?? 0)} / ${formatNumber(reqVal ?? 0)}`}
                            </span>
                          </div>
                          <div
                            style={{ backgroundColor: tokens.surface }}
                            className="w-full h-2 rounded-full overflow-hidden"
                          >
                            <div
                              style={{
                                width: `${pct}%`,
                                backgroundColor: met ? "#10b981" : tokens.accent,
                              }}
                              className="h-full rounded-full transition-all"
                            />
                          </div>
                        </div>
                      );
                    })}
                  </div>
                )}
              </section>
            );
          })()
        )}

        {/* Trend Bar Chart */}
        {trend.length > 0 && (
          <section className="pop-card p-6 space-y-4">
            <h2 className="font-display font-extrabold text-sm flex items-center gap-2">
              <TrendingUp
                style={{ color: tokens.accent }}
                className="w-4 h-4"
              />
              <span>{t.authorAnalytics.dailyTrendTitle}</span>
            </h2>
            <div className="h-44 flex items-end gap-2 pt-4">
              {trend.slice(-14).map((pt: any, idx: number) => {
                const v = Number(pt.views ?? pt.reads ?? pt.count ?? 0);
                const hPct = Math.max(8, Math.round((v / maxTrendVal) * 100));
                return (
                  <div
                    key={idx}
                    className="flex-1 flex flex-col items-center gap-1.5 h-full justify-end"
                  >
                    <span className="text-[10px] font-bold">{v}</span>
                    <div
                      style={{
                        height: `${hPct}%`,
                        backgroundColor: tokens.accent,
                      }}
                      className="w-full rounded-t-lg transition-all"
                    />
                    <span
                      style={{ color: tokens.textSecondary }}
                      className="text-[9px] truncate max-w-full"
                    >
                      {String(pt.date || pt.label || idx + 1).slice(-5)}
                    </span>
                  </div>
                );
              })}
            </div>
          </section>
        )}

        {/* Top Series & Top Episodes */}
        <div className="grid grid-cols-1 md:grid-cols-2 gap-5">
          <section className="pop-card p-5 space-y-3">
            <h2 className="font-display font-extrabold text-sm">
              {t.authorAnalytics.topSeriesTitle}
            </h2>
            {topSeries.length === 0 ? (
              <div
                style={{ color: tokens.textSecondary }}
                className="py-6 text-center text-xs"
              >
                {t.authorAnalytics.emptySeriesAnalytics}
              </div>
            ) : (
              <div className="divide-y" style={{ borderColor: tokens.border }}>
                {topSeries.map((s: any, idx: number) => (
                  <div
                    key={s.id ?? idx}
                    className="py-2.5 flex items-center justify-between text-xs"
                  >
                    <span className="font-bold truncate">
                      #{idx + 1} {s.title}
                    </span>
                    <span
                      style={{ color: tokens.accent }}
                      className="font-extrabold shrink-0"
                    >
                      {formatNumber(s.total_views ?? s.views_count ?? 0)}{" "}
                      {t.common.views.toLowerCase()}
                    </span>
                  </div>
                ))}
              </div>
            )}
          </section>

          <section className="pop-card p-5 space-y-3">
            <h2 className="font-display font-extrabold text-sm">
              {t.authorAnalytics.topEpisodesTitle}
            </h2>
            {topEpisodes.length === 0 ? (
              <div
                style={{ color: tokens.textSecondary }}
                className="py-6 text-center text-xs"
              >
                {t.authorAnalytics.emptyEpisodeAnalytics}
              </div>
            ) : (
              <div className="divide-y" style={{ borderColor: tokens.border }}>
                {topEpisodes.map((ep: any, idx: number) => (
                  <div
                    key={ep.id ?? idx}
                    className="py-2.5 flex items-center justify-between text-xs"
                  >
                    <span className="font-bold truncate">
                      #{idx + 1} {ep.episode_title || ep.title || `${t.common.episode} #${ep.episode_number}`}
                    </span>
                    <span
                      style={{ color: tokens.accent }}
                      className="font-extrabold shrink-0"
                    >
                      {formatNumber(ep.view_count ?? ep.views_count ?? ep.total_views ?? 0)}{" "}
                      {t.common.views.toLowerCase()}
                    </span>
                  </div>
                ))}
              </div>
            )}
          </section>
        </div>
      </div>
    </AppShell>
  );
}

