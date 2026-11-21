"use client";

import React, { useEffect, useRef, useState } from "react";
import Link from "next/link";
import { useParams, useRouter } from "next/navigation";
import {
  ArrowLeft,
  Plus,
  MessageSquare,
  Smartphone,
  Image as ImageIcon,
  Send,
  Trash2,
  Coins,
  X,
} from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/layout/app-shell";
import {
  apiDelete,
  apiGet,
  apiPost,
  getCached,
} from "@/lib/api-client";
import { useThemeStore } from "@/lib/theme-store";
import { AuthorEpisodeEditor } from "@/components/shared/author-episode-editor";
import { externalReviewLabel } from "@/lib/external-link-reader";
import { useAuthStore } from "@/lib/auth-store";
import { AIStoryMemoryButton, AIStoryPartner } from "@/components/studio/ai/ai-story-partner";

export default function AuthorEpisodeManagementPage() {
  const params = useParams();
  const router = useRouter();
  const seriesId = Number(params?.id);
  const tokens = useThemeStore((s) => s.tokens);
  const { user, isInitialized } = useAuthStore();
  const loadVersion = useRef(0);

  const extractEpisodes = (d: any): any[] => {
    if (!d) return [];
    if (Array.isArray(d)) return d;
    if (Array.isArray(d.episodes)) return d.episodes;
    if (Array.isArray(d.items)) return d.items;
    return [];
  };

  const cachedEps = user && isInitialized ? getCached(`author/series/${seriesId}/episodes`) : null;
  const [episodes, setEpisodes] = useState<any[]>(() =>
    extractEpisodes(cachedEps?.data)
  );
  const [series, setSeries] = useState<any>(null);
  const [isLoading, setIsLoading] = useState<boolean>(!cachedEps?.data);
  const [loadError, setLoadError] = useState("");

  // Create Episode Modal
  const [showCreateModal, setShowCreateModal] = useState(false);
  const [editingEpisode, setEditingEpisode] = useState<any>(null);
  const externalEntryConsumed = useRef(false);
  const hasSeriesFormat = Boolean(user && isInitialized) && (series?.au_type === "classic" || series?.au_type === "modern");
  const isModernSeries = series?.au_type === "modern";
  useEffect(() => {
    if (!isModernSeries || externalEntryConsumed.current) return;
    if (new URLSearchParams(window.location.search).get("newSource") !== "external") return;
    externalEntryConsumed.current = true;
    setEditingEpisode({ modern_source_type: "external_link" });
    setShowCreateModal(true);
    window.history.replaceState(null, "", window.location.pathname);
  }, [isModernSeries]);

  const loadData = async (force = false) => {
    if (!isInitialized || !user || !seriesId) return;
    const version = ++loadVersion.current;
    setLoadError("");
    if (force) setIsLoading(true);
    const [epRes, sRes] = await Promise.all([
      apiGet(`author/series/${seriesId}/episodes`, undefined, {
        forceRefresh: force,
      }),
      apiGet(`author/series/${seriesId}`, undefined, { forceRefresh: force }),
    ]);
    if (version !== loadVersion.current) return;
    if (epRes.success) {
      const list = extractEpisodes(epRes.data);
      setEpisodes(list);

    }
    if (sRes.success && sRes.data) {
      const loadedSeries = sRes.data.series ?? sRes.data;
      setSeries(loadedSeries);
      if (!["classic", "modern"].includes(loadedSeries.au_type)) setLoadError("Format karya belum terbaca. Muat ulang sebelum memilih Studio.");
    } else setLoadError(sRes.message || "Karya belum dapat dimuat. Periksa koneksi lalu coba lagi.");
    if (!epRes.success) setLoadError(epRes.message || "Daftar episode belum dapat dimuat. Coba lagi.");
    setIsLoading(false);
  };

  useEffect(() => {
    setSeries(null);
    setEpisodes([]);
    setIsLoading(true);
    setLoadError("");
    if (!seriesId || !isInitialized || !user) return;
    void loadData(true);
    return () => { loadVersion.current++; };
  }, [seriesId, user?.id, isInitialized]);

  const handlePublishEpisode = async (epId: number) => {
    const res = await apiPost(`author/episodes/${epId}/publish`, {});
    if (res.success) {
      toast.success("Episode berhasil dipublikasikan!");
      loadData(true);
    } else {
      toast.error(res.message || "Gagal mempublikasikan episode");
    }
  };

  const handleDeleteEpisode = async (epId: number, epTitle: string) => {
    if (!window.confirm(`Hapus episode "${epTitle}"?`)) return;
    const res = await apiDelete(`author/episodes/${epId}`);
    if (res.success) {
      toast.success("Episode dihapus");
      setEpisodes((prev) => prev.filter((x) => x.id !== epId));
    } else {
      toast.error(res.message || "Gagal menghapus episode");
    }
  };

  return (
    <AppShell>
      <div className="space-y-6">
        <div className="flex flex-wrap items-center justify-between gap-4">
          <div className="space-y-1">
            <button
              onClick={() => router.push("/author/series")}
              style={{ color: tokens.textSecondary }}
              className="inline-flex items-center gap-1.5 text-xs font-bold hover:underline cursor-pointer"
            >
              <ArrowLeft className="w-4 h-4" />
              <span>Kembali ke Daftar Karya</span>
            </button>
            <h1 className="font-display text-2xl font-extrabold">
              Episode: {series?.title || `Karya #${seriesId}`}
            </h1>
            <p style={{ color: tokens.textSecondary }} className="text-xs">
              {!hasSeriesFormat
                ? "Format karya sedang dimuat. Pilihan Studio tersedia setelah format berhasil dibaca."
                : isModernSeries
                ? "Karya ini memakai AU Modern. Buka Studio Modern untuk mengatur simulasi ponsel, adegan, pilihan, dan pratinjau pembaca."
                : "Karya ini memakai AU Classic. Buka Studio Classic untuk menyusun panel, chat, narasi, media, dan pratinjau carousel."}
            </p>
          </div>

          <button
            onClick={() => { setEditingEpisode(null); setShowCreateModal(true); }}
            disabled={!hasSeriesFormat}
            className="pop-btn-primary px-5 py-2.5 text-xs flex items-center gap-2 cursor-pointer"
          >
            <Plus className="w-4 h-4" />
            <span>Tambah Episode Baru</span>
          </button>
          <AIStoryMemoryButton seriesId={seriesId} />
        </div>

        {loadError && <div role="alert" className="pop-card space-y-3 p-4 text-sm">
          <p className="text-pretty">{loadError}</p>
          <button type="button" disabled={isLoading} className="pop-btn-outline min-h-10 px-3 py-2 text-xs" onClick={() => void loadData(true)}>Muat ulang karya</button>
        </div>}

        {/* Episodes List */}
        {isLoading ? (
          <div className="space-y-3">
            {Array.from({ length: 3 }).map((_, i) => (
              <div
                key={i}
                style={{ backgroundColor: tokens.surface }}
                className="h-24 rounded-2xl animate-pulse"
              />
            ))}
          </div>
        ) : episodes.length === 0 ? (
          <div className="pop-card p-10 text-center space-y-3">
            <div className="font-display font-bold text-sm">
              Belum ada episode di karya ini
            </div>
            <button
              onClick={() => { setEditingEpisode(null); setShowCreateModal(true); }}
              className="pop-btn-primary px-5 py-2 text-xs cursor-pointer"
            >
              + Buat Episode Pertama
            </button>
          </div>
        ) : (
          <div className="space-y-3">
            {episodes.map((ep: any, idx: number) => {
              const epNum = ep.episode_number ?? idx + 1;
              const status = String(ep.status || "draft").toLowerCase();
              const price = Number(ep.coin_price ?? ep.price ?? 0);

              return (
                <div
                  key={ep.id}
                  className="pop-card p-4 sm:p-5 flex flex-col lg:flex-row lg:items-center justify-between gap-4"
                >
                  <div className="space-y-1">
                    <div className="flex items-center gap-2 flex-wrap">
                      <span
                        style={{
                          backgroundColor: tokens.surfaceAlt,
                          color: tokens.accent,
                        }}
                        className="px-2.5 py-0.5 rounded-lg text-xs font-extrabold"
                      >
                        Episode #{epNum}
                      </span>
                      <span
                        className={`px-2 py-0.5 rounded-md text-[10px] font-extrabold uppercase ${
                          status === "published"
                            ? "bg-emerald-500/20 text-emerald-400"
                            : "bg-amber-500/20 text-amber-400"
                        }`}
                      >
                        {status}
                      </span>
                      {price > 0 && (
                        <span className="px-2 py-0.5 rounded-md text-[10px] font-extrabold bg-amber-500/20 text-amber-400 inline-flex items-center gap-1">
                          <Coins className="w-3 h-3" />
                          <span>{price} Koin</span>
                        </span>
                      )}
                    </div>
                    <h3 className="font-display font-extrabold text-base">
                      {ep.title || `Episode ${epNum}`}
                    </h3>
                  </div>

                  {/* Direct Studio Launchers */}
                  <div className="flex flex-wrap items-center gap-2">
                    {!hasSeriesFormat ? (
                      <span className="px-3.5 py-2 rounded-xl border text-xs" style={{ borderColor: tokens.border, color: tokens.textSecondary }}>
                        Memuat format karya...
                      </span>
                    ) : isModernSeries && ep.modern_source_type === "external_link" ? (
                      <button type="button" className="pop-btn-outline px-3 py-2 text-xs" onClick={() => { setEditingEpisode(ep); setShowCreateModal(true); }}>Edit tautan · {externalReviewLabel(ep.external_review_status)}</button>
                    ) : isModernSeries ? (
                      <Link
                        href={`/author/episodes/${ep.id}/modern-studio?seriesId=${seriesId}`}
                        style={{
                          backgroundColor: tokens.surfaceAlt,
                          borderColor: tokens.border,
                        }}
                        className="px-3.5 py-2 rounded-lg border text-xs font-bold inline-flex items-center gap-1.5 hover:opacity-85"
                      >
                        <Smartphone
                          style={{ color: tokens.accent }}
                          className="w-3.5 h-3.5"
                        />
                        <span>Buka Studio AU Modern</span>
                      </Link>
                    ) : (
                      <Link
                        href={`/author/episodes/${ep.id}/classic-studio?seriesId=${seriesId}`}
                        style={{
                          backgroundColor: tokens.surfaceAlt,
                          borderColor: tokens.border,
                        }}
                        className="px-3.5 py-2 rounded-xl border text-xs font-bold inline-flex items-center gap-1.5 hover:opacity-85"
                      >
                        <MessageSquare
                          style={{ color: tokens.accent }}
                          className="w-3.5 h-3.5"
                        />
                        <span>Buka Studio AU Classic</span>
                      </Link>
                    )}

                    {!isModernSeries && (
                      <Link
                        href={`/author/episodes/${ep.id}/pages?seriesId=${seriesId}`}
                        style={{
                          backgroundColor: tokens.surfaceAlt,
                          borderColor: tokens.border,
                        }}
                        className="px-3.5 py-2 rounded-xl border text-xs font-bold inline-flex items-center gap-1.5 hover:opacity-85"
                      >
                        <ImageIcon className="w-3.5 h-3.5 text-sky-400" />
                        <span>Halaman & BGM</span>
                      </Link>
                    )}

                    <button type="button" className="pop-btn-outline px-3 py-2 text-xs" onClick={() => { setEditingEpisode(ep); setShowCreateModal(true); }}>Edit episode & musik</button>
                    {ep.modern_source_type === "external_link" && <AIStoryPartner episodeId={Number(ep.id)} seriesId={seriesId} mode="external" />}

                    {status !== "published" && (
                      <button
                        onClick={() => handlePublishEpisode(ep.id)}
                        disabled={ep.modern_source_type === "external_link" && ep.external_review_status !== "approved"}
                        className="pop-btn-primary px-3.5 py-2 text-xs inline-flex items-center gap-1.5 cursor-pointer"
                      >
                        <Send className="w-3.5 h-3.5" />
                        <span>Publish</span>
                      </button>
                    )}

                    <button
                      onClick={() =>
                        handleDeleteEpisode(ep.id, ep.title || `Ep ${epNum}`)
                      }
                      style={{ color: tokens.danger }}
                      className="p-2 rounded-xl hover:opacity-80 cursor-pointer"
                    >
                      <Trash2 className="w-4 h-4" />
                    </button>
                  </div>
                </div>
              );
            })}
          </div>
        )}

        {showCreateModal && <AuthorEpisodeEditor
          key={editingEpisode?.id || "new"}
          seriesId={seriesId} auType={series?.au_type || "classic"}
          episode={editingEpisode} nextNumber={episodes.length + 1}
          onClose={() => setShowCreateModal(false)}
          onSaved={(saved, openStudio) => {
            setShowCreateModal(false);
            if (openStudio && saved?.id) router.push(`/author/episodes/${saved.id}/${isModernSeries ? "modern-studio" : "classic-studio"}?seriesId=${seriesId}`);
            else void loadData(true);
          }}
        />}
      </div>
    </AppShell>
  );
}

