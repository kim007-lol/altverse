"use client";

import React, { useEffect, useState } from "react";
import { useRouter } from "next/navigation";
import {
  Check,
  FolderHeart,
  FolderPlus,
  Loader2,
  Plus,
  X,
} from "lucide-react";
import { toast } from "sonner";
import {
  apiDelete,
  apiGet,
  apiPost,
  applyMediaFallbackOnError,
  invalidateApiCache,
  resolveMediaUrl,
} from "@/lib/api-client";
import { useAuthStore } from "@/lib/auth-store";
import { useThemeStore } from "@/lib/theme-store";
import { useTranslation } from "@/lib/use-translation";

export interface FolderTargetSeries {
  id: number;
  title: string;
  cover_url?: string | null;
  cover_image?: string | null;
}

interface CollectionRow {
  id: number;
  name: string;
  description?: string | null;
  series_count?: number;
  cover_url?: string | null;
  contains_series?: boolean;
}

export function AddToFolderModal({
  open,
  onClose,
  series,
  onChanged,
}: {
  open: boolean;
  onClose: () => void;
  series: FolderTargetSeries | null;
  onChanged?: () => void;
}) {
  const router = useRouter();
  const { user } = useAuthStore();
  const tokens = useThemeStore((s) => s.tokens);
  const { t } = useTranslation();

  const [collections, setCollections] = useState<CollectionRow[]>([]);
  const [loading, setLoading] = useState(false);
  const [busyId, setBusyId] = useState<number | null>(null);
  const [newName, setNewName] = useState("");
  const [creating, setCreating] = useState(false);

  useEffect(() => {
    if (!open || !series) return;
    if (!user) {
      toast.info(t.library.loginToUseFoldersToast);
      onClose();
      router.push("/login");
      return;
    }

    let mounted = true;
    async function load() {
      setLoading(true);
      const res = await apiGet(
        "reader/collections",
        { series_id: series!.id },
        { forceRefresh: true }
      );
      if (!mounted) return;
      if (res.success && res.data) {
        const list = Array.isArray(res.data)
          ? res.data
          : Array.isArray(res.data.data)
          ? res.data.data
          : Array.isArray(res.data.collections)
          ? res.data.collections
          : [];
        setCollections(list);
      }
      setLoading(false);
    }
    load();

    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === "Escape") onClose();
    };
    window.addEventListener("keydown", onKeyDown);
    return () => {
      mounted = false;
      window.removeEventListener("keydown", onKeyDown);
    };
  }, [open, series, user, onClose, router, t.library.loginToUseFoldersToast]);

  if (!open || !series) return null;

  const toggleMembership = async (col: CollectionRow) => {
    if (busyId !== null) return;
    setBusyId(col.id);
    try {
      if (col.contains_series) {
        const res = await apiDelete(
          `reader/collections/${col.id}/series/${series.id}`
        );
        if (res.success) {
          setCollections((prev) =>
            prev.map((c) =>
              c.id === col.id
                ? {
                    ...c,
                    contains_series: false,
                    series_count: Math.max(0, Number(c.series_count ?? 1) - 1),
                  }
                : c
            )
          );
          invalidateApiCache("reader/collections");
          toast.success(t.library.removedFromCollectionToast);
          onChanged?.();
        } else {
          toast.error(res.message || t.library.removeFromCollectionFailedToast);
        }
      } else {
        const res = await apiPost(`reader/collections/${col.id}/series`, {
          series_id: series.id,
        });
        if (res.success) {
          setCollections((prev) =>
            prev.map((c) =>
              c.id === col.id
                ? {
                    ...c,
                    contains_series: true,
                    series_count: Number(c.series_count ?? 0) + 1,
                    cover_url:
                      c.cover_url ||
                      series.cover_url ||
                      series.cover_image ||
                      null,
                  }
                : c
            )
          );
          invalidateApiCache("reader/collections");
          toast.success(t.library.addedToCollectionToast);
          onChanged?.();
        } else {
          toast.error(res.message || t.library.addToCollectionFailedToast);
        }
      }
    } finally {
      setBusyId(null);
    }
  };

  const handleCreateAndAdd = async (e: React.FormEvent) => {
    e.preventDefault();
    const trimmed = newName.trim();
    if (!trimmed || creating) return;
    setCreating(true);
    try {
      const createRes = await apiPost("reader/collections", { name: trimmed });
      if (!createRes.success || !createRes.data) {
        toast.error(
          createRes.message || t.library.collectionCreateFailedToast
        );
        return;
      }
      const createdId = Number(createRes.data.id ?? createRes.data.data?.id);
      if (createdId > 0) {
        const addRes = await apiPost(`reader/collections/${createdId}/series`, {
          series_id: series.id,
        });
        setCollections((prev) => [
          {
            id: createdId,
            name: trimmed,
            series_count: addRes.success ? 1 : 0,
            cover_url: addRes.success
              ? series.cover_url || series.cover_image || null
              : null,
            contains_series: Boolean(addRes.success),
          },
          ...prev,
        ]);
        invalidateApiCache("reader/collections");
        setNewName("");
        toast.success(
          addRes.success
            ? t.library.addedToCollectionToast
            : t.library.collectionCreatedToast
        );
        onChanged?.();
      }
    } finally {
      setCreating(false);
    }
  };

  const seriesCover = resolveMediaUrl(series.cover_url || series.cover_image);

  return (
    <div
      role="dialog"
      aria-modal="true"
      aria-label={t.library.manageFoldersTitle}
      className="fixed inset-0 z-50 bg-black/70 backdrop-blur-xs flex items-end sm:items-center justify-center p-0 sm:p-4"
      onClick={onClose}
    >
      <div
        onClick={(e) => e.stopPropagation()}
        style={{
          backgroundColor: tokens.surface,
          borderColor: tokens.border,
        }}
        className="w-full sm:max-w-md rounded-t-2xl sm:rounded-2xl border-[1.5px] shadow-2xl overflow-hidden flex flex-col max-h-[85dvh] pb-safe"
      >
        {/* Header */}
        <div
          style={{ borderColor: tokens.border }}
          className="px-5 py-4 border-b flex items-center justify-between gap-3"
        >
          <div className="flex items-center gap-2.5 min-w-0">
            <FolderHeart
              style={{ color: tokens.accent }}
              className="w-5 h-5 shrink-0"
            />
            <div className="min-w-0">
              <h3 className="font-display font-extrabold text-base truncate">
                {t.library.manageFoldersTitle}
              </h3>
              <p
                style={{ color: tokens.textSecondary }}
                className="text-xs truncate"
              >
                {series.title}
              </p>
            </div>
          </div>
          <button
            type="button"
            onClick={onClose}
            aria-label={t.common.close}
            style={{
              backgroundColor: tokens.surfaceAlt,
              borderColor: tokens.border,
            }}
            className="w-10 h-10 rounded-xl border flex items-center justify-center hover:opacity-80 cursor-pointer shrink-0"
          >
            <X className="w-4 h-4" />
          </button>
        </div>

        {/* Series mini preview */}
        <div
          style={{
            backgroundColor: tokens.surfaceAlt,
            borderColor: tokens.border,
          }}
          className="px-5 py-3 border-b flex items-center gap-3"
        >
          <div
            style={{
              borderColor: tokens.border,
              backgroundColor: tokens.surface,
            }}
            className="w-10 h-14 rounded-lg border overflow-hidden shrink-0"
          >
            {seriesCover ? (
              <img
                src={seriesCover}
                alt={series.title}
                onError={(e) => applyMediaFallbackOnError(e.currentTarget)}
                className="w-full h-full object-cover"
              />
            ) : (
              <div className="w-full h-full flex items-center justify-center opacity-50">
                <FolderHeart className="w-4 h-4" />
              </div>
            )}
          </div>
          <div className="min-w-0 flex-1">
            <div className="text-xs font-extrabold truncate">
              {series.title}
            </div>
            <div
              style={{ color: tokens.textSecondary }}
              className="text-[11px] mt-0.5"
            >
              {collections.filter((c) => c.contains_series).length}{" "}
              {t.library.tabCollections}
            </div>
          </div>
        </div>

        {/* Folders List */}
        <div className="p-4 space-y-2 overflow-y-auto flex-1">
          {loading ? (
            <div className="py-8 flex items-center justify-center gap-2 text-xs opacity-70">
              <Loader2 className="w-4 h-4 animate-spin" />
              <span>{t.common.loading}</span>
            </div>
          ) : collections.length === 0 ? (
            <div
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
                color: tokens.textSecondary,
              }}
              className="p-5 rounded-xl border text-center text-xs leading-relaxed"
            >
              {t.library.noFoldersYetHint}
            </div>
          ) : (
            collections.map((col) => {
              const checked = Boolean(col.contains_series);
              const isBusy = busyId === col.id;
              const colCover = resolveMediaUrl(col.cover_url);
              return (
                <button
                  key={col.id}
                  type="button"
                  disabled={isBusy}
                  onClick={() => toggleMembership(col)}
                  style={{
                    backgroundColor: checked
                      ? `${tokens.accent}14`
                      : tokens.surfaceAlt,
                    borderColor: checked ? tokens.accent : tokens.border,
                  }}
                  className="w-full min-h-14 px-3 py-2.5 rounded-xl border-[1.5px] flex items-center justify-between gap-3 text-left transition cursor-pointer hover:opacity-90"
                >
                  <div className="flex items-center gap-3 min-w-0">
                    <div
                      style={{
                        borderColor: tokens.border,
                        backgroundColor: tokens.surface,
                      }}
                      className="w-9 h-9 rounded-lg border overflow-hidden shrink-0 flex items-center justify-center"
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
                          className="w-4 h-4"
                        />
                      )}
                    </div>
                    <div className="min-w-0">
                      <div className="font-display font-extrabold text-sm truncate">
                        {col.name}
                      </div>
                      <div
                        style={{ color: tokens.textSecondary }}
                        className="text-xs"
                      >
                        {Number(col.series_count ?? 0)} {t.common.series}
                      </div>
                    </div>
                  </div>
                  <span
                    style={{
                      backgroundColor: checked ? tokens.accent : tokens.surface,
                      borderColor: checked ? tokens.accent : tokens.border,
                      color: checked ? "#ffffff" : tokens.textPrimary,
                    }}
                    className="w-8 h-8 rounded-lg border flex items-center justify-center shrink-0"
                  >
                    {isBusy ? (
                      <Loader2 className="w-4 h-4 animate-spin" />
                    ) : checked ? (
                      <Check className="w-4 h-4" />
                    ) : (
                      <Plus className="w-4 h-4" />
                    )}
                  </span>
                </button>
              );
            })
          )}
        </div>

        {/* Create new folder + add */}
        <form
          onSubmit={handleCreateAndAdd}
          style={{ borderColor: tokens.border }}
          className="p-4 border-t flex items-center gap-2"
        >
          <div className="relative flex-1 min-w-0">
            <FolderPlus
              style={{ color: tokens.textSecondary }}
              className="w-4 h-4 absolute left-3 top-1/2 -translate-y-1/2 pointer-events-none"
            />
            <input
              type="text"
              value={newName}
              onChange={(e) => setNewName(e.target.value)}
              placeholder={t.library.createAndAddPlaceholder}
              maxLength={255}
              className="pop-input w-full pl-9 pr-3 py-2.5 text-xs min-h-11"
            />
          </div>
          <button
            type="submit"
            disabled={!newName.trim() || creating}
            className="pop-btn-primary px-4 py-2.5 text-xs min-h-11 shrink-0 inline-flex items-center gap-1.5 cursor-pointer"
          >
            {creating ? (
              <Loader2 className="w-4 h-4 animate-spin" />
            ) : (
              <Plus className="w-4 h-4" />
            )}
            <span>{t.library.createAndAddBtn}</span>
          </button>
        </form>
      </div>
    </div>
  );
}
