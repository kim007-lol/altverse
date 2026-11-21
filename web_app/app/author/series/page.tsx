"use client";

import React, { useEffect, useRef, useState } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import {
  Layers,
  Plus,
  Edit3,
  Trash2,
  Send,
  Smartphone,
  MessageSquare,
  X,
  Upload,
  BookOpen,
  ExternalLink,
} from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/layout/app-shell";
import {
  apiDelete,
  apiGet,
  apiPost,
  apiPut,
  apiUploadMedia,
  getCached,
  parseJsonSafe,
  resolveMediaUrl,
} from "@/lib/api-client";
import { useThemeStore } from "@/lib/theme-store";
import { useAuthStore } from "@/lib/auth-store";
import { CLASSIC_LOCAL_DRAFT_CHANGED, loadLocalClassicDraft, type LocalClassicDraft } from "@/lib/classic-local-draft";
import { prepareClassicPlaygroundSync, type ClassicPlaygroundDestination } from "@/lib/classic-playground-sync";
import { ClassicPlaygroundImportDialog, findEmptyClassicPlaygroundEpisode, validateClassicPlaygroundDestination } from "@/components/studio/classic/ClassicPlaygroundImportDialog";
import { formatApiErrorMessage } from "@/lib/error-helper";

export default function AuthorSeriesManagementPage() {
  const router = useRouter();
  const tokens = useThemeStore((s) => s.tokens);
  const user = useAuthStore((s) => s.user);

  const extractList = (d: any): any[] => {
    if (!d) return [];
    if (Array.isArray(d)) return d;
    if (Array.isArray(d.series)) return d.series;
    if (Array.isArray(d.items)) return d.items;
    if (Array.isArray(d.data)) return d.data;
    return [];
  };

  const cachedSeries = getCached("author/series");
  const cachedGenres = getCached("public/genres");

  const [seriesList, setSeriesList] = useState<any[]>(() =>
    extractList(cachedSeries?.data)
  );
  const [genres, setGenres] = useState<any[]>(() =>
    Array.isArray(cachedGenres?.data) ? cachedGenres.data : []
  );
  const [statusFilter, setStatusFilter] = useState<string>("all");
  const [loadError, setLoadError] = useState("");
  const [showImportDialog, setShowImportDialog] = useState(false);
  const [isLoading, setIsLoading] = useState<boolean>(
    extractList(cachedSeries?.data).length === 0
  );

  // Create / Edit Modal State
  const [showModal, setShowModal] = useState(false);
  const [editingSeries, setEditingSeries] = useState<any | null>(null);
  const [title, setTitle] = useState("");
  const [synopsis, setSynopsis] = useState("");
  const [auType, setAuType] = useState<"classic" | "modern">("classic");
  const [ageRating, setAgeRating] = useState("13+");
  const [selectedGenreIds, setSelectedGenreIds] = useState<number[]>([]);
  const [coverUrl, setCoverUrl] = useState("");
  const [sourceUrl, setSourceUrl] = useState("");
  const [charactersJson, setCharactersJson] = useState(
    JSON.stringify(
      [
        { name: "Ares", handle: "ares_pratama" },
        { name: "Laras", handle: "larasati_" },
      ],
      null,
      2
    )
  );
  const [isUploadingCover, setIsUploadingCover] = useState(false);
  const [isSaving, setIsSaving] = useState(false);
  const [playgroundDraft, setPlaygroundDraft] = useState<LocalClassicDraft | null>(null);
  const [syncingPlayground, setSyncingPlayground] = useState(false);
  const [playgroundError, setPlaygroundError] = useState("");
  const playgroundSyncActive = useRef(false);
  useEffect(() => {
    const refresh = () => { const draft = loadLocalClassicDraft(); setPlaygroundDraft(draft?.panels.length ? draft : null); };
    refresh();
    window.addEventListener(CLASSIC_LOCAL_DRAFT_CHANGED, refresh);
    window.addEventListener("storage", refresh);
    return () => { window.removeEventListener(CLASSIC_LOCAL_DRAFT_CHANGED, refresh); window.removeEventListener("storage", refresh); };
  }, []);

  const continuePlayground = async (destination?: ClassicPlaygroundDestination) => {
    if (!playgroundDraft || !user || playgroundSyncActive.current) return;
    const accountId = user.id;
    const checkAccount = () => {
      if (useAuthStore.getState().user?.id !== accountId) {
        throw new Error("Akun berubah. Masuk ke akun yang sama untuk melanjutkan draf.");
      }
    };
    playgroundSyncActive.current = true;
    setSyncingPlayground(true);
    setPlaygroundError("");
    try {
      const target = await prepareClassicPlaygroundSync(playgroundDraft, accountId, {
        validateDestination: validateClassicPlaygroundDestination,
        findEmptyEpisode: findEmptyClassicPlaygroundEpisode,
        series: async (payload) => {
          checkAccount();
          const r = await apiPost<{ id?: number; series?: { id?: number } }>("author/series", payload);
          if (!r.success) throw new Error(formatApiErrorMessage(r));
          return Number((r.data?.series ?? r.data)?.id);
        },
        episode: async (seriesId, payload) => {
          checkAccount();
          const r = await apiPost<{ id?: number; episode?: { id?: number } }>("author/series/" + seriesId + "/episodes", payload);
          if (!r.success) throw new Error(formatApiErrorMessage(r));
          return Number((r.data?.episode ?? r.data)?.id);
        },
        character: async (seriesId, payload) => {
          checkAccount();
          const r = await apiPost("author/series/" + seriesId + "/classic-characters", payload);
          if (!r.success) throw new Error(formatApiErrorMessage(r));
        },
      }, undefined, destination);
      checkAccount();
      router.push("/author/episodes/" + target.episodeId + "/classic-studio?seriesId=" + target.seriesId + "&import=classic-playground");
    } catch (error) {
      setPlaygroundError(error instanceof Error ? error.message : "Draf belum dipindahkan. Coba lagi.");
      setPlaygroundDraft(loadLocalClassicDraft());
    } finally {
      playgroundSyncActive.current = false;
      setSyncingPlayground(false);
    }
  };

  const loadSeries = async (force = false) => {
    const accountId = user?.id;
    if (!accountId) return;
    setIsLoading(true);
    setLoadError("");
    const [sRes, gRes] = await Promise.all([
      apiGet("author/series", { per_page: 100 }, { forceRefresh: force, allowStaleFallback: false }),
      apiGet("public/genres"),
    ]);
    if (useAuthStore.getState().user?.id !== accountId) return;
    if (sRes.success) setSeriesList(extractList(sRes.data));
    else setLoadError(sRes.message || "Karya belum dapat dimuat. Coba lagi.");
    if (gRes.success && Array.isArray(gRes.data)) setGenres(gRes.data);
    setIsLoading(false);
  };

  useEffect(() => {
    void loadSeries(true);
  }, [user?.id]);

  const openCreateModal = () => {
    setEditingSeries(null);
    setTitle("");
    setSynopsis("");
    setAuType("classic");
    setAgeRating("13+");
    setSelectedGenreIds([]);
    setCoverUrl("");
    setSourceUrl("");
    setShowModal(true);
  };

  const openEditModal = (s: any) => {
    setEditingSeries(s);
    setTitle(s.title || "");
    setSynopsis(s.synopsis || s.description || "");
    setAuType(
      String(s.au_type || "classic").toLowerCase() === "modern"
        ? "modern"
        : "classic"
    );
    const rawAge = (s.age_rating || "").trim();
    const normalizedAge =
      rawAge.toUpperCase() === "SU" || rawAge.toLowerCase() === "all"
        ? "all"
        : rawAge || "13+";
    setAgeRating(normalizedAge);
    setCoverUrl(s.cover_url || s.cover_image || "");
    setSourceUrl(s.source_url || "");
    const gIds = Array.isArray(s.genres)
      ? s.genres.map((g: any) => Number(g.id)).filter(Boolean)
      : [];
    setSelectedGenreIds(gIds);
    const chars = parseJsonSafe(s.characters, [
      { name: "Ares", handle: "ares_pratama" },
      { name: "Laras", handle: "larasati_" },
    ]);
    setCharactersJson(JSON.stringify(chars, null, 2));
    setShowModal(true);
  };

  const handleUploadCoverFile = async (file?: File) => {
    if (!file) return;
    setIsUploadingCover(true);
    try {
      const res = await apiUploadMedia(file, "cover");
      const url =
        res.data?.path ||
        res.data?.public_url ||
        res.data?.url ||
        "";
      if (res.success && url) {
        setCoverUrl(url);
        toast.success("Cover berhasil diunggah!");
      } else {
        toast.error(res.message || "Gagal mengunggah cover");
      }
    } finally {
      setIsUploadingCover(false);
    }
  };

  const handleSaveSeries = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!title.trim()) {
      toast.error("Judul karya wajib diisi");
      return;
    }
    setIsSaving(true);
    try {
      const payload = {
        title: title.trim(),
        synopsis: synopsis.trim(),
        description: synopsis.trim(),
        au_type: auType,
        age_rating: ageRating,
        genre_ids: selectedGenreIds,
        cover_url: coverUrl.trim(),
        source_url: sourceUrl.trim(),
        characters: charactersJson,
      };

      const res = editingSeries
        ? await apiPut(`author/series/${editingSeries.id}`, payload)
        : await apiPost("author/series", payload);

      if (res.success) {
        toast.success(
          editingSeries
            ? "Karya berhasil diperbarui!"
            : "Karya baru berhasil dibuat!"
        );
        setShowModal(false);
        const createdSeries = res.data?.series ?? res.data;
        const createdSeriesId = Number(createdSeries?.id ?? 0);
        if (!editingSeries && createdSeriesId > 0) {
          router.push(`/author/series/${createdSeriesId}/episodes`);
          return;
        }
        await loadSeries(true);
      } else {
        toast.error(res.message || "Gagal menyimpan karya");
      }
    } finally {
      setIsSaving(false);
    }
  };

  const handlePublishSeries = async (id: number) => {
    const res = await apiPost(`author/series/${id}/publish`, {});
    if (res.success) {
      toast.success("Karya berhasil dipublikasikan!");
      await loadSeries(true);
    } else {
      toast.error(res.message || "Gagal mempublikasikan karya");
    }
  };

  const handleDeleteSeries = async (id: number, name: string) => {
    if (!window.confirm(`Hapus karya "${name}" beserta seluruh episodenya?`)) {
      return;
    }
    const res = await apiDelete(`author/series/${id}`);
    if (res.success) {
      toast.success("Karya berhasil dihapus");
      setSeriesList((prev) => prev.filter((x) => x.id !== id));
    } else {
      toast.error(res.message || "Gagal menghapus karya");
    }
  };

  const isSeriesPublished = (status?: string | null) => {
    const s = String(status || "draft").toLowerCase();
    return s !== "draft";
  };

  const filtered = seriesList.filter((s) => {
    if (statusFilter === "all") return true;
    if (statusFilter === "published") return isSeriesPublished(s.status);
    if (statusFilter === "draft") return !isSeriesPublished(s.status);
    return String(s.status || "draft").toLowerCase() === statusFilter;
  });

  return (
    <AppShell>
      {playgroundDraft && user && (
        <section className="mb-5 rounded-2xl border p-5" style={{ background: tokens.surface, borderColor: tokens.border }}>
          <h2 className="font-display text-lg font-extrabold">Lanjutkan draf Playground</h2>
          <p className="mt-2 text-sm" style={{ color: tokens.textSecondary }}>
            {playgroundDraft.title} ({playgroundDraft.panels.length} slide). Draf tersimpan di browser sampai slide selesai dirender di Studio.
          </p>
          <button className="pop-btn-primary mt-4 px-4 py-3 text-sm" disabled={syncingPlayground} onClick={() => playgroundDraft.cloudTarget?.seriesId ? void continuePlayground() : setShowImportDialog(true)}>
            {syncingPlayground ? "Menyiapkan episode..." : "Lanjutkan ke Studio"}
          </button>
          {playgroundError && <p role="alert" className="mt-3 text-sm text-red-500">{playgroundError}</p>}
        </section>
      )}
      {showImportDialog && <ClassicPlaygroundImportDialog series={seriesList} busy={syncingPlayground} error={playgroundError} onClose={() => setShowImportDialog(false)} onConfirm={(destination) => void continuePlayground(destination)} />}

      <div className="space-y-6">
        <div className="flex flex-wrap items-center justify-between gap-4">
          <div>
            <h1 className="font-display text-2xl font-extrabold flex items-center gap-2">
              <Layers style={{ color: tokens.accent }} className="w-6 h-6" />
              <span>Manajemen Karya (Series)</span>
            </h1>
            <p style={{ color: tokens.textSecondary }} className="text-xs">
              Buat, edit metadata, atur karakter AU, dan publikasikan karyamu
            </p>
          </div>

          <button
            onClick={openCreateModal}
            className="pop-btn-primary px-5 py-2.5 text-xs flex items-center gap-2 cursor-pointer"
          >
            <Plus className="w-4 h-4" />
            <span>Buat Karya Baru</span>
          </button>
        </div>

        {/* Status Filter Tabs */}
        <div className="flex gap-2">
          {[
            { id: "all", label: "Semua Karya" },
            { id: "published", label: "Published" },
            { id: "draft", label: "Draft" },
          ].map((t) => {
            const active = statusFilter === t.id;
            return (
              <button
                key={t.id}
                onClick={() => setStatusFilter(t.id)}
                style={{
                  backgroundColor: active ? tokens.accent : tokens.surface,
                  color: active ? "#fff" : tokens.textPrimary,
                  borderColor: active ? tokens.accent : tokens.border,
                }}
                className="px-4 py-2 rounded-xl border text-xs font-extrabold cursor-pointer"
              >
                {t.label}
              </button>
            );
          })}
        </div>

        {/* Series Cards List */}
        {isLoading ? (
          <div className="space-y-3">
            {Array.from({ length: 4 }).map((_, i) => (
              <div
                key={i}
                style={{ backgroundColor: tokens.surface }}
                className="h-28 rounded-2xl animate-pulse"
              />
            ))}
          </div>
        ) : loadError ? (
          <div role="alert" className="pop-card space-y-3 p-6 text-sm"><p>{loadError}</p><button type="button" onClick={() => void loadSeries(true)} className="pop-btn-outline px-4 py-2">Coba lagi</button></div>
        ) : filtered.length === 0 ? (
          <div className="pop-card p-10 text-center space-y-3">
            <div className="font-display font-bold text-sm">
              Belum ada karya pada tab ini
            </div>
            <button
              onClick={openCreateModal}
              className="pop-btn-primary px-5 py-2 text-xs cursor-pointer"
            >
              + Buat Karya Sekarang
            </button>
          </div>
        ) : (
          <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
            {filtered.map((s: any) => {
              const cover = resolveMediaUrl(s.cover_url || s.cover_image);
              const status = String(s.status || "draft").toLowerCase();
              const isModern =
                String(s.au_type || "classic").toLowerCase() === "modern";

              return (
                <div
                  key={s.id}
                  className="pop-card p-4 flex gap-4 justify-between"
                >
                  <div
                    style={{ backgroundColor: tokens.surfaceAlt }}
                    className="w-20 h-28 rounded-xl overflow-hidden shrink-0"
                  >
                    {cover && (
                      <img
                        src={cover}
                        alt={s.title}
                        className="w-full h-full object-cover"
                      />
                    )}
                  </div>

                  <div className="flex-1 min-w-0 flex flex-col justify-between space-y-2">
                    <div>
                      <div className="flex items-center gap-2 flex-wrap">
                        <span
                          className={`px-2 py-0.5 rounded-md text-[10px] font-extrabold uppercase ${
                            isSeriesPublished(s.status)
                              ? "bg-emerald-500/20 text-emerald-400"
                              : "bg-amber-500/20 text-amber-400"
                          }`}
                        >
                          {isSeriesPublished(s.status) ? "PUBLISHED" : "DRAFT"}
                        </span>
                        <span
                          style={{
                            backgroundColor: tokens.surfaceAlt,
                            color: tokens.accent,
                          }}
                          className="px-2 py-0.5 rounded-md text-[10px] font-extrabold uppercase inline-flex items-center gap-1"
                        >
                          {isModern ? (
                            <>
                              <Smartphone className="w-3 h-3" />
                              <span>AU Modern</span>
                            </>
                          ) : (
                            <>
                              <MessageSquare className="w-3 h-3" />
                              <span>AU Classic</span>
                            </>
                          )}
                        </span>
                        {Boolean(String(s.source_url || "").trim()) && (
                          <a
                            href={
                              String(s.source_url).startsWith("http")
                                ? String(s.source_url)
                                : `https://${String(s.source_url)}`
                            }
                            target="_blank"
                            rel="noopener noreferrer"
                            style={{
                              backgroundColor: "#FF6122",
                              color: "#ffffff",
                            }}
                            className="px-2 py-0.5 rounded-md text-[10px] font-extrabold uppercase inline-flex items-center gap-1 hover:opacity-90"
                            title="Buka Link Wattpad / Referensi"
                          >
                            <BookOpen className="w-3 h-3" />
                            <span>
                              {String(s.source_url)
                                .toLowerCase()
                                .includes("wattpad")
                                ? "Wattpad"
                                : "Referensi"}
                            </span>
                            <ExternalLink className="w-2.5 h-2.5" />
                          </a>
                        )}
                      </div>

                      <h3 className="font-display font-extrabold text-base truncate mt-1">
                        {s.title}
                      </h3>
                      <p
                        style={{ color: tokens.textSecondary }}
                        className="text-xs line-clamp-2"
                      >
                        {s.synopsis || s.description || "Tanpa sinopsis"}
                      </p>
                    </div>

                    <div className="flex flex-wrap items-center gap-2 pt-2">
                      <Link
                        href={`/author/series/${s.id}/episodes`}
                        className="pop-btn-primary px-3 py-1.5 text-xs"
                      >
                        Episode & Studio
                      </Link>
                      <button
                        onClick={() => openEditModal(s)}
                        style={{
                          backgroundColor: tokens.surfaceAlt,
                          borderColor: tokens.border,
                        }}
                        className="px-3 py-1.5 rounded-xl border text-xs font-bold inline-flex items-center gap-1 cursor-pointer"
                      >
                        <Edit3 className="w-3.5 h-3.5" />
                        <span>Edit</span>
                      </button>
                      {!isSeriesPublished(s.status) && (
                        <button
                          onClick={() => handlePublishSeries(s.id)}
                          className="px-3 py-1.5 rounded-xl bg-emerald-600 text-white text-xs font-bold inline-flex items-center gap-1 cursor-pointer"
                        >
                          <Send className="w-3.5 h-3.5" />
                          <span>Publish</span>
                        </button>
                      )}
                      <button
                        onClick={() => handleDeleteSeries(s.id, s.title)}
                        style={{ color: tokens.danger }}
                        className="p-1.5 rounded-lg cursor-pointer"
                        title="Hapus Karya"
                      >
                        <Trash2 className="w-4 h-4" />
                      </button>
                    </div>
                  </div>
                </div>
              );
            })}
          </div>
        )}

        {/* ─── Modal: Create / Edit Series ─── */}
        {showModal && (
          <div className="fixed inset-0 z-50 bg-black/70 flex items-center justify-center p-4 overflow-y-auto">
            <form
              onSubmit={handleSaveSeries}
              className="pop-card w-full max-w-xl p-6 space-y-4 my-8 max-h-[90vh] overflow-y-auto"
            >
              <div className="flex items-center justify-between">
                <h2 className="font-display font-extrabold text-lg">
                  {editingSeries ? "Edit Karya" : "Buat Karya Baru"}
                </h2>
                <button
                  type="button"
                  onClick={() => setShowModal(false)}
                  className="p-1 cursor-pointer"
                >
                  <X className="w-4 h-4" />
                </button>
              </div>

              <div className="space-y-1.5">
                <label className="block text-xs font-bold">Judul Karya</label>
                <input
                  type="text"
                  required
                  value={title}
                  onChange={(e) => setTitle(e.target.value)}
                  placeholder="Contoh: Midnight Signal Between Us"
                  className="pop-input w-full text-xs"
                />
              </div>

              <div className="grid grid-cols-2 gap-3">
                <div className="space-y-1.5">
                  <label className="block text-xs font-bold">
                    Format / Tipe Studio
                  </label>
                  <select
                    value={auType}
                    disabled={Boolean(editingSeries)}
                    onChange={(e) =>
                      setAuType(e.target.value as "classic" | "modern")
                    }
                    className="pop-input w-full text-xs font-bold disabled:cursor-not-allowed disabled:opacity-70"
                  >
                    <option value="classic">AU Classic (Visual & Narasi)</option>
                    <option value="modern">AU Modern (Simulasi HP)</option>
                  </select>
                  {editingSeries && (
                    <p className="text-[10px]" style={{ color: tokens.textSecondary }}>
                      Format studio dikunci saat karya dibuat agar data dan episode tetap cocok dengan reader.
                    </p>
                  )}
                </div>

                <div className="space-y-1.5">
                  <label className="block text-xs font-bold">Rating Usia</label>
                  <select
                    value={ageRating}
                    onChange={(e) => setAgeRating(e.target.value)}
                    className="pop-input w-full text-xs font-bold"
                  >
                    <option value="all">Semua Umur (SU)</option>
                    <option value="13+">Remaja (13+)</option>
                    <option value="17+">Dewasa Muda (17+)</option>
                  </select>
                </div>
              </div>

              <div className="space-y-1.5">
                <label className="block text-xs font-bold">Sinopsis</label>
                <textarea
                  rows={3}
                  value={synopsis}
                  onChange={(e) => setSynopsis(e.target.value)}
                  placeholder="Tulis ringkasan cerita yang memikat pembaca..."
                  className="pop-input w-full text-xs"
                />
              </div>

              {/* Cover Upload */}
              <div className="space-y-1.5">
                <label className="block text-xs font-bold">Cover Karya</label>
                <div className="flex items-center gap-3">
                  <input
                    type="text"
                    value={coverUrl}
                    onChange={(e) => setCoverUrl(e.target.value)}
                    placeholder="URL Cover atau unggah gambar..."
                    className="pop-input flex-1 text-xs"
                  />
                  <label className="pop-btn-primary px-3.5 py-2 text-xs inline-flex items-center gap-1.5 cursor-pointer shrink-0">
                    <Upload className="w-3.5 h-3.5" />
                    <span>{isUploadingCover ? "..." : "Upload"}</span>
                    <input
                      type="file"
                      accept="image/*"
                      className="hidden"
                      onChange={(e) =>
                        handleUploadCoverFile(e.target.files?.[0])
                      }
                    />
                  </label>
                </div>
              </div>

              {/* Wattpad / Source Reference URL */}
              <div
                style={{
                  backgroundColor: tokens.surfaceAlt,
                  borderColor: "rgba(255, 97, 34, 0.35)",
                }}
                className="p-3 rounded-xl border space-y-1.5"
              >
                <label className="flex items-center gap-1.5 text-xs font-extrabold">
                  <BookOpen
                    className="w-3.5 h-3.5"
                    style={{ color: "#FF6122" }}
                  />
                  <span>Link Wattpad / Referensi Cerita (Opsional)</span>
                </label>
                <p
                  style={{ color: tokens.textSecondary }}
                  className="text-[11px] leading-relaxed"
                >
                  Jika diisi, pembaca akan melihat penanda & tombol khusus di
                  halaman series untuk membuka karya Wattpad / referensimu.
                </p>
                <input
                  type="url"
                  value={sourceUrl}
                  onChange={(e) => setSourceUrl(e.target.value)}
                  placeholder="https://www.wattpad.com/story/..."
                  className="pop-input w-full text-xs"
                />
              </div>

              {/* Genres Multi-select */}
              <div className="space-y-1.5">
                <label className="block text-xs font-bold">Pilih Genre</label>
                <div className="flex flex-wrap gap-1.5">
                  {genres.map((g: any) => {
                    const active = selectedGenreIds.includes(Number(g.id));
                    return (
                      <button
                        key={g.id}
                        type="button"
                        onClick={() =>
                          setSelectedGenreIds((prev) =>
                            active
                              ? prev.filter((x) => x !== Number(g.id))
                              : [...prev, Number(g.id)]
                          )
                        }
                        style={{
                          backgroundColor: active
                            ? tokens.accent
                            : tokens.surfaceAlt,
                          color: active ? "#fff" : tokens.textPrimary,
                          borderColor: active ? tokens.accent : tokens.border,
                        }}
                        className="px-2.5 py-1 rounded-lg border text-[11px] font-bold cursor-pointer"
                      >
                        {g.name}
                      </button>
                    );
                  })}
                </div>
              </div>

              <div className="flex justify-end gap-2 pt-3">
                <button
                  type="button"
                  onClick={() => setShowModal(false)}
                  style={{
                    backgroundColor: tokens.surfaceAlt,
                    borderColor: tokens.border,
                  }}
                  className="px-4 py-2 rounded-xl border text-xs font-bold cursor-pointer"
                >
                  Batal
                </button>
                <button
                  type="submit"
                  disabled={isSaving}
                  className="pop-btn-primary px-5 py-2 text-xs cursor-pointer"
                >
                  {isSaving ? "Menyimpan..." : "Simpan Karya"}
                </button>
              </div>
            </form>
          </div>
        )}
      </div>
    </AppShell>
  );
}

