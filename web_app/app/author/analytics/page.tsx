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
} from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/layout/app-shell";
import { apiGet, getCached } from "@/lib/api-client";
import { useAuthStore } from "@/lib/auth-store";
import { useThemeStore } from "@/lib/theme-store";

export default function AuthorAnalyticsPage() {
  const tokens = useThemeStore((s) => s.tokens);
  const { user, switchRole } = useAuthStore();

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
  }, [user?.role]);

  const handleExportCsv = async () => {
    setIsExporting(true);
    setProGateMessage("");
    try {
      const res = await apiGet("author/analytics/export", { format: "csv" }, { forceRefresh: true });
      if (!res.success) {
        if (res.statusCode === 403) {
          setProGateMessage(
            res.message || "Ekspor laporan CSV hanya tersedia untuk Author Pro. Lihat paket untuk membuka fitur ini."
          );
        } else {
          toast.error(res.message || "Gagal mengunduh laporan analitik.");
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
        toast.success("Laporan analitik berhasil diunduh.");
        return;
      }
      toast.error("Server belum menyiapkan berkas laporan. Coba lagi sebentar.");
    } catch {
      toast.error("Gagal mengunduh laporan analitik.");
    } finally {
      setIsExporting(false);
    }
  };

  const stats = overview?.stats ?? overview ?? {};
  const maxTrendVal = Math.max(
    1,
    ...trend.map((t: any) => Number(t.views ?? t.reads ?? t.count ?? 0))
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
              <span>Analitik & Performa Karya</span>
            </h1>
            <p style={{ color: tokens.textSecondary }} className="text-xs">
              Pantau pertumbuhan pembaca, karya terpopuler, dan unduh laporan analitik
            </p>
          </div>

          <button
            type="button"
            onClick={handleExportCsv}
            disabled={isExporting || roleBlocked}
            className="pop-btn-primary px-4 py-2.5 text-xs inline-flex items-center gap-1.5 cursor-pointer disabled:opacity-60"
          >
            <Download className="w-4 h-4" />
            <span>{isExporting ? "Menyiapkan..." : "Export Laporan CSV"}</span>
          </button>
        </div>

        {roleBlocked && (
          <div className="pop-card p-6 border border-amber-500/40 bg-amber-500/10 flex flex-wrap items-center justify-between gap-4">
            <div className="space-y-1 text-xs">
              <div className="font-extrabold text-amber-400">
                Analitik Membutuhkan Mode Author
              </div>
              <p style={{ color: tokens.textSecondary }}>
                Akunmu saat ini sedang berada di mode Reader. Beralih ke Mode Author untuk melihat data performa karya.
              </p>
            </div>
            <button
              type="button"
              onClick={async () => {
                const res = await switchRole("author");
                if (res.success) {
                  toast.success("Berhasil beralih ke Mode Author");
                  await loadAnalytics();
                } else {
                  toast.error(res.message || "Gagal beralih ke Mode Author");
                }
              }}
              className="pop-btn-primary px-4 py-2 text-xs cursor-pointer"
            >
              Aktifkan Mode Author
            </button>
          </div>
        )}

        {proGateMessage && (
          <div role="alert" className="pop-card p-5 border border-amber-500/40 bg-amber-500/10 flex flex-wrap items-center justify-between gap-4">
            <div className="space-y-1 text-xs">
              <div className="font-extrabold text-amber-400">Fitur Author Pro</div>
              <p style={{ color: tokens.textSecondary }}>{proGateMessage}</p>
            </div>
            <Link href="/author/pro" className="pop-btn-primary px-4 py-2 text-xs">
              Lihat paket Author Pro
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
              label: "Total Karya",
              val: Number(stats.total_series ?? 0),
              icon: Layers,
            },
            {
              label: "Total Episode",
              val: Number(stats.total_episodes ?? 0),
              icon: Film,
            },
            {
              label: "Total Views",
              val: Number(stats.total_views ?? 0),
              icon: Eye,
            },
            {
              label: "Total Likes",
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
                  {k.val.toLocaleString("id-ID")}
                </div>
              </div>
            );
          })}
        </div>

        {/* Trend Bar Chart */}
        {trend.length > 0 && (
          <section className="pop-card p-6 space-y-4">
            <h2 className="font-display font-extrabold text-sm flex items-center gap-2">
              <TrendingUp
                style={{ color: tokens.accent }}
                className="w-4 h-4"
              />
              <span>Tren Kunjungan & Pembaca Harian</span>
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
              Top Karya Berdasarkan Pembaca
            </h2>
            {topSeries.length === 0 ? (
              <div
                style={{ color: tokens.textSecondary }}
                className="py-6 text-center text-xs"
              >
                Belum ada data analitik karya.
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
                      {Number(
                        s.total_views ?? s.views_count ?? 0
                      ).toLocaleString("id-ID")}{" "}
                      views
                    </span>
                  </div>
                ))}
              </div>
            )}
          </section>

          <section className="pop-card p-5 space-y-3">
            <h2 className="font-display font-extrabold text-sm">
              Top Episode Terpopuler
            </h2>
            {topEpisodes.length === 0 ? (
              <div
                style={{ color: tokens.textSecondary }}
                className="py-6 text-center text-xs"
              >
                Belum ada data analitik episode.
              </div>
            ) : (
              <div className="divide-y" style={{ borderColor: tokens.border }}>
                {topEpisodes.map((ep: any, idx: number) => (
                  <div
                    key={ep.id ?? idx}
                    className="py-2.5 flex items-center justify-between text-xs"
                  >
                    <span className="font-bold truncate">
                      #{idx + 1} {ep.episode_title || ep.title || `Episode #${ep.episode_number}`}
                    </span>
                    <span
                      style={{ color: tokens.accent }}
                      className="font-extrabold shrink-0"
                    >
                      {Number(
                        ep.view_count ?? ep.views_count ?? ep.total_views ?? 0
                      ).toLocaleString("id-ID")}{" "}
                      views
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

