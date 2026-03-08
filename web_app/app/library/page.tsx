"use client";

import React, { useEffect, useMemo, useState } from "react";
import Link from "next/link";
import {
  Clock,
  Bookmark,
  Unlock,
  FolderHeart,
  FolderPlus,
  Plus,
  Trash2,
  BookOpen,
  Pencil,
  Check,
  X,
  Search as SearchIcon,
  Play,
  Loader2,
  ChevronDown,
  ChevronUp,
} from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/layout/app-shell";
import { SeriesCard } from "@/components/shared/series-card";
import {
  AddToFolderModal,
  type FolderTargetSeries,
} from "@/components/shared/add-to-folder-modal";
import {
  apiDelete,
  apiGet,
  apiPost,
  apiPut,
  applyMediaFallbackOnError,
  getCached,
  invalidateApiCache,
  resolveMediaUrl,
} from "@/lib/api-client";
import { buildEpisodeReadHref } from "@/lib/reader-logic";
import { useAuthStore } from "@/lib/auth-store";
import { useThemeStore } from "@/lib/theme-store";
import { useTranslation } from "@/lib/use-translation";

type LibTab = "history" | "bookmarks" | "unlocked" | "collections";

export default function LibraryPage() {
  const { user, isInitialized } = useAuthStore();
  const tokens = useThemeStore((s) => s.tokens);
  const { t } = useTranslation();

  const extractList = (d: any): any[] => {
    if (!d) return [];
    if (Array.isArray(d)) return d;
    if (Array.isArray(d.history)) return d.history;
    if (Array.isArray(d.bookmarks)) return d.bookmarks;
    if (Array.isArray(d.episodes)) return d.episodes;
    if (Array.isArray(d.collections)) return d.collections;
    if (Array.isArray(d.series)) return d.series;
    if (Array.isArray(d.items)) return d.items;
    if (Array.isArray(d.data)) return d.data;
    return [];
  };

  const [activeTab, setActiveTab] = useState<LibTab>("history");
  const [loadedTabs, setLoadedTabs] = useState<Record<string, boolean>>({});

  const [history, setHistory] = useState<any[]>(() =>
    extractList(getCached("reader/history")?.data)
  );
  const [bookmarks, setBookmarks] = useState<any[]>(() =>
    extractList(getCached("reader/bookmarks")?.data)
  );
  const [unlocked, setUnlocked] = useState<any[]>(() =>
    extractList(getCached("reader/episodes/unlocked")?.data)
  );
  const [collections, setCollections] = useState<any[]>(() =>
    extractList(getCached("reader/collections")?.data)
  );

  // Create & Rename Collection
  const [newColName, setNewColName] = useState("");
  const [creatingCol, setCreatingCol] = useState(false);
  const [renamingCol, setRenamingCol] = useState<{
    id: number;
    name: string;
  } | null>(null);
  const [savingRename, setSavingRename] = useState(false);

  // Expand & manage items in collection
  const [expandedColId, setExpandedColId] = useState<number | null>(null);
  const [colSeriesMap, setColSeriesMap] = useState<Record<number, any[]>>({});
  const [loadingColId, setLoadingColId] = useState<number | null>(null);
  const [confirmDeleteCol, setConfirmDeleteCol] = useState<{
    id: number;
    name: string;
  } | null>(null);

  // Modal: Save a bookmark into folders
  const [folderTarget, setFolderTarget] = useState<FolderTargetSeries | null>(
    null
  );

  // Modal: Add Series directly into a specific Collection
  const [addSeriesCol, setAddSeriesCol] = useState<{
    id: number;
    name: string;
  } | null>(null);
  const [pickerTab, setPickerTab] = useState<"bookmarks" | "catalog">(
    "bookmarks"
  );
  const [pickerQuery, setPickerQuery] = useState("");
  const [catalogResults, setCatalogResults] = useState<any[]>([]);
  const [loadingCatalog, setLoadingCatalog] = useState(false);
  const [addingSeriesId, setAddingSeriesId] = useState<number | null>(null);

  const [isLoading, setIsLoading] = useState(false);

  const refreshCollections = async () => {
    const updated = await apiGet("reader/collections", undefined, {
      forceRefresh: true,
    });
    if (updated.success) {
      setCollections(extractList(updated.data));
    }
  };

  const fetchCollectionItems = async (colId: number) => {
    setLoadingColId(colId);
    const res = await apiGet(`reader/collections/${colId}`, undefined, {
      forceRefresh: true,
    });
    if (res.success && res.data) {
      const seriesList = Array.isArray(res.data.series)
        ? res.data.series
        : extractList(res.data);
      setColSeriesMap((prev) => ({ ...prev, [colId]: seriesList }));
    }
    setLoadingColId((prev) => (prev === colId ? null : prev));
  };

  useEffect(() => {
    if (!user) return;
    if (loadedTabs[activeTab]) return;

    let mounted = true;
    async function fetchSubTab() {
      setIsLoading(true);
      if (activeTab === "history") {
        const res = await apiGet("reader/history", undefined, {
          forceRefresh: true,
        });
        if (mounted && res.success) {
          setHistory(
            extractList(res.data).filter(
              (h: any) => h && !h.deleted_at && !h.series?.deleted_at
            )
          );
        }
      } else if (activeTab === "bookmarks") {
        const res = await apiGet("reader/bookmarks", undefined, {
          forceRefresh: true,
        });
        if (mounted && res.success) {
          setBookmarks(
            extractList(res.data).filter(
              (b: any) => b && !b.deleted_at && !b.series?.deleted_at
            )
          );
        }
      } else if (activeTab === "unlocked") {
        const res = await apiGet("reader/episodes/unlocked", undefined, {
          forceRefresh: true,
        });
        if (mounted && res.success) setUnlocked(extractList(res.data));
      } else if (activeTab === "collections") {
        const res = await apiGet("reader/collections", undefined, {
          forceRefresh: true,
        });
        if (mounted && res.success) setCollections(extractList(res.data));
      }
      if (mounted) {
        setLoadedTabs((prev) => ({ ...prev, [activeTab]: true }));
        setIsLoading(false);
      }
    }
    fetchSubTab();
    return () => {
      mounted = false;
    };
  }, [activeTab, user, loadedTabs]);

  // Load bookmarks & catalog when "Add Series to Folder" modal opens
  useEffect(() => {
    if (!addSeriesCol || !user) return;
    let active = true;

    if (!loadedTabs["bookmarks"]) {
      apiGet("reader/bookmarks", undefined, { forceRefresh: true }).then(
        (res) => {
          if (!active || !res.success) return;
          setBookmarks(
            extractList(res.data).filter(
              (b: any) => b && !b.deleted_at && !b.series?.deleted_at
            )
          );
          setLoadedTabs((prev) => ({ ...prev, bookmarks: true }));
        }
      );
    }

    const timer = setTimeout(async () => {
      if (pickerTab !== "catalog" && !pickerQuery.trim()) return;
      setLoadingCatalog(true);
      const trimmed = pickerQuery.trim();
      const res = await apiGet("series", {
        per_page: 20,
        ...(trimmed ? { search: trimmed, q: trimmed } : { sort: "trending" }),
      });
      if (!active) return;
      if (res.success) {
        setCatalogResults(extractList(res.data));
      }
      setLoadingCatalog(false);
    }, 220);

    return () => {
      active = false;
      clearTimeout(timer);
    };
  }, [addSeriesCol, pickerTab, pickerQuery, user, loadedTabs]);

  const handleCreateCollection = async (e: React.FormEvent) => {
    e.preventDefault();
    const trimmed = newColName.trim();
    if (!trimmed || creatingCol) return;
    setCreatingCol(true);
    try {
      const res = await apiPost("reader/collections", { name: trimmed });
      if (res.success) {
        invalidateApiCache("reader/collections");
        toast.success(t.library.collectionCreatedToast);
        setNewColName("");
        await refreshCollections();
      } else {
        toast.error(res.message || t.library.collectionCreateFailedToast);
      }
    } finally {
      setCreatingCol(false);
    }
  };

  const handleRenameCollection = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!renamingCol || !renamingCol.name.trim() || savingRename) return;
    setSavingRename(true);
    try {
      const trimmed = renamingCol.name.trim();
      const res = await apiPut(`reader/collections/${renamingCol.id}`, {
        name: trimmed,
      });
      if (res.success) {
        setCollections((prev) =>
          prev.map((c) =>
            c.id === renamingCol.id ? { ...c, name: trimmed } : c
          )
        );
        invalidateApiCache("reader/collections");
        setRenamingCol(null);
        toast.success(t.library.folderRenamedToast);
      } else {
        toast.error(res.message || t.library.folderRenameFailedToast);
      }
    } finally {
      setSavingRename(false);
    }
  };

  const handleDeleteCollection = async (colId: number) => {
    const res = await apiDelete(`reader/collections/${colId}`);
    if (res.success) {
      setCollections((prev) => prev.filter((c) => c.id !== colId));
      setExpandedColId((prev) => (prev === colId ? null : prev));
      setConfirmDeleteCol(null);
      invalidateApiCache("reader/collections");
      toast.success(t.library.collectionDeletedToast);
    } else {
      toast.error(res.message || t.library.collectionDeleteFailedToast);
    }
  };

  const handleToggleCollection = async (colId: number) => {
    if (expandedColId === colId) {
      setExpandedColId(null);
      return;
    }
    setExpandedColId(colId);
    await fetchCollectionItems(colId);
  };

  const handleOpenAddSeriesPicker = async (col: { id: number; name: string }) => {
    setAddSeriesCol(col);
    setPickerQuery("");
    setPickerTab(bookmarks.length > 0 ? "bookmarks" : "catalog");
    if (!colSeriesMap[col.id]) {
      await fetchCollectionItems(col.id);
    }
  };

  const handleAddSeriesToCollection = async (colId: number, seriesObj: any) => {
    const seriesId = Number(seriesObj?.id ?? seriesObj?.series_id);
    if (!seriesId || addingSeriesId !== null) return;
    setAddingSeriesId(seriesId);
    try {
      const res = await apiPost(`reader/collections/${colId}/series`, {
        series_id: seriesId,
      });
      if (res.success) {
        setColSeriesMap((prev) => {
          const existing = prev[colId] || [];
          if (existing.some((s) => Number(s.id) === seriesId)) return prev;
          return {
            ...prev,
            [colId]: [
              {
                id: seriesId,
                slug: seriesObj.slug,
                title: seriesObj.title,
                cover_url: seriesObj.cover_url || seriesObj.cover_image,
                au_type: seriesObj.au_type || "classic",
              },
              ...existing,
            ],
          };
        });
        setCollections((prev) =>
          prev.map((c) =>
            c.id === colId
              ? {
                  ...c,
                  series_count: Number(c.series_count ?? 0) + 1,
                  cover_url:
                    c.cover_url ||
                    seriesObj.cover_url ||
                    seriesObj.cover_image ||
                    null,
                }
              : c
          )
        );
        invalidateApiCache("reader/collections");
        toast.success(t.library.addedToCollectionToast);
      } else {
        toast.error(res.message || t.library.addToCollectionFailedToast);
      }
    } finally {
      setAddingSeriesId(null);
    }
  };

  const handleRemoveSeriesFromCollection = async (
    colId: number,
    seriesId: number
  ) => {
    const res = await apiDelete(
      `reader/collections/${colId}/series/${seriesId}`
    );
    if (res.success) {
      setColSeriesMap((prev) => ({
        ...prev,
        [colId]: (prev[colId] || []).filter((s) => Number(s.id) !== seriesId),
      }));
      setCollections((prev) =>
        prev.map((c) =>
          c.id === colId
            ? {
                ...c,
                series_count: Math.max(0, Number(c.series_count ?? 1) - 1),
              }
            : c
        )
      );
      invalidateApiCache("reader/collections");
      toast.success(t.library.removedFromCollectionToast);
    } else {
      toast.error(res.message || t.library.removeFromCollectionFailedToast);
    }
  };

  const pickerBookmarkItems = useMemo(() => {
    const q = pickerQuery.trim().toLowerCase();
    return bookmarks
      .map((b: any) => b?.series ?? b)
      .filter((s: any) => s && s.id)
      .filter((s: any) =>
        q ? String(s.title || "").toLowerCase().includes(q) : true
      );
  }, [bookmarks, pickerQuery]);

  if (!isInitialized) {
    return (
      <AppShell>
        <div className="pop-card p-10 text-center space-y-3 animate-pulse">
          <div className="w-10 h-10 mx-auto rounded-full bg-zinc-800" />
          <div className="h-4 w-48 mx-auto rounded bg-zinc-800" />
          <div className="h-3 w-64 mx-auto rounded bg-zinc-800" />
        </div>
      </AppShell>
    );
  }

  if (!user) {
    return (
      <AppShell>
        <div className="pop-card p-10 text-center space-y-3">
          <BookOpen
            style={{ color: tokens.accent }}
            className="w-10 h-10 mx-auto"
          />
          <h1 className="font-display text-lg font-extrabold">
            {t.library.loginTitle}
          </h1>
          <p style={{ color: tokens.textSecondary }} className="text-xs">
            {t.library.loginSubtitle}
          </p>
          <Link
            href="/login"
            className="pop-btn-primary inline-block px-6 py-2.5 text-xs"
          >
            {t.library.signInNow}
          </Link>
        </div>
      </AppShell>
    );
  }

  const tabs: { id: LibTab; label: string; icon: any; count?: number }[] = [
    {
      id: "history",
      label: t.library.tabHistory,
      icon: Clock,
      count: history.length,
    },
    {
      id: "bookmarks",
      label: t.library.tabBookmarks,
      icon: Bookmark,
      count: bookmarks.length,
    },
    {
      id: "unlocked",
      label: t.library.tabUnlocked,
      icon: Unlock,
      count: unlocked.length,
    },
    {
      id: "collections",
      label: t.library.tabCollections,
      icon: FolderHeart,
      count: collections.length,
    },
  ];

  const existingInPickerCol = new Set(
    (addSeriesCol ? colSeriesMap[addSeriesCol.id] || [] : []).map((s: any) =>
      Number(s.id)
    )
  );

  return (
    <AppShell>
      <div className="space-y-6">
        <div>
          <h1 className="font-display text-[clamp(1.35rem,2.4vw,1.85rem)] font-extrabold tracking-tight">
            {t.library.title}
          </h1>
          <p style={{ color: tokens.textSecondary }} className="text-xs mt-1">
            {t.library.subtitle}
          </p>
        </div>

        {/* Sub-Tab Selector (Horizontal Scroll on Mobile) */}
        <div className="flex items-center gap-2 overflow-x-auto pb-1 no-scrollbar select-none">
          {tabs.map((tabItem) => {
            const Icon = tabItem.icon;
            const active = activeTab === tabItem.id;
            return (
              <button
                key={tabItem.id}
                type="button"
                onClick={() => setActiveTab(tabItem.id)}
                style={{
                  backgroundColor: active ? tokens.accent : tokens.surface,
                  color: active ? "#fff" : tokens.textPrimary,
                  borderColor: active ? tokens.accent : tokens.border,
                }}
                className="min-h-11 px-4 py-2.5 rounded-xl border-[1.5px] text-xs font-extrabold inline-flex items-center gap-2 shrink-0 cursor-pointer transition"
              >
                <Icon className="w-4 h-4 shrink-0" />
                <span>{tabItem.label}</span>
                {typeof tabItem.count === "number" && tabItem.count > 0 && (
                  <span
                    className={`px-1.5 py-0.5 rounded-md text-[10px] font-black tabular-nums ${
                      active ? "bg-white/20 text-white" : "bg-black/10"
                    }`}
                  >
                    {tabItem.count}
                  </span>
                )}
              </button>
            );
          })}
        </div>

        {/* Tab 1: History */}
        {activeTab === "history" && (
          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-4">
            {history.length === 0 && !isLoading ? (
              <div className="col-span-full pop-card p-8 text-center text-xs">
                {t.library.emptyHistory}
              </div>
            ) : (
              history.map((item: any, idx: number) => {
                const s = item.series ?? item.episode?.series ?? item;
                const ep = item.episode;
                const seriesId = s?.id ?? item.series_id ?? ep?.series_id;
                const seriesSlug = s?.slug ?? item.series_slug;
                const epNumber = ep?.episode_number ?? item.episode_number;
                const epId = ep?.id ?? item.episode_id;
                const lastPage = item.last_read_page ?? item.last_page ?? 1;
                const cover = resolveMediaUrl(s?.cover_url || s?.cover_image);
                const targetHref =
                  seriesId && (epNumber || epId)
                    ? buildEpisodeReadHref({
                        seriesId,
                        seriesSlug,
                        episodeNumber: epNumber,
                        episodeId: epId,
                      })
                    : `/series/${seriesSlug || seriesId}`;
                return (
                  <Link
                    key={item.id ?? idx}
                    href={targetHref}
                    className="pop-card hover-lift p-3.5 flex items-center gap-3.5 transition"
                  >
                    <div
                      style={{
                        backgroundColor: tokens.surfaceAlt,
                        borderColor: tokens.border,
                      }}
                      className="w-15 h-21 rounded-xl border overflow-hidden shrink-0"
                    >
                      {cover ? (
                        <img
                          src={cover}
                          alt={s?.title || t.common.series}
                          onError={(e) =>
                            applyMediaFallbackOnError(e.currentTarget)
                          }
                          className="w-full h-full object-cover"
                        />
                      ) : (
                        <div className="w-full h-full flex items-center justify-center opacity-50">
                          <BookOpen className="w-5 h-5" />
                        </div>
                      )}
                    </div>
                    <div className="min-w-0 flex-1 space-y-1">
                      <div className="font-display text-sm font-extrabold truncate">
                        {s?.title || t.common.series}
                      </div>
                      <div
                        style={{ color: tokens.accent }}
                        className="text-xs font-bold truncate"
                      >
                        {ep?.title ||
                          `${t.common.episode} #${
                            ep?.episode_number ?? item.episode_number ?? 1
                          }`}
                      </div>
                      <div
                        style={{ color: tokens.textSecondary }}
                        className="text-xs"
                      >
                        {t.library.lastPage} {lastPage}
                      </div>
                    </div>
                    <span
                      style={{ backgroundColor: tokens.accent, color: "#fff" }}
                      className="px-3 py-2 rounded-xl text-xs font-extrabold inline-flex items-center gap-1 shrink-0"
                    >
                      <Play className="w-3 h-3 fill-current" />
                      <span>{t.library.continueReadingBtn}</span>
                    </span>
                  </Link>
                );
              })
            )}
          </div>
        )}

        {/* Tab 2: Bookmarks (with Save to Folder action on each card!) */}
        {activeTab === "bookmarks" && (
          <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 xl:grid-cols-5 gap-4">
            {bookmarks.length === 0 && !isLoading ? (
              <div className="col-span-full pop-card p-8 text-center text-xs">
                {t.library.emptyBookmarks}
              </div>
            ) : (
              bookmarks.map((b: any, idx: number) => {
                const s = b.series ?? b;
                const sId = Number(s?.id ?? b?.series_id ?? 0);
                return (
                  <SeriesCard
                    key={sId || idx}
                    series={s}
                    actionSlot={
                      sId > 0 ? (
                        <button
                          type="button"
                          onClick={() =>
                            setFolderTarget({
                              id: sId,
                              title: String(s?.title || t.common.untitled),
                              cover_url: s?.cover_url,
                              cover_image: s?.cover_image,
                            })
                          }
                          style={{
                            backgroundColor: tokens.surfaceAlt,
                            borderColor: tokens.border,
                            color: tokens.textPrimary,
                          }}
                          className="w-full min-h-9 px-2.5 py-1.5 rounded-lg border text-xs font-bold inline-flex items-center justify-center gap-1.5 hover:opacity-85 cursor-pointer transition"
                        >
                          <FolderPlus
                            style={{ color: tokens.accent }}
                            className="w-3.5 h-3.5 shrink-0"
                          />
                          <span className="truncate">
                            {t.library.addToFolderBtn}
                          </span>
                        </button>
                      ) : null
                    }
                  />
                );
              })
            )}
          </div>
        )}

        {/* Tab 3: Unlocked Episodes */}
        {activeTab === "unlocked" && (
          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-4">
            {unlocked.length === 0 && !isLoading ? (
              <div className="col-span-full pop-card p-8 text-center text-xs">
                {t.library.emptyUnlocked}
              </div>
            ) : (
              unlocked.map((u: any, idx: number) => {
                const ep = u.episode ?? u;
                const s = u.series ?? ep?.series ?? {};
                const sId = s.id ?? ep.series_id ?? u.series_id;
                const sSlug = s.slug ?? ep.series_slug ?? u.series_slug;
                const eNum = ep.episode_number ?? u.episode_number;
                const eId = ep.id ?? u.episode_id;
                const cover = resolveMediaUrl(s?.cover_url || s?.cover_image);
                return (
                  <Link
                    key={u.id ?? idx}
                    href={buildEpisodeReadHref({
                      seriesId: sId,
                      seriesSlug: sSlug,
                      episodeNumber: eNum,
                      episodeId: eId,
                    })}
                    className="pop-card hover-lift p-3.5 flex items-center gap-3.5 transition"
                  >
                    <div
                      style={{
                        backgroundColor: tokens.surfaceAlt,
                        borderColor: tokens.border,
                      }}
                      className="w-12 h-16 rounded-lg border overflow-hidden shrink-0"
                    >
                      {cover ? (
                        <img
                          src={cover}
                          alt={s.title || t.common.series}
                          onError={(e) =>
                            applyMediaFallbackOnError(e.currentTarget)
                          }
                          className="w-full h-full object-cover"
                        />
                      ) : (
                        <div className="w-full h-full flex items-center justify-center opacity-50">
                          <Unlock className="w-4 h-4" />
                        </div>
                      )}
                    </div>
                    <div className="min-w-0 flex-1">
                      <div className="text-xs sm:text-sm font-extrabold truncate">
                        {s.title || ep.series_title || t.common.series}
                      </div>
                      <div
                        style={{ color: tokens.accent }}
                        className="text-xs font-bold truncate mt-0.5"
                      >
                        {ep.title ||
                          `${t.common.episode} #${ep.episode_number ?? 1}`}
                      </div>
                    </div>
                    <span className="px-2.5 py-1 rounded-full text-[10px] font-extrabold bg-emerald-500/20 text-emerald-500 shrink-0">
                      {t.library.unlockedBadge}
                    </span>
                  </Link>
                );
              })
            )}
          </div>
        )}

        {/* Tab 4: Collections / Folders (Full CRUD + Add/Remove Series + Cover Thumbnails) */}
        {activeTab === "collections" && (
          <div className="space-y-5">
            <form
              onSubmit={handleCreateCollection}
              className="pop-card p-4 flex flex-col sm:flex-row gap-2.5"
            >
              <input
                type="text"
                placeholder={t.library.newCollectionPlaceholder}
                value={newColName}
                onChange={(e) => setNewColName(e.target.value)}
                maxLength={255}
                className="pop-input flex-1 text-xs sm:text-sm min-h-11"
              />
              <button
                type="submit"
                disabled={!newColName.trim() || creatingCol}
                className="pop-btn-primary min-h-11 px-5 py-2.5 text-xs flex items-center justify-center gap-1.5 cursor-pointer"
              >
                {creatingCol ? (
                  <Loader2 className="w-4 h-4 animate-spin" />
                ) : (
                  <Plus className="w-4 h-4" />
                )}
                <span>{t.library.createCollectionBtn}</span>
              </button>
            </form>

            {collections.length === 0 && !isLoading ? (
              <div className="pop-card p-8 text-center space-y-2">
                <FolderHeart
                  style={{ color: tokens.accent }}
                  className="w-9 h-9 mx-auto opacity-75"
                />
                <p className="text-xs font-bold">{t.library.emptyCollections}</p>
                <p
                  style={{ color: tokens.textSecondary }}
                  className="text-xs max-w-sm mx-auto"
                >
                  {t.library.noFoldersYetHint}
                </p>
              </div>
            ) : (
              <div className="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 gap-4 items-start">
                {collections.map((col: any) => {
                  const isOpen = expandedColId === col.id;
                  const colItems = colSeriesMap[col.id] || [];
                  const isLoadingItems = loadingColId === col.id;
                  const colCover = resolveMediaUrl(col.cover_url);
                  const count =
                    col.series_count ??
                    (Array.isArray(col.series) ? col.series.length : 0);

                  return (
                    <div
                      key={col.id}
                      className="pop-card p-4 flex flex-col gap-3"
                    >
                      {/* Folder Header */}
                      <div className="flex items-start gap-3">
                        <button
                          type="button"
                          onClick={() => handleToggleCollection(col.id)}
                          style={{
                            backgroundColor: tokens.surfaceAlt,
                            borderColor: tokens.border,
                          }}
                          className="w-12 h-14 rounded-xl border overflow-hidden shrink-0 flex items-center justify-center cursor-pointer"
                        >
                          {colCover ? (
                            <img
                              src={colCover}
                              alt={col.name}
                              onError={(e) =>
                                applyMediaFallbackOnError(e.currentTarget)
                              }
                              className="w-full h-full object-cover"
                            />
                          ) : (
                            <FolderHeart
                              style={{ color: tokens.accent }}
                              className="w-5 h-5"
                            />
                          )}
                        </button>

                        <button
                          type="button"
                          onClick={() => handleToggleCollection(col.id)}
                          className="text-left flex-1 min-w-0 cursor-pointer hover:opacity-85 py-0.5"
                        >
                          <div className="font-display font-extrabold text-sm sm:text-base truncate flex items-center gap-1.5">
                            <span className="truncate">{col.name}</span>
                            {isOpen ? (
                              <ChevronUp className="w-4 h-4 shrink-0 opacity-70" />
                            ) : (
                              <ChevronDown className="w-4 h-4 shrink-0 opacity-70" />
                            )}
                          </div>
                          <div
                            style={{ color: tokens.textSecondary }}
                            className="text-xs mt-0.5"
                          >
                            {count}{" "}
                            {isOpen
                              ? t.library.worksCountOpen
                              : t.library.worksCountClosed}
                          </div>
                        </button>

                        <div className="flex items-center gap-1 shrink-0">
                          <button
                            type="button"
                            onClick={() =>
                              setRenamingCol({
                                id: Number(col.id),
                                name: String(col.name || ""),
                              })
                            }
                            style={{
                              backgroundColor: tokens.surfaceAlt,
                              borderColor: tokens.border,
                            }}
                            className="w-9 h-9 rounded-lg border flex items-center justify-center hover:opacity-80 cursor-pointer"
                            title={t.library.renameFolderTitle}
                            aria-label={t.library.renameFolderTitle}
                          >
                            <Pencil className="w-3.5 h-3.5" />
                          </button>

                          <button
                            type="button"
                            onClick={() =>
                              setConfirmDeleteCol({
                                id: Number(col.id),
                                name: String(col.name || `#${col.id}`),
                              })
                            }
                            style={{
                              backgroundColor: tokens.surfaceAlt,
                              borderColor: tokens.border,
                              color: tokens.danger,
                            }}
                            className="w-9 h-9 rounded-lg border flex items-center justify-center hover:opacity-80 cursor-pointer"
                            title={t.library.deleteCollectionTitle}
                            aria-label={t.library.deleteCollectionTitle}
                          >
                            <Trash2 className="w-3.5 h-3.5" />
                          </button>
                        </div>
                      </div>

                      {/* Folder Action Row: Add Series + View Items */}
                      <div className="flex items-center gap-2">
                        <button
                          type="button"
                          onClick={() =>
                            handleOpenAddSeriesPicker({
                              id: Number(col.id),
                              name: String(col.name || ""),
                            })
                          }
                          className="pop-btn-outline flex-1 min-h-10 px-3 py-2 text-xs inline-flex items-center justify-center gap-1.5 cursor-pointer"
                        >
                          <Plus
                            style={{ color: tokens.accent }}
                            className="w-4 h-4 shrink-0"
                          />
                          <span>{t.library.addSeriesBtn}</span>
                        </button>
                      </div>

                      {/* Expanded Folder Contents with Cover Thumbnails */}
                      {isOpen && (
                        <div
                          style={{ borderColor: tokens.border }}
                          className="pt-3 border-t space-y-2.5"
                        >
                          {isLoadingItems ? (
                            <div
                              style={{ color: tokens.textSecondary }}
                              className="text-xs flex items-center gap-2 py-2"
                            >
                              <Loader2 className="w-3.5 h-3.5 animate-spin" />
                              <span>{t.library.loadingCollectionItems}</span>
                            </div>
                          ) : colItems.length === 0 ? (
                            <div
                              style={{ color: tokens.textSecondary }}
                              className="text-xs py-2"
                            >
                              {t.library.emptyCollectionItems}
                            </div>
                          ) : (
                            colItems.map((item: any) => {
                              const itemCover = resolveMediaUrl(item.cover_url);
                              return (
                                <div
                                  key={item.id}
                                  style={{
                                    backgroundColor: tokens.surfaceAlt,
                                    borderColor: tokens.border,
                                  }}
                                  className="p-2 rounded-xl border flex items-center gap-2.5"
                                >
                                  <Link
                                    href={`/series/${item.slug || item.id}`}
                                    className="w-9 h-12 rounded-lg overflow-hidden shrink-0 bg-black/15"
                                  >
                                    {itemCover ? (
                                      <img
                                        src={itemCover}
                                        alt={item.title || t.common.series}
                                        onError={(e) =>
                                          applyMediaFallbackOnError(
                                            e.currentTarget
                                          )
                                        }
                                        className="w-full h-full object-cover"
                                      />
                                    ) : (
                                      <div className="w-full h-full flex items-center justify-center opacity-50">
                                        <BookOpen className="w-3.5 h-3.5" />
                                      </div>
                                    )}
                                  </Link>
                                  <Link
                                    href={`/series/${item.slug || item.id}`}
                                    className="flex-1 min-w-0 hover:underline"
                                  >
                                    <div className="text-xs font-extrabold truncate">
                                      {item.title ||
                                        `${t.common.series} #${item.id}`}
                                    </div>
                                    {item.au_type && (
                                      <div
                                        style={{ color: tokens.textSecondary }}
                                        className="text-[10px] font-bold uppercase mt-0.5"
                                      >
                                        {String(item.au_type).toLowerCase() ===
                                        "modern"
                                          ? t.common.auModern
                                          : t.common.auClassic}
                                      </div>
                                    )}
                                  </Link>
                                  <button
                                    type="button"
                                    onClick={() =>
                                      handleRemoveSeriesFromCollection(
                                        col.id,
                                        item.id
                                      )
                                    }
                                    style={{ color: tokens.danger }}
                                    className="min-h-9 px-2.5 rounded-lg text-xs font-bold shrink-0 cursor-pointer hover:underline"
                                  >
                                    {t.library.removeFromCollection}
                                  </button>
                                </div>
                              );
                            })
                          )}
                        </div>
                      )}
                    </div>
                  );
                })}
              </div>
            )}
          </div>
        )}

        {/* Modal: Rename Folder */}
        {renamingCol && (
          <div
            role="dialog"
            aria-modal="true"
            className="fixed inset-0 z-50 bg-black/70 backdrop-blur-xs flex items-center justify-center p-4"
            onClick={() => setRenamingCol(null)}
          >
            <form
              onSubmit={handleRenameCollection}
              onClick={(e) => e.stopPropagation()}
              className="pop-card w-full max-w-sm p-6 space-y-4"
            >
              <div className="flex items-center justify-between">
                <h3 className="font-display font-extrabold text-base">
                  {t.library.renameFolderTitle}
                </h3>
                <button
                  type="button"
                  onClick={() => setRenamingCol(null)}
                  aria-label={t.common.close}
                  className="p-1.5 cursor-pointer"
                >
                  <X className="w-4 h-4" />
                </button>
              </div>
              <input
                type="text"
                value={renamingCol.name}
                onChange={(e) =>
                  setRenamingCol({ ...renamingCol, name: e.target.value })
                }
                placeholder={t.library.renameFolderPlaceholder}
                maxLength={255}
                autoFocus
                className="pop-input w-full text-sm min-h-11"
              />
              <div className="flex justify-end gap-2">
                <button
                  type="button"
                  onClick={() => setRenamingCol(null)}
                  className="pop-btn-outline px-4 py-2 text-xs min-h-10 cursor-pointer"
                >
                  {t.library.cancel}
                </button>
                <button
                  type="submit"
                  disabled={!renamingCol.name.trim() || savingRename}
                  className="pop-btn-primary px-4 py-2 text-xs min-h-10 cursor-pointer"
                >
                  {savingRename ? t.common.saving : t.library.renameFolderBtn}
                </button>
              </div>
            </form>
          </div>
        )}

        {/* Modal: Add Series directly into a Folder */}
        {addSeriesCol && (
          <div
            role="dialog"
            aria-modal="true"
            className="fixed inset-0 z-50 bg-black/70 backdrop-blur-xs flex items-end sm:items-center justify-center p-0 sm:p-4"
            onClick={() => setAddSeriesCol(null)}
          >
            <div
              onClick={(e) => e.stopPropagation()}
              style={{
                backgroundColor: tokens.surface,
                borderColor: tokens.border,
              }}
              className="w-full sm:max-w-lg rounded-t-2xl sm:rounded-2xl border-[1.5px] shadow-2xl overflow-hidden flex flex-col max-h-[85dvh] pb-safe"
            >
              <div
                style={{ borderColor: tokens.border }}
                className="px-5 py-4 border-b flex items-center justify-between gap-3"
              >
                <div className="min-w-0">
                  <h3 className="font-display font-extrabold text-base truncate">
                    {t.library.addSeriesTitle}
                  </h3>
                  <p
                    style={{ color: tokens.accent }}
                    className="text-xs font-bold truncate"
                  >
                    {addSeriesCol.name}
                  </p>
                </div>
                <button
                  type="button"
                  onClick={() => setAddSeriesCol(null)}
                  aria-label={t.common.close}
                  style={{
                    backgroundColor: tokens.surfaceAlt,
                    borderColor: tokens.border,
                  }}
                  className="w-10 h-10 rounded-xl border flex items-center justify-center cursor-pointer"
                >
                  <X className="w-4 h-4" />
                </button>
              </div>

              <div className="p-4 space-y-3 border-b" style={{ borderColor: tokens.border }}>
                <div className="flex gap-2">
                  <button
                    type="button"
                    onClick={() => setPickerTab("bookmarks")}
                    style={{
                      backgroundColor:
                        pickerTab === "bookmarks"
                          ? tokens.accent
                          : tokens.surfaceAlt,
                      color:
                        pickerTab === "bookmarks"
                          ? "#ffffff"
                          : tokens.textPrimary,
                      borderColor: tokens.border,
                    }}
                    className="flex-1 min-h-10 rounded-xl border text-xs font-extrabold cursor-pointer transition"
                  >
                    {t.library.fromBookmarksTab}
                  </button>
                  <button
                    type="button"
                    onClick={() => setPickerTab("catalog")}
                    style={{
                      backgroundColor:
                        pickerTab === "catalog"
                          ? tokens.accent
                          : tokens.surfaceAlt,
                      color:
                        pickerTab === "catalog"
                          ? "#ffffff"
                          : tokens.textPrimary,
                      borderColor: tokens.border,
                    }}
                    className="flex-1 min-h-10 rounded-xl border text-xs font-extrabold cursor-pointer transition"
                  >
                    {t.library.searchCatalogTab}
                  </button>
                </div>

                <div className="relative">
                  <SearchIcon
                    style={{ color: tokens.textSecondary }}
                    className="w-4 h-4 absolute left-3.5 top-1/2 -translate-y-1/2 pointer-events-none"
                  />
                  <input
                    type="text"
                    value={pickerQuery}
                    onChange={(e) => {
                      setPickerQuery(e.target.value);
                      if (
                        e.target.value.trim().length > 0 &&
                        pickerBookmarkItems.length === 0
                      ) {
                        setPickerTab("catalog");
                      }
                    }}
                    placeholder={t.library.addSeriesSearchPlaceholder}
                    className="pop-input w-full pl-10 text-xs min-h-11"
                  />
                </div>
              </div>

              <div className="p-4 space-y-2 overflow-y-auto flex-1">
                {pickerTab === "catalog" && loadingCatalog ? (
                  <div className="py-8 flex items-center justify-center gap-2 text-xs opacity-70">
                    <Loader2 className="w-4 h-4 animate-spin" />
                    <span>{t.common.loading}</span>
                  </div>
                ) : (
                  (() => {
                    const list =
                      pickerTab === "bookmarks"
                        ? pickerBookmarkItems
                        : catalogResults;
                    if (list.length === 0) {
                      return (
                        <div
                          style={{ color: tokens.textSecondary }}
                          className="py-8 text-center text-xs"
                        >
                          {t.library.addSeriesEmpty}
                        </div>
                      );
                    }
                    return list.map((item: any) => {
                      const sId = Number(item.id ?? item.series_id);
                      const inFolder = existingInPickerCol.has(sId);
                      const isBusy = addingSeriesId === sId;
                      const itemCover = resolveMediaUrl(
                        item.cover_url || item.cover_image
                      );
                      return (
                        <div
                          key={sId}
                          style={{
                            backgroundColor: tokens.surfaceAlt,
                            borderColor: inFolder
                              ? tokens.accent
                              : tokens.border,
                          }}
                          className="p-2.5 rounded-xl border flex items-center gap-3"
                        >
                          <div className="w-10 h-14 rounded-lg overflow-hidden shrink-0 bg-black/15">
                            {itemCover ? (
                              <img
                                src={itemCover}
                                alt={item.title || t.common.series}
                                onError={(e) =>
                                  applyMediaFallbackOnError(e.currentTarget)
                                }
                                className="w-full h-full object-cover"
                              />
                            ) : (
                              <div className="w-full h-full flex items-center justify-center opacity-50">
                                <BookOpen className="w-4 h-4" />
                              </div>
                            )}
                          </div>
                          <div className="flex-1 min-w-0">
                            <div className="text-xs font-extrabold truncate">
                              {item.title || t.common.untitled}
                            </div>
                            <div
                              style={{ color: tokens.textSecondary }}
                              className="text-[11px] truncate mt-0.5"
                            >
                              {item.author?.pen_name ||
                                item.author?.name ||
                                t.common.creatorAltverse}
                            </div>
                          </div>
                          {inFolder ? (
                            <span
                              style={{
                                backgroundColor: `${tokens.accent}18`,
                                color: tokens.accent,
                              }}
                              className="px-3 py-2 rounded-lg text-xs font-extrabold inline-flex items-center gap-1 shrink-0"
                            >
                              <Check className="w-3.5 h-3.5" />
                              <span>{t.library.alreadyInFolder}</span>
                            </span>
                          ) : (
                            <button
                              type="button"
                              disabled={isBusy}
                              onClick={() =>
                                handleAddSeriesToCollection(
                                  addSeriesCol.id,
                                  item
                                )
                              }
                              className="pop-btn-primary min-h-9 px-3 py-1.5 text-xs inline-flex items-center gap-1 shrink-0 cursor-pointer"
                            >
                              {isBusy ? (
                                <Loader2 className="w-3.5 h-3.5 animate-spin" />
                              ) : (
                                <Plus className="w-3.5 h-3.5" />
                              )}
                              <span>{t.common.create}</span>
                            </button>
                          )}
                        </div>
                      );
                    });
                  })()
                )}
              </div>
            </div>
          </div>
        )}

        {/* Modal: Confirm Delete Folder */}
        {confirmDeleteCol && (
          <div
            role="dialog"
            aria-modal="true"
            className="fixed inset-0 z-50 bg-black/70 backdrop-blur-xs flex items-center justify-center p-4"
            onClick={() => setConfirmDeleteCol(null)}
          >
            <div
              onClick={(e) => e.stopPropagation()}
              className="pop-card w-full max-w-sm p-6 space-y-4"
            >
              <h3 className="font-display font-extrabold text-base">
                {t.library.confirmDeleteTitle}
              </h3>
              <p
                style={{ color: tokens.textSecondary }}
                className="text-xs leading-relaxed"
              >
                {t.library.confirmDeleteBodyPrefix}{" "}
                <strong>{confirmDeleteCol.name}</strong>{" "}
                {t.library.confirmDeleteBodySuffix}
              </p>
              <div className="flex justify-end gap-2 pt-1">
                <button
                  type="button"
                  onClick={() => setConfirmDeleteCol(null)}
                  className="pop-btn-outline px-4 py-2 text-xs min-h-10 cursor-pointer"
                >
                  {t.library.cancel}
                </button>
                <button
                  type="button"
                  onClick={() => handleDeleteCollection(confirmDeleteCol.id)}
                  className="px-4 py-2 rounded-xl bg-rose-600 hover:bg-rose-500 text-white text-xs font-extrabold min-h-10 cursor-pointer"
                >
                  {t.library.confirmDeleteBtn}
                </button>
              </div>
            </div>
          </div>
        )}

        {/* Modal: Save Bookmarked Series to Folder */}
        <AddToFolderModal
          open={Boolean(folderTarget)}
          onClose={() => setFolderTarget(null)}
          series={folderTarget}
          onChanged={refreshCollections}
        />
      </div>
    </AppShell>
  );
}
