"use client";

import React, { useEffect, useState } from "react";
import {
  BarChart3,
  Download,
  Eye,
  Heart,
  Layers,
  Film,
  TrendingUp,
} from "lucide-react";
import { AppShell } from "@/components/layout/app-shell";
import { apiGet, getCached } from "@/lib/api-client";
import { useThemeStore } from "@/lib/theme-store";

export default function AuthorAnalyticsPage() {
  const tokens = useThemeStore((s) => s.getTokens());

  const cachedOv = getCached("author/analytics/overview");
  const [overview, setOverview] = useState<any>(() => cachedOv?.data ?? {});
  const [trend, setTrend] = useState<any[]>([]);
  const [topSeries, setTopSeries] = useState<any[]>([]);
  const [topEpisodes, setTopEpisodes] = useState<any[]>([]);

  useEffect(() => {
    Promise.all([
      apiGet("author/analytics/overview"),
      apiGet("author/analytics/trend"),
      apiGet("author/analytics/top-series"),
      apiGet("author/analytics/top-episodes"),
    ]).then(([ovRes, trRes, tsRes, teRes]) => {
      if (ovRes.success && ovRes.data) setOverview(ovRes.data);
      if (trRes.success) {
        setTrend(
          Array.isArray(trRes.data)
            ? trRes.data
            : Array.isArray(trRes.data?.trend)
            ? trRes.data.trend
            : []
        );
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
    });
  }, []);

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

          <a
            href="/api/proxy/author/analytics/export?format=csv"
            target="_blank"
            rel="noopener noreferrer"
            className="pop-btn-primary px-4 py-2.5 text-xs inline-flex items-center gap-1.5"
          >
            <Download className="w-4 h-4" />
            <span>Export Laporan CSV</span>
          </a>
        </div>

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
                      #{idx + 1} {ep.title || `Episode #${ep.episode_number}`}
                    </span>
                    <span
                      style={{ color: tokens.accent }}
                      className="font-extrabold shrink-0"
                    >
                      {Number(
                        ep.views_count ?? ep.total_views ?? 0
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

