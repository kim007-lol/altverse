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
  Globe,
  Users,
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
  invalidateApiCache,
  parseJsonSafe,
  resolveMediaUrl,
} from "@/lib/api-client";
import { useThemeStore } from "@/lib/theme-store";
import { useAuthStore } from "@/lib/auth-store";
import { CLASSIC_LOCAL_DRAFT_CHANGED, loadLocalClassicDraft, type LocalClassicDraft } from "@/lib/classic-local-draft";
import { prepareClassicPlaygroundSync, type ClassicPlaygroundDestination } from "@/lib/classic-playground-sync";
import { ClassicPlaygroundImportDialog, findEmptyClassicPlaygroundEpisode, validateClassicPlaygroundDestination } from "@/components/studio/classic/ClassicPlaygroundImportDialog";
import { formatApiErrorMessage } from "@/lib/error-helper";
import { useTranslation } from "@/lib/use-translation";
import {
  createUniverse,
  deleteUniverse,
  listUniverses,
  updateUniverse,
  type UniverseSummary,
} from "@/lib/universe-api";
import {
  SERIES_PEN_NAME_MAX_LENGTH,
  filterSeriesByUniverseAndStatus,
  validatePenName,
} from "@/lib/fase3-logic";

export default function AuthorSeriesManagementPage() {
  const router = useRouter();
  const tokens = useThemeStore((s) => s.tokens);
  const user = useAuthStore((s) => s.user);
  const { t, tr } = useTranslation();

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
  const [universeFilter, setUniverseFilter] = useState<number | "all" | "none">("all");
  const [universes, setUniverses] = useState<UniverseSummary[]>([]);
  const [universesLoading, setUniversesLoading] = useState<boolean>(true);
  const [universesError, setUniversesError] = useState<string>("");

  // Create / Edit Universe Modal State
  const [showUniverseModal, setShowUniverseModal] = useState(false);
  const [editingUniverse, setEditingUniverse] = useState<UniverseSummary | null>(null);
  const [universeName, setUniverseName] = useState("");
  const [universePremise, setUniversePremise] = useState("");
  const [universeCoverUrl, setUniverseCoverUrl] = useState("");
  const [isUploadingUniverseCover, setIsUploadingUniverseCover] = useState(false);
  const [isSavingUniverse, setIsSavingUniverse] = useState(false);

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
  const [selectedUniverseId, setSelectedUniverseId] = useState<number | null>(null);
  const [penName, setPenName] = useState("");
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
        throw new Error(t.authorSeries.accountChangedError);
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
      setPlaygroundError(error instanceof Error ? error.message : t.authorSeries.draftNotMovedError);
      setPlaygroundDraft(loadLocalClassicDraft());
    } finally {
      playgroundSyncActive.current = false;
      setSyncingPlayground(false);
    }
  };

  const loadUniversesList = async (force = false) => {
    const accountId = user?.id;
    if (!accountId) return;
    setUniversesLoading(true);
    setUniversesError("");
    const res = await listUniverses(force);
    if (useAuthStore.getState().user?.id !== accountId) return;
    if (res.success) {
      const items = Array.isArray(res.data?.universes) ? res.data.universes : [];
      setUniverses(items);
    } else {
      setUniversesError(
        res.message ||
          tr("Failed to load story universes.", "Gagal memuat daftar Universe cerita."),
      );
    }
    setUniversesLoading(false);
  };

  const loadSeries = async (
    force = false,
    uFilter: number | "all" | "none" = universeFilter,
  ) => {
    const accountId = user?.id;
    if (!accountId) return;
    setIsLoading(true);
    setLoadError("");
    const seriesParams: Record<string, string | number> = { per_page: 100 };
    if (typeof uFilter === "number") {
      seriesParams.universe_id = uFilter;
    }
    const [sRes, gRes] = await Promise.all([
      apiGet("author/series", seriesParams, { forceRefresh: force, allowStaleFallback: false }),
      apiGet("public/genres"),
    ]);
    if (useAuthStore.getState().user?.id !== accountId) return;
    if (sRes.success) setSeriesList(extractList(sRes.data));
    else setLoadError(sRes.message || t.authorSeries.loadSeriesError);
    if (gRes.success && Array.isArray(gRes.data)) setGenres(gRes.data);
    setIsLoading(false);
  };

  useEffect(() => {
    void loadUniversesList(true);
    void loadSeries(true, "all");
  }, [user?.id]);

  useEffect(() => {
    if (!showModal && !showUniverseModal) return;
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key !== "Escape") return;
      if (showUniverseModal) setShowUniverseModal(false);
      else if (showModal) setShowModal(false);
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [showModal, showUniverseModal]);

  const handleSelectUniverseFilter = (next: number | "all" | "none") => {
    setUniverseFilter(next);
    void loadSeries(true, next);
  };

  const openCreateUniverseModal = () => {
    setEditingUniverse(null);
    setUniverseName("");
    setUniversePremise("");
    setUniverseCoverUrl("");
    setShowUniverseModal(true);
  };

  const openEditUniverseModal = (u: UniverseSummary) => {
    setEditingUniverse(u);
    setUniverseName(u.name || "");
    setUniversePremise(u.premise || "");
    setUniverseCoverUrl(u.cover_url || "");
    setShowUniverseModal(true);
  };

  const handleUploadUniverseCoverFile = async (file?: File) => {
    if (!file) return;
    setIsUploadingUniverseCover(true);
    try {
      const res = await apiUploadMedia(file, "cover");
      const url = res.data?.path || res.data?.public_url || res.data?.url || "";
      if (res.success && url) {
        setUniverseCoverUrl(url);
        toast.success(tr("Universe cover uploaded.", "Sampul Universe berhasil diunggah."));
      } else {
        toast.error(
          res.message || tr("Failed to upload cover.", "Gagal mengunggah sampul."),
        );
      }
    } finally {
      setIsUploadingUniverseCover(false);
    }
  };

  const handleSaveUniverse = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!universeName.trim()) {
      toast.error(tr("Universe name is required.", "Nama Universe wajib diisi."));
      return;
    }
    setIsSavingUniverse(true);
    try {
      const res = editingUniverse
        ? await updateUniverse(editingUniverse.id, {
            name: universeName.trim(),
            premise: universePremise.trim(),
            cover_url: universeCoverUrl.trim() || null,
          })
        : await createUniverse({
            name: universeName.trim(),
            premise: universePremise.trim(),
            cover_url: universeCoverUrl.trim() || null,
          });
      if (res.success) {
        toast.success(
          editingUniverse
            ? tr("Universe updated.", "Universe berhasil diperbarui.")
            : tr("Universe created.", "Universe baru berhasil dibuat."),
        );
        setShowUniverseModal(false);
        await loadUniversesList(true);
      } else {
        toast.error(
          res.message || tr("Failed to save Universe.", "Gagal menyimpan Universe."),
        );
      }
    } finally {
      setIsSavingUniverse(false);
    }
  };

  const handleDeleteUniverse = async (u: UniverseSummary) => {
    const confirmed = window.confirm(
      tr(
        `Delete Universe "${u.name}"? Series inside this Universe will remain safe and become standalone.`,
        `Hapus Universe "${u.name}"? Seri di dalamnya tetap aman dan tidak akan terhapus.`,
      ),
    );
    if (!confirmed) return;
    const res = await deleteUniverse(u.id);
    if (res.success) {
      toast.success(tr("Universe deleted.", "Universe berhasil dihapus."));
      const nextFilter = universeFilter === u.id ? "all" : universeFilter;
      if (universeFilter === u.id) setUniverseFilter("all");
      await Promise.all([loadUniversesList(true), loadSeries(true, nextFilter)]);
    } else {
      toast.error(
        res.message || tr("Failed to delete Universe.", "Gagal menghapus Universe."),
      );
    }
  };

  const openCreateModal = () => {
    setEditingSeries(null);
    setTitle("");
    setSynopsis("");
    setAuType("classic");
    setAgeRating("13+");
    setSelectedGenreIds([]);
    setCoverUrl("");
    setSourceUrl("");
    setSelectedUniverseId(typeof universeFilter === "number" ? universeFilter : null);
    setPenName("");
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
    setSelectedUniverseId(
      s.universe_id !== null && s.universe_id !== undefined && Number(s.universe_id) > 0
        ? Number(s.universe_id)
        : null,
    );
    setPenName(typeof s.pen_name === "string" ? s.pen_name : "");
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
        toast.success(t.authorSeries.coverUploadedToast);
      } else {
        toast.error(res.message || t.authorSeries.coverUploadFailedToast);
      }
    } finally {
      setIsUploadingCover(false);
    }
  };

  const validateSourceUrl = (raw: string): string | null => {
    const trimmed = raw.trim();
    if (!trimmed) return null;
    const lower = trimmed.toLowerCase();
    if (lower.startsWith("http://")) {
      return tr(
        "Reference link must use HTTPS (https://).",
        "Link referensi wajib menggunakan protokol HTTPS (https://)."
      );
    }
    if (
      lower.startsWith("javascript:") ||
      lower.startsWith("data:") ||
      lower.startsWith("vbscript:")
    ) {
      return tr(
        "Invalid reference link format.",
        "Format link referensi tidak diizinkan."
      );
    }
    const candidate = lower.startsWith("https://")
      ? trimmed
      : trimmed.includes("://")
        ? trimmed
        : `https://${trimmed}`;
    try {
      const parsed = new URL(candidate);
      if (parsed.protocol !== "https:" || parsed.username || parsed.password) {
        return tr(
          "Reference link must be a valid public HTTPS URL.",
          "Link referensi wajib berupa tautan HTTPS publik yang valid."
        );
      }
      const host = parsed.hostname.toLowerCase().replace(/\.$/, "");
      if (
        !host ||
        !host.includes(".") ||
        host === "localhost" ||
        host.endsWith(".localhost") ||
        host.endsWith(".local") ||
        host.endsWith(".internal") ||
        /^(127\.|10\.|192\.168\.|169\.254\.|172\.(1[6-9]|2\d|3[01])\.)/.test(host)
      ) {
        return tr(
          "Reference link cannot point to a local or private network address.",
          "Link referensi tidak boleh mengarah ke alamat jaringan lokal atau internal."
        );
      }
      if (host === "altverse.web.id" || host.endsWith(".altverse.web.id")) {
        return tr(
          "Reference link cannot point to an internal AltVerse domain.",
          "Link referensi tidak boleh mengarah ke domain internal AltVerse."
        );
      }
      return null;
    } catch {
      return tr(
        "Reference link must be a valid public HTTPS URL.",
        "Link referensi wajib berupa tautan HTTPS publik yang valid."
      );
    }
  };

  const handleSaveSeries = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!title.trim()) {
      toast.error(t.authorSeries.seriesTitleRequiredToast);
      return;
    }
    const sourceErr = validateSourceUrl(sourceUrl);
    if (sourceErr) {
      toast.error(sourceErr);
      return;
    }
    const penValidation = validatePenName(penName);
    if (!penValidation.valid) {
      toast.error(tr(penValidation.errorEn || "Invalid pen name.", penValidation.errorId || "Nama pena tidak valid."));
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
        universe_id: selectedUniverseId,
        pen_name: penValidation.value,
      };

      const res = editingSeries
        ? await apiPut(`author/series/${editingSeries.id}`, payload)
        : await apiPost("author/series", payload);

      if (res.success) {
        invalidateApiCache("author/dashboard");
        invalidateApiCache("author/series");
        invalidateApiCache("author/universes");
        invalidateApiCache("author/cast-sources");
        toast.success(
          editingSeries
            ? t.authorSeries.seriesUpdatedToast
            : t.authorSeries.seriesCreatedToast
        );
        setShowModal(false);
        const createdSeries = res.data?.series ?? res.data;
        const createdSeriesId = Number(createdSeries?.id ?? 0);
        if (!editingSeries && createdSeriesId > 0) {
          router.push(`/author/series/${createdSeriesId}/episodes`);
          return;
        }
        await Promise.all([loadUniversesList(true), loadSeries(true)]);
      } else {
        toast.error(res.message || t.authorSeries.saveSeriesFailedToast);
      }
    } finally {
      setIsSaving(false);
    }
  };

  const handlePublishSeries = async (id: number) => {
    const res = await apiPost(`author/series/${id}/publish`, {});
    if (res.success) {
      invalidateApiCache("author/dashboard");
      invalidateApiCache("author/series");
      toast.success(t.authorSeries.seriesPublishedToast);
      await loadSeries(true);
    } else {
      toast.error(res.message || t.authorSeries.publishSeriesFailedToast);
    }
  };

  const handleDeleteSeries = async (id: number, name: string) => {
    if (!window.confirm(t.authorSeries.confirmDeleteSeries(name))) {
      return;
    }
    const res = await apiDelete(`author/series/${id}`);
    if (res.success) {
      invalidateApiCache("author/dashboard");
      invalidateApiCache("author/series");
      toast.success(t.authorSeries.seriesDeletedToast);
      setSeriesList((prev) => prev.filter((x) => x.id !== id));
    } else {
      toast.error(res.message || t.authorSeries.deleteSeriesFailedToast);
    }
  };

  const isSeriesPublished = (status?: string | null) => {
    const s = String(status || "draft").toLowerCase();
    return s !== "draft";
  };

  const universeById = new Map<number, UniverseSummary>(
    universes.map((u) => [u.id, u]),
  );

  const filtered = filterSeriesByUniverseAndStatus(
    seriesList,
    universeFilter,
    statusFilter,
  );

  return (
    <AppShell>
      {playgroundDraft && user && (
        <section className="mb-5 rounded-2xl border p-5" style={{ background: tokens.surface, borderColor: tokens.border }}>
          <h2 className="font-display text-lg font-extrabold">{t.authorSeries.continuePlaygroundTitle}</h2>
          <p className="mt-2 text-sm" style={{ color: tokens.textSecondary }}>
            {playgroundDraft.title} ({playgroundDraft.panels.length} {t.authorSeries.continuePlaygroundDescSuffix}
          </p>
          <button className="pop-btn-primary mt-4 px-4 py-3 text-sm" disabled={syncingPlayground} onClick={() => playgroundDraft.cloudTarget?.seriesId ? void continuePlayground() : setShowImportDialog(true)}>
            {syncingPlayground ? t.authorSeries.preparingEpisode : t.authorSeries.continueToStudioBtn}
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
              <span>{t.authorSeries.title}</span>
            </h1>
            <p style={{ color: tokens.textSecondary }} className="text-xs">
              {t.authorSeries.subtitle}
            </p>
          </div>

          <button
            onClick={openCreateModal}
            className="pop-btn-primary px-5 py-2.5 text-xs flex items-center gap-2 cursor-pointer"
          >
            <Plus className="w-4 h-4" />
            <span>{t.authorSeries.createNewSeriesBtn}</span>
          </button>
        </div>

        {/* Universe Dunia Cerita Section */}
        <section
          aria-label={tr("Story Universes", "Universe Dunia Cerita")}
          style={{
            backgroundColor: tokens.surface,
            borderColor: tokens.border,
          }}
          className="rounded-2xl border p-4 sm:p-5 space-y-4"
        >
          <div className="flex flex-wrap items-start justify-between gap-3">
            <div className="space-y-1">
              <h2 className="font-display text-base font-extrabold flex items-center gap-2">
                <Globe style={{ color: tokens.accent }} className="w-4 h-4 shrink-0" />
                <span>{tr("Story Universes", "Universe Dunia Cerita")}</span>
              </h2>
              <p style={{ color: tokens.textSecondary }} className="text-xs leading-relaxed">
                {tr(
                  "Group series that share the same world and cast so characters can be reused across Classic and Modern studios.",
                  "Kelompokkan seri yang berbagi dunia dan tokoh agar karakter dapat dipakai ulang lintas AU Classic dan AU Modern.",
                )}
              </p>
            </div>
            <button
              type="button"
              onClick={openCreateUniverseModal}
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
                color: tokens.textPrimary,
              }}
              className="inline-flex min-h-[44px] items-center gap-1.5 rounded-xl border px-3.5 text-xs font-extrabold cursor-pointer hover:opacity-90"
            >
              <Plus className="w-4 h-4" style={{ color: tokens.accent }} />
              <span>{tr("Create Universe", "Buat Universe")}</span>
            </button>
          </div>

          {universesLoading ? (
            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-3">
              {Array.from({ length: 3 }).map((_, idx) => (
                <div
                  key={idx}
                  style={{ backgroundColor: tokens.surfaceAlt }}
                  className="h-24 rounded-xl animate-pulse"
                />
              ))}
            </div>
          ) : universesError ? (
            <div
              role="alert"
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
              }}
              className="rounded-xl border p-4 flex flex-wrap items-center justify-between gap-3 text-xs"
            >
              <p>{universesError}</p>
              <button
                type="button"
                onClick={() => void loadUniversesList(true)}
                className="pop-btn-outline min-h-[44px] px-4 py-2 text-xs font-bold cursor-pointer"
              >
                {tr("Retry", "Coba Lagi")}
              </button>
            </div>
          ) : universes.length === 0 ? (
            <div
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
              }}
              className="rounded-xl border border-dashed p-5 flex flex-col sm:flex-row sm:items-center justify-between gap-3"
            >
              <p style={{ color: tokens.textSecondary }} className="text-xs leading-relaxed">
                {tr(
                  "No Universes yet. Unite series that share a world and characters here.",
                  "Belum ada Universe. Satukan seri yang berbagi dunia dan tokoh di sini.",
                )}
              </p>
              <button
                type="button"
                onClick={openCreateUniverseModal}
                className="pop-btn-primary min-h-[44px] px-4 py-2 text-xs inline-flex items-center justify-center gap-1.5 shrink-0 cursor-pointer"
              >
                <Plus className="w-4 h-4" />
                <span>{tr("Create Universe", "Buat Universe")}</span>
              </button>
            </div>
          ) : (
            <div className="space-y-3">
              <div className="flex flex-wrap items-center gap-2">
                <button
                  type="button"
                  onClick={() => handleSelectUniverseFilter("all")}
                  style={{
                    backgroundColor:
                      universeFilter === "all" ? tokens.accent : tokens.surfaceAlt,
                    color: universeFilter === "all" ? "#fff" : tokens.textPrimary,
                    borderColor:
                      universeFilter === "all" ? tokens.accent : tokens.border,
                  }}
                  className="min-h-[44px] px-3.5 py-2 rounded-xl border text-xs font-extrabold cursor-pointer transition"
                >
                  {tr("All Series", "Semua Seri")}
                </button>
                <button
                  type="button"
                  onClick={() => handleSelectUniverseFilter("none")}
                  style={{
                    backgroundColor:
                      universeFilter === "none" ? tokens.accent : tokens.surfaceAlt,
                    color: universeFilter === "none" ? "#fff" : tokens.textPrimary,
                    borderColor:
                      universeFilter === "none" ? tokens.accent : tokens.border,
                  }}
                  className="min-h-[44px] px-3.5 py-2 rounded-xl border text-xs font-extrabold cursor-pointer transition"
                >
                  {tr("Standalone Series", "Tanpa Universe")}
                </button>
              </div>

              <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-3">
                {universes.map((u) => {
                  const active = universeFilter === u.id;
                  return (
                    <div
                      key={u.id}
                      style={{
                        backgroundColor: active ? tokens.surfaceAlt : tokens.background,
                        borderColor: active ? tokens.accent : tokens.border,
                      }}
                      className={`rounded-xl border p-3.5 flex flex-col justify-between gap-2.5 transition ${
                        active ? "ring-1" : ""
                      }`}
                    >
                      <button
                        type="button"
                        onClick={() =>
                          handleSelectUniverseFilter(active ? "all" : u.id)
                        }
                        className="text-left space-y-1.5 cursor-pointer min-h-[44px]"
                      >
                        <div className="flex items-center justify-between gap-2">
                          <span className="font-display font-extrabold text-sm truncate">
                            {u.name}
                          </span>
                          {active && (
                            <span
                              style={{
                                backgroundColor: tokens.accent,
                                color: "#fff",
                              }}
                              className="px-2 py-0.5 rounded-md text-[10px] font-bold shrink-0"
                            >
                              {tr("Active", "Aktif")}
                            </span>
                          )}
                        </div>
                        <p
                          style={{ color: tokens.textSecondary }}
                          className="text-xs line-clamp-2 leading-relaxed"
                        >
                          {u.premise ||
                            tr(
                              "No premise written yet.",
                              "Belum ada premis dunia cerita.",
                            )}
                        </p>
                      </button>

                      <div
                        style={{ borderColor: tokens.border }}
                        className="flex items-center justify-between gap-2 border-t pt-2"
                      >
                        <div
                          style={{ color: tokens.textSecondary }}
                          className="flex items-center gap-3 text-[11px] font-semibold tabular-nums"
                        >
                          <span className="inline-flex items-center gap-1">
                            <BookOpen className="w-3.5 h-3.5" style={{ color: tokens.accent }} />
                            {u.series_count} {tr("series", "seri")}
                          </span>
                          <span className="inline-flex items-center gap-1">
                            <Users className="w-3.5 h-3.5" style={{ color: tokens.accent }} />
                            {u.character_count} {tr("cast", "tokoh")}
                          </span>
                        </div>
                        <div className="flex items-center gap-1">
                          <button
                            type="button"
                            onClick={() => openEditUniverseModal(u)}
                            aria-label={tr(`Edit ${u.name}`, `Edit ${u.name}`)}
                            style={{ color: tokens.textPrimary }}
                            className="inline-flex min-h-[44px] min-w-[44px] items-center justify-center rounded-lg hover:opacity-75 cursor-pointer"
                          >
                            <Edit3 className="w-3.5 h-3.5" />
                          </button>
                          <button
                            type="button"
                            onClick={() => void handleDeleteUniverse(u)}
                            aria-label={tr(`Delete ${u.name}`, `Hapus ${u.name}`)}
                            style={{ color: tokens.danger }}
                            className="inline-flex min-h-[44px] min-w-[44px] items-center justify-center rounded-lg hover:opacity-75 cursor-pointer"
                          >
                            <Trash2 className="w-3.5 h-3.5" />
                          </button>
                        </div>
                      </div>
                    </div>
                  );
                })}
              </div>
            </div>
          )}
        </section>

        {/* Status Filter Tabs */}
        <div className="flex gap-2">
          {[
            { id: "all", label: t.authorSeries.tabAllSeries },
            { id: "published", label: t.authorSeries.tabPublished },
            { id: "draft", label: t.authorSeries.tabDraft },
          ].map((tab) => {
            const active = statusFilter === tab.id;
            return (
              <button
                key={tab.id}
                onClick={() => setStatusFilter(tab.id)}
                style={{
                  backgroundColor: active ? tokens.accent : tokens.surface,
                  color: active ? "#fff" : tokens.textPrimary,
                  borderColor: active ? tokens.accent : tokens.border,
                }}
                className="px-4 py-2 rounded-xl border text-xs font-extrabold cursor-pointer"
              >
                {tab.label}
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
          <div role="alert" className="pop-card space-y-3 p-6 text-sm"><p>{loadError}</p><button type="button" onClick={() => void loadSeries(true)} className="pop-btn-outline px-4 py-2">{t.authorSeries.retryBtn}</button></div>
        ) : filtered.length === 0 ? (
          <div className="pop-card p-10 text-center space-y-3">
            <div className="font-display font-bold text-sm">
              {t.authorSeries.emptyTabTitle}
            </div>
            <button
              onClick={openCreateModal}
              className="pop-btn-primary px-5 py-2 text-xs cursor-pointer"
            >
              {t.authorSeries.createSeriesNowBtn}
            </button>
          </div>
        ) : (
          <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
            {filtered.map((s: any) => {
              const cover = resolveMediaUrl(s.cover_url || s.cover_image);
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
                          {isSeriesPublished(s.status) ? t.common.published : t.common.draft}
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
                        {Boolean(s.universe_id && universeById.get(Number(s.universe_id))) && (
                          <span
                            style={{
                              backgroundColor: tokens.surfaceAlt,
                              color: tokens.textPrimary,
                              borderColor: tokens.border,
                            }}
                            className="px-2 py-0.5 rounded-md border text-[10px] font-bold inline-flex items-center gap-1"
                          >
                            <Globe className="w-3 h-3" style={{ color: tokens.accent }} />
                            <span className="max-w-[140px] truncate">
                              {universeById.get(Number(s.universe_id))?.name}
                            </span>
                          </span>
                        )}
                        {Boolean(String(s.pen_name || "").trim()) && (
                          <span
                            style={{
                              backgroundColor: tokens.surfaceAlt,
                              color: tokens.textSecondary,
                              borderColor: tokens.border,
                            }}
                            className="px-2 py-0.5 rounded-md border text-[10px] font-bold inline-flex items-center gap-1"
                            title={tr("Series pen name", "Nama pena seri")}
                          >
                            <Edit3 className="w-2.5 h-2.5" style={{ color: tokens.accent }} />
                            <span className="max-w-[140px] truncate">
                              {String(s.pen_name).trim()}
                            </span>
                          </span>
                        )}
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
                            title={t.authorSeries.openWattpadRefTitle}
                          >
                            <BookOpen className="w-3 h-3" />
                            <span>
                              {String(s.source_url)
                                .toLowerCase()
                                .includes("wattpad")
                                ? t.common.wattpad
                                : t.common.reference}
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
                        {s.synopsis || s.description || t.authorSeries.noSynopsis}
                      </p>
                    </div>

                    <div className="flex flex-wrap items-center gap-2 pt-2">
                      <Link
                        href={`/author/series/${s.id}/episodes`}
                        className="pop-btn-primary px-3 py-1.5 text-xs"
                      >
                        {t.authorSeries.episodesAndStudioBtn}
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
                        <span>{t.authorSeries.editBtn}</span>
                      </button>
                      {!isSeriesPublished(s.status) && (
                        <button
                          onClick={() => handlePublishSeries(s.id)}
                          className="px-3 py-1.5 rounded-xl bg-emerald-600 text-white text-xs font-bold inline-flex items-center gap-1 cursor-pointer"
                        >
                          <Send className="w-3.5 h-3.5" />
                          <span>{t.authorSeries.publishBtn}</span>
                        </button>
                      )}
                      <button
                        onClick={() => handleDeleteSeries(s.id, s.title)}
                        style={{ color: tokens.danger }}
                        className="p-1.5 rounded-lg cursor-pointer"
                        title={t.authorSeries.deleteSeriesTitle}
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

        {/* Modal: Create / Edit Series */}
        {showModal && (
          <div className="fixed inset-0 z-50 bg-black/70 flex items-center justify-center p-4 overflow-y-auto">
            <form
              onSubmit={handleSaveSeries}
              className="pop-card w-full max-w-xl p-6 space-y-4 my-8 max-h-[90vh] overflow-y-auto"
            >
              <div className="flex items-center justify-between">
                <h2 className="font-display font-extrabold text-lg">
                  {editingSeries ? t.authorSeries.editSeriesModalTitle : t.authorSeries.createSeriesModalTitle}
                </h2>
                <button
                  type="button"
                  onClick={() => setShowModal(false)}
                  aria-label={t.common.close}
                  className="p-1 cursor-pointer"
                >
                  <X className="w-4 h-4" />
                </button>
              </div>

              <div className="space-y-1.5">
                <label className="block text-xs font-bold">{t.authorSeries.seriesTitleLabel}</label>
                <input
                  type="text"
                  required
                  value={title}
                  onChange={(e) => setTitle(e.target.value)}
                  placeholder={t.authorSeries.seriesTitlePlaceholder}
                  className="pop-input w-full text-xs"
                />
              </div>

              {/* Universe Selector & Optional Pen Name */}
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                <div className="space-y-1.5">
                  <label className="block text-xs font-bold">
                    {tr("Universe (optional)", "Universe (opsional)")}
                  </label>
                  <select
                    value={selectedUniverseId ?? ""}
                    onChange={(e) => {
                      const v = Number(e.target.value);
                      setSelectedUniverseId(v > 0 ? v : null);
                    }}
                    className="pop-input min-h-[44px] w-full text-xs font-bold"
                  >
                    <option value="">
                      {tr("No Universe (Standalone)", "Tanpa Universe")}
                    </option>
                    {universes.map((u) => (
                      <option key={u.id} value={u.id}>
                        {u.name}
                      </option>
                    ))}
                  </select>
                </div>

                <div className="space-y-1.5">
                  <label className="block text-xs font-bold">
                    {tr("Pen Name (optional)", "Nama Pena (opsional)")}
                  </label>
                  <input
                    type="text"
                    maxLength={SERIES_PEN_NAME_MAX_LENGTH}
                    value={penName}
                    onChange={(e) => setPenName(e.target.value)}
                    placeholder={tr("e.g. Raka Senja", "Mis. Raka Senja")}
                    className="pop-input min-h-[44px] w-full text-xs"
                  />
                  <p className="text-[10px]" style={{ color: tokens.textSecondary }}>
                    {penName.trim().length}/{SERIES_PEN_NAME_MAX_LENGTH}
                  </p>
                </div>
              </div>

              <div className="grid grid-cols-2 gap-3">
                <div className="space-y-1.5">
                  <label className="block text-xs font-bold">
                    {t.authorSeries.studioFormatLabel}
                  </label>
                  <select
                    value={auType}
                    disabled={Boolean(editingSeries)}
                    onChange={(e) =>
                      setAuType(e.target.value as "classic" | "modern")
                    }
                    className="pop-input w-full text-xs font-bold disabled:cursor-not-allowed disabled:opacity-70"
                  >
                    <option value="classic">{t.authorSeries.formatClassicOption}</option>
                    <option value="modern">{t.authorSeries.formatModernOption}</option>
                  </select>
                  {editingSeries && (
                    <p className="text-[10px]" style={{ color: tokens.textSecondary }}>
                      {t.authorSeries.formatLockedHint}
                    </p>
                  )}
                </div>

                <div className="space-y-1.5">
                  <label className="block text-xs font-bold">{t.authorSeries.ageRatingLabel}</label>
                  <select
                    value={ageRating}
                    onChange={(e) => setAgeRating(e.target.value)}
                    className="pop-input w-full text-xs font-bold"
                  >
                    <option value="all">{t.authorSeries.ageAllOption}</option>
                    <option value="13+">{t.authorSeries.age13Option}</option>
                    <option value="17+">{t.authorSeries.age17Option}</option>
                  </select>
                </div>
              </div>

              <div className="space-y-1.5">
                <label className="block text-xs font-bold">{t.authorSeries.synopsisLabel}</label>
                <textarea
                  rows={3}
                  value={synopsis}
                  onChange={(e) => setSynopsis(e.target.value)}
                  placeholder={t.authorSeries.synopsisPlaceholder}
                  className="pop-input w-full text-xs"
                />
              </div>

              {/* Cover Upload */}
              <div className="space-y-1.5">
                <label className="block text-xs font-bold">{t.authorSeries.seriesCoverLabel}</label>
                <div className="flex items-center gap-3">
                  <input
                    type="text"
                    value={coverUrl}
                    onChange={(e) => setCoverUrl(e.target.value)}
                    placeholder={t.authorSeries.coverPlaceholder}
                    className="pop-input flex-1 text-xs"
                  />
                  <label className="pop-btn-primary px-3.5 py-2 text-xs inline-flex items-center gap-1.5 cursor-pointer shrink-0">
                    <Upload className="w-3.5 h-3.5" />
                    <span>{isUploadingCover ? "..." : t.authorSeries.uploadBtn}</span>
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
                  <span>{t.authorSeries.wattpadRefOptionalLabel}</span>
                </label>
                <p
                  style={{ color: tokens.textSecondary }}
                  className="text-[11px] leading-relaxed"
                >
                  {t.authorSeries.wattpadRefHint}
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
                <label className="block text-xs font-bold">{t.authorSeries.selectGenresLabel}</label>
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
                  {t.authorSeries.cancelBtn}
                </button>
                <button
                  type="submit"
                  disabled={isSaving}
                  className="pop-btn-primary px-5 py-2 text-xs cursor-pointer"
                >
                  {isSaving ? t.authorSeries.saving : t.authorSeries.saveSeriesBtn}
                </button>
              </div>
            </form>
          </div>
        )}

        {/* Modal: Create / Edit Universe */}
        {showUniverseModal && (
          <div className="fixed inset-0 z-50 bg-black/70 flex items-center justify-center p-4 overflow-y-auto">
            <form
              onSubmit={handleSaveUniverse}
              className="pop-card w-full max-w-lg p-6 space-y-4 my-8 max-h-[90vh] overflow-y-auto"
            >
              <div className="flex items-center justify-between gap-2">
                <h2 className="font-display font-extrabold text-lg flex items-center gap-2">
                  <Globe style={{ color: tokens.accent }} className="w-5 h-5" />
                  <span>
                    {editingUniverse
                      ? tr("Edit Universe", "Edit Universe")
                      : tr("Create Story Universe", "Buat Universe Dunia Cerita")}
                  </span>
                </h2>
                <button
                  type="button"
                  onClick={() => setShowUniverseModal(false)}
                  aria-label={t.common.close}
                  className="inline-flex min-h-[44px] min-w-[44px] items-center justify-center rounded-xl cursor-pointer"
                >
                  <X className="w-4 h-4" />
                </button>
              </div>

              <div className="space-y-1.5">
                <label className="block text-xs font-bold">
                  {tr("Universe Name", "Nama Universe")}
                </label>
                <input
                  type="text"
                  required
                  maxLength={120}
                  value={universeName}
                  onChange={(e) => setUniverseName(e.target.value)}
                  placeholder={tr("e.g. Kampus Nusantara", "Mis. Semesta Kampus Nusantara")}
                  className="pop-input min-h-[44px] w-full text-xs"
                />
              </div>

              <div className="space-y-1.5">
                <label className="block text-xs font-bold">
                  {tr("World Premise (optional)", "Premis Dunia Cerita (opsional)")}
                </label>
                <textarea
                  rows={3}
                  maxLength={500}
                  value={universePremise}
                  onChange={(e) => setUniversePremise(e.target.value)}
                  placeholder={tr(
                    "Describe the shared setting, timeline, or cast rules for this Universe.",
                    "Jelaskan latar, linimasa, atau hubungan antar seri dalam Universe ini.",
                  )}
                  className="pop-input w-full text-xs"
                />
              </div>

              <div className="space-y-1.5">
                <label className="block text-xs font-bold">
                  {tr("Universe Cover (optional)", "Sampul Universe (opsional)")}
                </label>
                <div className="flex items-center gap-3">
                  <input
                    type="text"
                    value={universeCoverUrl}
                    onChange={(e) => setUniverseCoverUrl(e.target.value)}
                    placeholder={tr("Image URL or upload", "URL gambar atau unggah")}
                    className="pop-input min-h-[44px] flex-1 text-xs"
                  />
                  <label className="pop-btn-primary min-h-[44px] px-3.5 py-2 text-xs inline-flex items-center gap-1.5 cursor-pointer shrink-0">
                    <Upload className="w-3.5 h-3.5" />
                    <span>
                      {isUploadingUniverseCover ? "..." : t.authorSeries.uploadBtn}
                    </span>
                    <input
                      type="file"
                      accept="image/*"
                      className="hidden"
                      onChange={(e) =>
                        void handleUploadUniverseCoverFile(e.target.files?.[0])
                      }
                    />
                  </label>
                </div>
              </div>

              <div className="flex justify-end gap-2 pt-3">
                <button
                  type="button"
                  onClick={() => setShowUniverseModal(false)}
                  style={{
                    backgroundColor: tokens.surfaceAlt,
                    borderColor: tokens.border,
                  }}
                  className="min-h-[44px] px-4 py-2 rounded-xl border text-xs font-bold cursor-pointer"
                >
                  {t.authorSeries.cancelBtn}
                </button>
                <button
                  type="submit"
                  disabled={isSavingUniverse}
                  className="pop-btn-primary min-h-[44px] px-5 py-2 text-xs cursor-pointer"
                >
                  {isSavingUniverse
                    ? t.authorSeries.saving
                    : editingUniverse
                      ? tr("Save Changes", "Simpan Perubahan")
                      : tr("Create Universe", "Buat Universe")}
                </button>
              </div>
            </form>
          </div>
        )}
      </div>
    </AppShell>
  );
}
