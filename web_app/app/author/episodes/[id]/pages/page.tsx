"use client";

import React, { Suspense, useEffect, useState } from "react";
import { useParams, useRouter, useSearchParams } from "next/navigation";
import {
  ArrowLeft,
  Upload,
  ArrowUp,
  ArrowDown,
  Trash2,
  Music,
  Send,
  Image as ImageIcon,
} from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/layout/app-shell";
import {
  apiDelete,
  apiGet,
  apiPatch,
  apiPost,
  apiUploadMedia,
  resolveMediaUrl,
} from "@/lib/api-client";
import { useThemeStore } from "@/lib/theme-store";

function AuthorPageEditorContent() {
  const params = useParams();
  const searchParams = useSearchParams();
  const router = useRouter();
  const episodeId = Number(params?.id);
  const seriesId = Number(searchParams.get("seriesId") || 0);
  const tokens = useThemeStore((s) => s.getTokens());

  const [pages, setPages] = useState<any[]>([]);
  const [episode, setEpisode] = useState<any>(null);
  const [musicUrl, setMusicUrl] = useState("");
  const [limits, setLimits] = useState<any>(null);
  const [isUploading, setIsUploading] = useState(false);
  const [isSavingMusic, setIsSavingMusic] = useState(false);

  const loadPages = async () => {
    const [pRes, epRes, limRes] = await Promise.all([
      apiGet(`author/episodes/${episodeId}/pages`, undefined, {
        forceRefresh: true,
      }),
      apiGet(`author/episodes/${episodeId}`, undefined, { forceRefresh: true }),
      apiGet("author/uploads/limits"),
    ]);

    if (pRes.success) {
      const list = Array.isArray(pRes.data)
        ? pRes.data
        : Array.isArray(pRes.data?.pages)
        ? pRes.data.pages
        : [];
      setPages(list);
    }
    if (epRes.success && epRes.data) {
      const ep = epRes.data.episode ?? epRes.data;
      setEpisode(ep);
      setMusicUrl(ep.music_path || ep.music_url || ep.audio_url || "");
    }
    if (limRes.success && limRes.data) {
      setLimits(limRes.data);
    }
  };

  useEffect(() => {
    if (!episodeId) return;
    loadPages();
  }, [episodeId]);

  const handleUploadPages = async (files: FileList | null) => {
    if (!files || files.length === 0) return;
    setIsUploading(true);
    try {
      let nextNum = pages.length + 1;
      for (const file of Array.from(files)) {
        const upRes = await apiUploadMedia(file, "page");
        if (!upRes.success || !upRes.data?.url) {
          toast.error(upRes.message || `Gagal mengunggah ${file.name}`);
          continue;
        }
        await apiPost(`author/episodes/${episodeId}/pages`, {
          image_url: upRes.data.url,
          page_number: nextNum,
        });
        nextNum += 1;
      }
      toast.success("Halaman komik berhasil ditambahkan!");
      await loadPages();
    } finally {
      setIsUploading(false);
    }
  };

  const handleMovePage = async (idx: number, dir: -1 | 1) => {
    const targetIdx = idx + dir;
    if (targetIdx < 0 || targetIdx >= pages.length) return;
    const next = [...pages];
    const [moved] = next.splice(idx, 1);
    next.splice(targetIdx, 0, moved);
    setPages(next);

    const pageIds = next.map((p) => Number(p.id)).filter(Boolean);
    await apiPatch(`author/episodes/${episodeId}/reorder`, {
      page_ids: pageIds,
    });
  };

  const handleDeletePage = async (pageId: number) => {
    const res = await apiDelete(`author/pages/${pageId}`);
    if (res.success) {
      setPages((prev) => prev.filter((p) => p.id !== pageId));
      toast.success("Halaman dihapus");
    }
  };

  const handleUploadMusic = async (file?: File) => {
    if (!file) return;
    setIsSavingMusic(true);
    try {
      const upRes = await apiUploadMedia(file, "music");
      if (upRes.success && upRes.data?.url) {
        setMusicUrl(upRes.data.url);
        await apiPatch(`author/episodes/${episodeId}`, {
          music_path: upRes.data.url,
          music_url: upRes.data.url,
        });
        toast.success("Musik latar (BGM) episode berhasil disimpan!");
      } else {
        toast.error(upRes.message || "Gagal mengunggah file audio");
      }
    } finally {
      setIsSavingMusic(false);
    }
  };

  const handleSaveMusicUrl = async () => {
    setIsSavingMusic(true);
    try {
      const res = await apiPatch(`author/episodes/${episodeId}`, {
        music_path: musicUrl.trim(),
        music_url: musicUrl.trim(),
      });
      if (res.success) {
        toast.success("URL Musik latar berhasil disimpan!");
      } else {
        toast.error(res.message);
      }
    } finally {
      setIsSavingMusic(false);
    }
  };

  const handlePublish = async () => {
    const res = await apiPost(`author/episodes/${episodeId}/publish`, {});
    if (res.success) {
      toast.success("Episode berhasil dipublikasikan!");
      if (seriesId) router.push(`/author/series/${seriesId}/episodes`);
    } else {
      toast.error(res.message);
    }
  };

  return (
    <AppShell>
      <div className="space-y-6">
        <div className="flex flex-wrap items-center justify-between gap-4">
          <div className="space-y-1">
            <button
              onClick={() =>
                seriesId
                  ? router.push(`/author/series/${seriesId}/episodes`)
                  : router.back()
              }
              style={{ color: tokens.textSecondary }}
              className="inline-flex items-center gap-1.5 text-xs font-bold hover:underline cursor-pointer"
            >
              <ArrowLeft className="w-4 h-4" />
              <span>Kembali ke Daftar Episode</span>
            </button>
            <h1 className="font-display text-2xl font-extrabold flex items-center gap-2">
              <ImageIcon style={{ color: tokens.accent }} className="w-6 h-6" />
              <span>
                Comic Page & BGM Editor —{" "}
                {episode?.title || `Episode #${episodeId}`}
              </span>
            </h1>
            {limits && (
              <p style={{ color: tokens.textSecondary }} className="text-xs">
                Batas ukuran halaman: maks{" "}
                {Math.round(
                  Number(limits.max_page_bytes ?? 8388608) / (1024 * 1024)
                )}{" "}
                MB per gambar
              </p>
            )}
          </div>

          <button
            onClick={handlePublish}
            className="pop-btn-primary px-5 py-2.5 text-xs flex items-center gap-2 cursor-pointer"
          >
            <Send className="w-4 h-4" />
            <span>Publish Episode</span>
          </button>
        </div>

        {/* Background Music Manager */}
        <section className="pop-card p-5 space-y-3">
          <h2 className="font-display font-extrabold text-sm flex items-center gap-2">
            <Music style={{ color: tokens.accent }} className="w-4 h-4" />
            <span>Musik Latar (BGM) Episode</span>
          </h2>
          <div className="flex flex-col sm:flex-row gap-2.5">
            <input
              type="text"
              value={musicUrl}
              onChange={(e) => setMusicUrl(e.target.value)}
              placeholder="URL audio (.mp3/.ogg) atau unggah file musik..."
              className="pop-input flex-1 text-xs"
            />
            <button
              onClick={handleSaveMusicUrl}
              disabled={isSavingMusic}
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
              }}
              className="px-4 py-2 rounded-xl border text-xs font-bold cursor-pointer"
            >
              Simpan URL
            </button>
            <label className="pop-btn-primary px-4 py-2 text-xs inline-flex items-center justify-center gap-1.5 cursor-pointer">
              <Upload className="w-3.5 h-3.5" />
              <span>{isSavingMusic ? "Mengunggah..." : "Upload Audio"}</span>
              <input
                type="file"
                accept="audio/*"
                className="hidden"
                onChange={(e) => handleUploadMusic(e.target.files?.[0])}
              />
            </label>
          </div>
        </section>

        {/* Multi-Page Upload Dropzone */}
        <section className="pop-card p-6 text-center space-y-3 border-dashed border-2">
          <Upload
            style={{ color: tokens.accent }}
            className="w-8 h-8 mx-auto"
          />
          <div className="font-display font-extrabold text-sm">
            Unggah Halaman Komik / Gambar Episode
          </div>
          <p style={{ color: tokens.textSecondary }} className="text-xs">
            Kamu bisa memilih banyak gambar sekaligus. Server otomatis mengoptimasi gambar ke penyimpanan objek.
          </p>
          <label className="pop-btn-primary px-6 py-2.5 text-xs inline-flex items-center gap-2 cursor-pointer">
            <Upload className="w-4 h-4" />
            <span>
              {isUploading ? "Mengunggah Halaman..." : "Pilih Gambar Halaman"}
            </span>
            <input
              type="file"
              accept="image/*"
              multiple
              className="hidden"
              onChange={(e) => handleUploadPages(e.target.files)}
            />
          </label>
        </section>

        {/* Pages Grid & Reorder */}
        <section className="space-y-3">
          <h2 className="font-display font-extrabold text-base">
            Urutan Halaman ({pages.length})
          </h2>

          {pages.length === 0 ? (
            <div className="pop-card p-8 text-center text-xs">
              Belum ada halaman komik yang diunggah untuk episode ini.
            </div>
          ) : (
            <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 gap-4">
              {pages.map((p: any, idx: number) => {
                const imgUrl = resolveMediaUrl(p.image_url || p.url);
                return (
                  <div
                    key={p.id ?? idx}
                    className="pop-card overflow-hidden flex flex-col justify-between"
                  >
                    <div
                      style={{ backgroundColor: tokens.surfaceAlt }}
                      className="aspect-[3/4] w-full overflow-hidden relative"
                    >
                      {imgUrl && (
                        <img
                          src={imgUrl}
                          alt={`Hal ${idx + 1}`}
                          className="w-full h-full object-cover"
                        />
                      )}
                      <span className="absolute top-2 left-2 px-2 py-0.5 rounded-md text-[10px] font-black bg-black/75 text-white">
                        Hal #{idx + 1}
                      </span>
                    </div>

                    <div className="p-2.5 flex items-center justify-between">
                      <div className="flex items-center gap-1">
                        <button
                          onClick={() => handleMovePage(idx, -1)}
                          disabled={idx === 0}
                          style={{ backgroundColor: tokens.surfaceAlt }}
                          className="p-1.5 rounded-lg disabled:opacity-40 cursor-pointer"
                          title="Geser Naik"
                        >
                          <ArrowUp className="w-3.5 h-3.5" />
                        </button>
                        <button
                          onClick={() => handleMovePage(idx, 1)}
                          disabled={idx === pages.length - 1}
                          style={{ backgroundColor: tokens.surfaceAlt }}
                          className="p-1.5 rounded-lg disabled:opacity-40 cursor-pointer"
                          title="Geser Turun"
                        >
                          <ArrowDown className="w-3.5 h-3.5" />
                        </button>
                      </div>

                      <button
                        onClick={() => handleDeletePage(p.id)}
                        style={{ color: tokens.danger }}
                        className="p-1.5 rounded-lg cursor-pointer"
                        title="Hapus Halaman"
                      >
                        <Trash2 className="w-4 h-4" />
                      </button>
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

export default function AuthorPageEditorScreen() {
  return (
    <Suspense fallback={null}>
      <AuthorPageEditorContent />
    </Suspense>
  );
}
