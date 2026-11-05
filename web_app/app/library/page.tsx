"use client";

import React, { useEffect, useState } from "react";
import Link from "next/link";
import {
  Clock,
  Bookmark,
  Unlock,
  FolderHeart,
  Plus,
  Trash2,
  BookOpen,
} from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/layout/app-shell";
import { SeriesCard } from "@/components/shared/series-card";
import {
  apiDelete,
  apiGet,
  apiPost,
  getCached,
  resolveMediaUrl,
} from "@/lib/api-client";
import { useAuthStore } from "@/lib/auth-store";
import { useThemeStore } from "@/lib/theme-store";

type LibTab = "history" | "bookmarks" | "unlocked" | "collections";

export default function LibraryPage() {
  const { user } = useAuthStore();
  const tokens = useThemeStore((s) => s.getTokens());

  const extractList = (d: any): any[] => {
    if (!d) return [];
    if (Array.isArray(d)) return d;
    if (Array.isArray(d.history)) return d.history;
    if (Array.isArray(d.bookmarks)) return d.bookmarks;
    if (Array.isArray(d.episodes)) return d.episodes;
    if (Array.isArray(d.collections)) return d.collections;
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
  const [newColName, setNewColName] = useState("");
  const [isLoading, setIsLoading] = useState(false);

  // Lazy load ONLY the active sub-tab
  useEffect(() => {
    if (!user) return;
    if (loadedTabs[activeTab]) return;

    let mounted = true;
    async function fetchSubTab() {
      setIsLoading(true);
      if (activeTab === "history") {
        const res = await apiGet("reader/history");
        if (mounted && res.success) setHistory(extractList(res.data));
      } else if (activeTab === "bookmarks") {
        const res = await apiGet("reader/bookmarks");
        if (mounted && res.success) setBookmarks(extractList(res.data));
      } else if (activeTab === "unlocked") {
        const res = await apiGet("reader/episodes/unlocked");
        if (mounted && res.success) setUnlocked(extractList(res.data));
      } else if (activeTab === "collections") {
        const res = await apiGet("reader/collections");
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

  const handleCreateCollection = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!newColName.trim()) return;
    const res = await apiPost("reader/collections", {
      name: newColName.trim(),
    });
    if (res.success) {
      toast.success("Koleksi berhasil dibuat");
      setNewColName("");
      const updated = await apiGet("reader/collections", undefined, {
        forceRefresh: true,
      });
      if (updated.success) setCollections(extractList(updated.data));
    } else {
      toast.error(res.message || "Gagal membuat koleksi");
    }
  };

  const handleDeleteCollection = async (colId: number) => {
    const res = await apiDelete(`reader/collections/${colId}`);
    if (res.success) {
      setCollections((prev) => prev.filter((c) => c.id !== colId));
      toast.success("Koleksi dihapus");
    }
  };

  if (!user) {
    return (
      <AppShell>
        <div className="pop-card p-10 text-center space-y-3">
          <BookOpen
            style={{ color: tokens.accent }}
            className="w-10 h-10 mx-auto"
          />
          <h1 className="font-display text-lg font-extrabold">
            Masuk untuk Membuka Pustaka Pribadimu
          </h1>
          <p style={{ color: tokens.textSecondary }} className="text-xs">
            Riwayat baca, bookmark, episode terbuka, dan koleksi pribadimu tersinkronisasi otomatis dengan aplikasi mobile.
          </p>
          <Link href="/login" className="pop-btn-primary inline-block px-6 py-2.5 text-xs">
            Masuk Sekarang
          </Link>
        </div>
      </AppShell>
    );
  }

  const tabs: { id: LibTab; label: string; icon: any }[] = [
    { id: "history", label: "Riwayat Baca", icon: Clock },
    { id: "bookmarks", label: "Tersimpan", icon: Bookmark },
    { id: "unlocked", label: "Episode Terbuka", icon: Unlock },
    { id: "collections", label: "Koleksi Saya", icon: FolderHeart },
  ];

  return (
    <AppShell>
      <div className="space-y-6">
        <div>
          <h1 className="font-display text-2xl font-extrabold">Pustaka Saya</h1>
          <p style={{ color: tokens.textSecondary }} className="text-xs">
            Lanjutkan bacaan terakhir dan kelola koleksi pribadimu
          </p>
        </div>

        {/* Sub-Tab Selector */}
        <div className="flex flex-wrap gap-2">
          {tabs.map((t) => {
            const Icon = t.icon;
            const active = activeTab === t.id;
            return (
              <button
                key={t.id}
                onClick={() => setActiveTab(t.id)}
                style={{
                  backgroundColor: active ? tokens.accent : tokens.surface,
                  color: active ? "#fff" : tokens.textPrimary,
                  borderColor: active ? tokens.accent : tokens.border,
                }}
                className="px-4 py-2.5 rounded-xl border text-xs font-extrabold flex items-center gap-2 cursor-pointer transition"
              >
                <Icon className="w-4 h-4" />
                <span>{t.label}</span>
              </button>
            );
          })}
        </div>

        {/* Tab 1: History */}
        {activeTab === "history" && (
          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-4">
            {history.length === 0 && !isLoading ? (
              <div className="col-span-full pop-card p-8 text-center text-xs">
                Belum ada riwayat bacaan.
              </div>
            ) : (
              history.map((item: any, idx: number) => {
                const s = item.series ?? item;
                const ep = item.episode;
                const seriesId = s?.id ?? item.series_id;
                const epId = ep?.id ?? item.episode_id;
                return (
                  <Link
                    key={item.id ?? idx}
                    href={
                      seriesId && epId
                        ? `/read/${seriesId}/${epId}`
                        : `/series/${seriesId}`
                    }
                    className="pop-card p-4 flex items-center gap-3.5 hover:opacity-90"
                  >
                    <div
                      style={{ backgroundColor: tokens.surfaceAlt }}
                      className="w-14 h-20 rounded-xl overflow-hidden shrink-0"
                    >
                      {(s?.cover_url || s?.cover_image) && (
                        <img
                          src={resolveMediaUrl(s.cover_url || s.cover_image)}
                          alt={s?.title || "Cover"}
                          className="w-full h-full object-cover"
                        />
                      )}
                    </div>
                    <div className="min-w-0 flex-1 space-y-1">
                      <div className="text-sm font-extrabold truncate">
                        {s?.title || "Karya"}
                      </div>
                      <div
                        style={{ color: tokens.accent }}
                        className="text-xs font-bold truncate"
                      >
                        {ep?.title ||
                          `Episode #${ep?.episode_number ?? item.episode_number ?? 1}`}
                      </div>
                      <div
                        style={{ color: tokens.textSecondary }}
                        className="text-[11px]"
                      >
                        Halaman terakhir: {(item.last_page ?? 0) + 1}
                      </div>
                    </div>
                  </Link>
                );
              })
            )}
          </div>
        )}

        {/* Tab 2: Bookmarks */}
        {activeTab === "bookmarks" && (
          <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 lg:grid-cols-5 gap-4">
            {bookmarks.length === 0 && !isLoading ? (
              <div className="col-span-full pop-card p-8 text-center text-xs">
                Belum ada karya yang disimpan di Bookmark.
              </div>
            ) : (
              bookmarks.map((b: any, idx: number) => {
                const s = b.series ?? b;
                return <SeriesCard key={s.id ?? idx} series={s} />;
              })
            )}
          </div>
        )}

        {/* Tab 3: Unlocked Episodes */}
        {activeTab === "unlocked" && (
          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-4">
            {unlocked.length === 0 && !isLoading ? (
              <div className="col-span-full pop-card p-8 text-center text-xs">
                Belum ada episode berbayar yang dibuka.
              </div>
            ) : (
              unlocked.map((u: any, idx: number) => {
                const ep = u.episode ?? u;
                const s = u.series ?? ep?.series ?? {};
                const sId = s.id ?? ep.series_id ?? u.series_id;
                const eId = ep.id ?? u.episode_id;
                return (
                  <Link
                    key={u.id ?? idx}
                    href={`/read/${sId}/${eId}`}
                    className="pop-card p-4 flex items-center justify-between gap-3 hover:opacity-90"
                  >
                    <div className="min-w-0">
                      <div className="text-xs font-extrabold truncate">
                        {s.title || ep.series_title || "Karya"}
                      </div>
                      <div
                        style={{ color: tokens.accent }}
                        className="text-xs font-bold truncate mt-0.5"
                      >
                        {ep.title || `Episode #${ep.episode_number ?? 1}`}
                      </div>
                    </div>
                    <span className="px-2.5 py-1 rounded-full text-[10px] font-extrabold bg-emerald-500/20 text-emerald-400 shrink-0">
                      Terbuka
                    </span>
                  </Link>
                );
              })
            )}
          </div>
        )}

        {/* Tab 4: Collections */}
        {activeTab === "collections" && (
          <div className="space-y-4">
            <form
              onSubmit={handleCreateCollection}
              className="pop-card p-4 flex flex-col sm:flex-row gap-2.5"
            >
              <input
                type="text"
                placeholder="Buat daftar koleksi baru (mis: AU Favorit Malam Minggu)..."
                value={newColName}
                onChange={(e) => setNewColName(e.target.value)}
                className="pop-input flex-1 text-xs"
              />
              <button
                type="submit"
                className="pop-btn-primary px-5 py-2.5 text-xs flex items-center justify-center gap-1.5 cursor-pointer"
              >
                <Plus className="w-4 h-4" />
                <span>Buat Koleksi</span>
              </button>
            </form>

            {collections.length === 0 && !isLoading ? (
              <div className="pop-card p-8 text-center text-xs">
                Belum ada koleksi pribadi.
              </div>
            ) : (
              <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-4">
                {collections.map((col: any) => (
                  <div
                    key={col.id}
                    className="pop-card p-4 flex flex-col justify-between space-y-3"
                  >
                    <div className="flex items-start justify-between gap-2">
                      <div>
                        <div className="font-display font-extrabold text-sm">
                          {col.name}
                        </div>
                        <div
                          style={{ color: tokens.textSecondary }}
                          className="text-[11px]"
                        >
                          {col.series_count ??
                            (Array.isArray(col.series) ? col.series.length : 0)}{" "}
                          Karya
                        </div>
                      </div>
                      <button
                        onClick={() => handleDeleteCollection(col.id)}
                        style={{ color: tokens.danger }}
                        className="p-1.5 rounded-lg hover:opacity-80 cursor-pointer"
                      >
                        <Trash2 className="w-4 h-4" />
                      </button>
                    </div>
                  </div>
                ))}
              </div>
            )}
          </div>
        )}
      </div>
    </AppShell>
  );
}

