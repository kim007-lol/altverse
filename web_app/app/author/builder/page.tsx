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
} from "lucide-react";
import { AppShell } from "@/components/layout/app-shell";
import { apiGet, getCached, resolveMediaUrl } from "@/lib/api-client";
import { auSeriesFormat, authorStudioPath, supportsQuickPageEditor } from "@/lib/au-studio-navigation";
import { useThemeStore } from "@/lib/theme-store";
import { useAuthStore } from "@/lib/auth-store";

export default function AuBuilderHubPage() {
  const tokens = useThemeStore((s) => s.tokens);
  const accountId = useAuthStore((s) => s.user?.id);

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
    (item) => Number(item.id) === selectedSeriesId,
  );
  const selectedFormat = auSeriesFormat(selectedSeries?.au_type);
  const isModernSeries = selectedFormat === "modern";

  useEffect(() => {
    if (!accountId) return;
    let active = true;
    setLoading(true);
    setLoadError("");
    apiGet("author/series", { per_page: 100 }, { forceRefresh: true, allowStaleFallback: false }).then((res) => {
      if (!active) return;
      if (res.success) {
        const list = extractList(res.data);
        setSeriesList(list);
        setSelectedSeriesId((previous) => list.some((s) => Number(s.id) === previous) ? previous : list.length ? Number(list[0].id) : null);
      } else {
        setLoadError(res.message || "Karya belum dapat dimuat. Coba lagi.");
      }
      setLoading(false);
    });
    return () => { active = false; };
  }, [accountId, reload]);

  useEffect(() => {
    if (!selectedSeriesId) {
      setEpisodes([]);
      setEpisodesSeriesId(null);
      return;
    }
    let active = true;
    setEpisodeError("");
    setEpisodesSeriesId(null);
    apiGet(`author/series/${selectedSeriesId}/episodes`).then((res) => {
      if (!active) return;
      if (!res.success) setEpisodeError(res.message || "Episode belum dapat dimuat. Coba lagi.");
      const list = res.success
        ? Array.isArray(res.data)
          ? res.data
          : Array.isArray(res.data?.episodes)
            ? res.data.episodes
            : []
        : [];
      setEpisodes(list);
      setEpisodesSeriesId(selectedSeriesId);
    }).catch(() => {
      if (!active) return;
      setEpisodes([]);
      setEpisodeError("Episode belum dapat dimuat. Periksa koneksi dan coba lagi.");
      setEpisodesSeriesId(selectedSeriesId);
    });
    return () => { active = false; };
  }, [selectedSeriesId, reload]);

  return (
    <AppShell>
      <div className="space-y-6">
        <div className="flex flex-wrap items-center justify-between gap-4">
          <div>
            <h1 className="font-display text-2xl font-extrabold flex items-center gap-2">
              <Wand2 style={{ color: tokens.accent }} className="w-6 h-6" />
              <span>AU Builder Studio Hub</span>
            </h1>
            <p style={{ color: tokens.textSecondary }} className="text-xs">
              Pilih karya dan episode untuk langsung membuka Classic AU Studio, Modern Phone Studio, atau Visual Page Editor
            </p>
          </div>

          <Link
            href="/author/series"
            className="pop-btn-primary px-4 py-2.5 text-xs flex items-center gap-1.5"
          >
            <Layers className="w-4 h-4" />
            <span>Buat / Kelola Karya</span>
          </Link>
        </div>

        <Link href="/classic-playground" className="pop-card block p-4 text-sm font-bold">Coba Classic Studio tanpa login <span className="text-xs font-normal">· Tulis satu slide lalu lanjutkan ke serialmu</span></Link>

        {/* 3 Studio Modes Overview Banner */}
        <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
          <div className="pop-card p-5 space-y-2">
            <MessageSquare
              style={{ color: tokens.accent }}
              className="w-6 h-6"
            />
            <div className="font-display font-extrabold text-sm">
              1. Classic AU Studio
            </div>
            <p style={{ color: tokens.textSecondary }} className="text-xs">
              Susun balon chat WhatsApp/iMessage, kartu postingan X (Twitter), narasi novel, dan sisipan foto dengan Live Preview.
            </p>
          </div>

          <div className="pop-card p-5 space-y-2">
            <Smartphone style={{ color: tokens.accent }} className="w-6 h-6" />
            <div className="font-display font-extrabold text-sm flex items-center gap-2">
              <span>2. Modern Phone Studio</span>
              <span className="px-2 py-0.5 rounded-md text-[10px] bg-amber-400 text-zinc-950 font-black">
                INTERAKTIF
              </span>
            </div>
            <p style={{ color: tokens.textSecondary }} className="text-xs">
              Rancang simulasi HP utuh: Lockscreen, Passcode & Clue, InstaFeed, Notes, Galeri, Checkpoint, dan Panggilan Masuk.
            </p>
          </div>

          <div className="pop-card p-5 space-y-2">
            <ImageIcon className="w-6 h-6 text-sky-400" />
            <div className="font-display font-extrabold text-sm">
              3. Visual Page & BGM Editor
            </div>
            <p style={{ color: tokens.textSecondary }} className="text-xs">
              Unggah halaman visual resolusi tinggi, atur urutan halaman, dan tambahkan musik latar (BGM) episode.
            </p>
          </div>
        </div>

        {/* Series & Episode Picker */}
        <div className="pop-card p-6 space-y-5">
          <div className="space-y-2">
            <label className="block text-xs font-extrabold uppercase tracking-wider">
              Pilih Karya untuk Diedit:
            </label>
            <div className="flex flex-wrap gap-2">
              {loading && <p role="status" className="text-sm">Memuat karya...</p>}
              {!loading && loadError && <div role="alert" className="space-y-2 text-sm"><p>{loadError}</p><button type="button" className="pop-btn-outline px-3 py-2" onClick={() => setReload((v) => v + 1)}>Coba lagi</button></div>}
              {!loading && !loadError && seriesList.length === 0 && <p className="text-sm">Belum ada karya. Pilih Buat / Kelola Karya untuk memulai cerita pertamamu.</p>}
              {seriesList.map((s: any) => {
                const active = selectedSeriesId === s.id;
                return (
                  <button
                    key={s.id}
                    onClick={() => {
                      setEpisodes([]);
                      setEpisodesSeriesId(null);
                      setSelectedSeriesId(Number(s.id));
                    }}
                    style={{
                      backgroundColor: active
                        ? tokens.accent
                        : tokens.surfaceAlt,
                      color: active ? "#fff" : tokens.textPrimary,
                      borderColor: active ? tokens.accent : tokens.border,
                    }}
                    className="px-4 py-2 rounded-xl border text-xs font-bold flex items-center gap-2 cursor-pointer"
                  >
                    {s.cover_url && (
                      <img
                        src={resolveMediaUrl(s.cover_url)}
                        alt={s.title}
                        className="w-5 h-5 rounded object-cover"
                      />
                    )}
                    <span>{s.title}</span>
                  </button>
                );
              })}
            </div>
          </div>

          {selectedSeriesId && (
            <div className="space-y-3 pt-3 border-t" style={{ borderColor: tokens.border }}>
              <div className="flex items-center justify-between">
                <h3 className="font-display font-extrabold text-sm">
                  Pilih Episode untuk Masuk ke Kanvas Studio ({episodes.length})
                </h3>
                <Link
                  href={`/author/series/${selectedSeriesId}/episodes`}
                  style={{ color: tokens.accent }}
                  className="text-xs font-bold hover:underline"
                >
                  + Tambah Episode Baru
                </Link>
              </div>

              {episodesSeriesId !== selectedSeriesId ? (
                <div className="py-6 text-center text-xs" style={{ color: tokens.textSecondary }}>
                  Memuat episode untuk karya yang dipilih...
                </div>
              ) : episodeError ? (
                <div role="alert" className="space-y-2 py-6 text-sm"><p>{episodeError}</p><button type="button" className="pop-btn-outline px-3 py-2" onClick={() => setReload((v) => v + 1)}>Coba lagi</button></div>
              ) : episodes.length === 0 ? (
                <div className="py-6 text-center text-xs">
                  Karya ini belum memiliki episode.{" "}
                  <Link
                    href={`/author/series/${selectedSeriesId}/episodes`}
                    style={{ color: tokens.accent }}
                    className="font-bold underline"
                  >
                    Buat episode sekarang
                  </Link>
                </div>
              ) : (
                <div className="grid grid-cols-1 md:grid-cols-2 gap-3">
                  {episodes.map((ep: any, idx: number) => (
                    <div
                      key={ep.id}
                      style={{
                        backgroundColor: tokens.surfaceAlt,
                        borderColor: tokens.border,
                      }}
                      className="p-4 rounded-2xl border flex flex-col justify-between space-y-3"
                    >
                      <div className="font-display font-extrabold text-sm">
                        #{ep.episode_number ?? idx + 1} - {ep.title}
                      </div>
                      <div className="flex flex-wrap gap-2">
                        {selectedFormat === "modern" ? (
                          <Link
                            href={authorStudioPath(selectedFormat, ep.id, selectedSeriesId) || "/author/series"}
                            style={{
                              backgroundColor: tokens.surface,
                              borderColor: tokens.border,
                            }}
                            className="px-3 py-1.5 rounded-lg border text-xs font-bold inline-flex items-center gap-1"
                          >
                            <Sparkles
                              style={{ color: tokens.accent }}
                              className="w-3.5 h-3.5"
                            />
                            <span>Buka AU Modern Studio</span>
                          </Link>
                        ) : selectedFormat === "classic" ? (
                          <Link
                            href={authorStudioPath(selectedFormat, ep.id, selectedSeriesId) || "/author/series"}
                            className="pop-btn-primary px-3 py-1.5 text-xs inline-flex items-center gap-1"
                          >
                            <MessageSquare className="w-3.5 h-3.5" />
                            <span>Buka AU Classic Studio</span>
                          </Link>
                        ) : (
                          <span className="px-3 py-1.5 rounded-xl border text-xs" style={{ borderColor: tokens.border, color: tokens.textSecondary }}>
                            Memuat format karya...
                          </span>
                        )}
                        {supportsQuickPageEditor(selectedFormat) && (
                          <Link
                            href={`/author/episodes/${ep.id}/pages?seriesId=${selectedSeriesId}`}
                            style={{
                              backgroundColor: tokens.surface,
                              borderColor: tokens.border,
                            }}
                            className="px-3 py-1.5 rounded-xl border text-xs font-bold inline-flex items-center gap-1"
                          >
                            <BookOpen className="w-3.5 h-3.5 text-sky-400" />
                            <span>Halaman & BGM</span>
                          </Link>
                        )}
                      </div>
                    </div>
                  ))}
                </div>
              )}
            </div>
          )}
        </div>
      </div>
    </AppShell>
  );
}

