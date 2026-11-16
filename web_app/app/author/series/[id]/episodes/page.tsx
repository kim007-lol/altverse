"use client";

import React, { useEffect, useState } from "react";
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

export default function AuthorEpisodeManagementPage() {
  const params = useParams();
  const router = useRouter();
  const seriesId = Number(params?.id);
  const tokens = useThemeStore((s) => s.tokens);

  const extractEpisodes = (d: any): any[] => {
    if (!d) return [];
    if (Array.isArray(d)) return d;
    if (Array.isArray(d.episodes)) return d.episodes;
    if (Array.isArray(d.items)) return d.items;
    return [];
  };

  const cachedEps = getCached(`author/series/${seriesId}/episodes`);
  const [episodes, setEpisodes] = useState<any[]>(() =>
    extractEpisodes(cachedEps?.data)
  );
  const [series, setSeries] = useState<any>(null);
  const [isLoading, setIsLoading] = useState<boolean>(!cachedEps?.data);

  // Create Episode Modal
  const [showCreateModal, setShowCreateModal] = useState(false);
  const [title, setTitle] = useState("");
  const [episodeNumber, setEpisodeNumber] = useState<number>(1);
  const [coinPrice, setCoinPrice] = useState<number>(0);
  const [openStudioOnCreate, setOpenStudioOnCreate] = useState<boolean>(true);
  const [isCreating, setIsCreating] = useState(false);

  const loadData = async (force = false) => {
    const [epRes, sRes] = await Promise.all([
      apiGet(`author/series/${seriesId}/episodes`, undefined, {
        forceRefresh: force,
      }),
      apiGet(`author/series/${seriesId}`),
    ]);
    if (epRes.success) {
      const list = extractEpisodes(epRes.data);
      setEpisodes(list);
      setEpisodeNumber(list.length + 1);
    }
    if (sRes.success && sRes.data) {
      setSeries(sRes.data.series ?? sRes.data);
    }
    setIsLoading(false);
  };

  useEffect(() => {
    if (!seriesId) return;
    loadData();
  }, [seriesId]);

  const handleCreateEpisode = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!title.trim()) {
      toast.error("Judul episode wajib diisi");
      return;
    }
    setIsCreating(true);
    try {
      const res = await apiPost(`author/series/${seriesId}/episodes`, {
        title: title.trim(),
        episode_number: Number(episodeNumber),
        coin_price: Number(coinPrice),
        price: Number(coinPrice),
      });
      if (res.success) {
        toast.success("Episode baru berhasil dibuat!");
        setShowCreateModal(false);
        setTitle("");
        const createdEp = res.data?.episode ?? res.data;
        const createdEpId = Number(createdEp?.id ?? 0);
        if (openStudioOnCreate && createdEpId > 0) {
          const isModern = String(series?.au_type || "classic").toLowerCase() === "modern";
          const targetStudio = isModern ? "modern-studio" : "classic-studio";
          router.push(`/author/episodes/${createdEpId}/${targetStudio}?seriesId=${seriesId}`);
          return;
        }
        await loadData(true);
      } else {
        toast.error(res.message || "Gagal membuat episode");
      }
    } finally {
      setIsCreating(false);
    }
  };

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
              Pilih studio di bawah tiap episode untuk mengedit halaman visual, skrip AU Classic, atau simulasi HP Modern
            </p>
          </div>

          <button
            onClick={() => setShowCreateModal(true)}
            className="pop-btn-primary px-5 py-2.5 text-xs flex items-center gap-2 cursor-pointer"
          >
            <Plus className="w-4 h-4" />
            <span>Tambah Episode Baru</span>
          </button>
        </div>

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
              onClick={() => setShowCreateModal(true)}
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
                      <span>Classic AU Studio</span>
                    </Link>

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
                      <span>AU Modern Studio</span>
                    </Link>

                    <Link
                      href={`/author/episodes/${ep.id}/pages?seriesId=${seriesId}`}
                      style={{
                        backgroundColor: tokens.surfaceAlt,
                        borderColor: tokens.border,
                      }}
                      className="px-3.5 py-2 rounded-xl border text-xs font-bold inline-flex items-center gap-1.5 hover:opacity-85"
                    >
                      <ImageIcon className="w-3.5 h-3.5 text-sky-400" />
                      <span>Upload Halaman & BGM</span>
                    </Link>

                    {status !== "published" && (
                      <button
                        onClick={() => handlePublishEpisode(ep.id)}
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

        {/* Modal: Create Episode */}
        {showCreateModal && (
          <div className="fixed inset-0 z-50 bg-black/70 flex items-center justify-center p-4">
            <form
              onSubmit={handleCreateEpisode}
              className="pop-card w-full max-w-md p-6 space-y-4"
            >
              <div className="flex items-center justify-between">
                <h3 className="font-display font-extrabold text-base">
                  Tambah Episode Baru
                </h3>
                <button
                  type="button"
                  onClick={() => setShowCreateModal(false)}
                  className="p-1 cursor-pointer"
                >
                  <X className="w-4 h-4" />
                </button>
              </div>

              <div className="space-y-1.5">
                <label className="block text-xs font-bold">Judul Episode</label>
                <input
                  type="text"
                  required
                  value={title}
                  onChange={(e) => setTitle(e.target.value)}
                  placeholder="Contoh: Pesan Tengah Malam"
                  className="pop-input w-full text-xs"
                />
              </div>

              <div className="grid grid-cols-2 gap-3">
                <div className="space-y-1.5">
                  <label className="block text-xs font-bold">
                    Nomor Episode
                  </label>
                  <input
                    type="number"
                    min={1}
                    value={episodeNumber}
                    onChange={(e) => setEpisodeNumber(Number(e.target.value))}
                    className="pop-input w-full text-xs"
                  />
                </div>
                <div className="space-y-1.5">
                  <label className="block text-xs font-bold">
                    Harga Koin (0 = Gratis)
                  </label>
                  <input
                    type="number"
                    min={0}
                    value={coinPrice}
                    onChange={(e) => setCoinPrice(Number(e.target.value))}
                    className="pop-input w-full text-xs"
                  />
                </div>
              </div>

              <label className="flex items-center gap-2 text-xs font-bold cursor-pointer select-none">
                <input
                  type="checkbox"
                  checked={openStudioOnCreate}
                  onChange={(e) => setOpenStudioOnCreate(e.target.checked)}
                  className="w-4 h-4 accent-amber-500 rounded"
                />
                <span>
                  Langsung buka {String(series?.au_type || "classic").toLowerCase() === "modern" ? "AU Modern Studio" : "Classic AU Studio"} setelah dibuat
                </span>
              </label>

              <button
                type="submit"
                disabled={isCreating}
                className="pop-btn-primary w-full py-2.5 text-xs cursor-pointer"
              >
                {isCreating ? "Membuat..." : openStudioOnCreate ? "Buat & Buka Studio" : "Buat Episode"}
              </button>
            </form>
          </div>
        )}
      </div>
    </AppShell>
  );
}

