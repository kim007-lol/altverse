"use client";

import React, { useEffect, useMemo, useRef, useState } from "react";
import {
  Bell,
  Briefcase,
  FileText,
  FolderOpen,
  Heart,
  Image as ImageIcon,
  Mail,
  MessageCircle,
  MessageSquare,
  Phone,
  Search,
  Send,
  Sun,
  User,
  Video,
  X,
} from "lucide-react";
import {
  CLASSIC_QUICK_SLIDE_CARDS,
  type ClassicQuickSlideCard,
} from "@/lib/classic-autosplit";
import {
  CLASSIC_SKIN_CATEGORIES,
  filterClassicSkinCatalog,
  groupClassicSkinsByApp,
  type ClassicSkinCatalogEntry,
  type ClassicSkinCategoryId,
} from "@/lib/classic-skin-catalog";
import { useLanguageStore } from "@/lib/language-store";

export interface ClassicSlidePickerModalProps {
  open: boolean;
  onClose: () => void;
  onSelectCard: (card: ClassicQuickSlideCard) => void;
  onSelectAnySkin: (mode: string, skin: string) => void;
  onSelectMultiImages: (files: FileList) => void;
  onOpenQuickScript: () => void;
  isUploadingImages?: boolean;
}

const QUICK_CARD_BY_ID = new Map(
  CLASSIC_QUICK_SLIDE_CARDS.map((card) => [card.id, card]),
);

function renderEntryIcon(entry: ClassicSkinCatalogEntry) {
  if (
    entry.id === "twitter" ||
    entry.id === "x_profile" ||
    entry.id === "x_home" ||
    entry.id === "x_dm" ||
    entry.id === "x_dm_inbox"
  ) {
    return <span className="text-sm font-black leading-none">X</span>;
  }
  if (entry.mode === "search" || entry.id === "google_search") {
    return <Search className="h-4 w-4" />;
  }
  if (entry.mode === "dating" || entry.id.startsWith("bumble")) {
    return <Heart className="h-4 w-4" />;
  }
  if (entry.supportsMultiImage || entry.mode === "image" || entry.mode === "cover") {
    return entry.supportsMultiImage ? (
      <FolderOpen className="h-4 w-4" />
    ) : (
      <ImageIcon className="h-4 w-4" />
    );
  }
  if (entry.mode === "narration") return <FileText className="h-4 w-4" />;
  if (entry.mode === "lockscreen") return <Bell className="h-4 w-4" />;
  if (entry.mode === "call") {
    return entry.id.includes("video") || entry.id.includes("facetime") ? (
      <Video className="h-4 w-4" />
    ) : (
      <Phone className="h-4 w-4" />
    );
  }
  if (entry.mode === "corpo") {
    return entry.id === "gmail_thread" ? (
      <Mail className="h-4 w-4" />
    ) : (
      <Briefcase className="h-4 w-4" />
    );
  }
  if (entry.mode === "story" || entry.mode === "story_notes") {
    return <Sun className="h-4 w-4" />;
  }
  if (entry.mode === "profile") return <User className="h-4 w-4" />;
  if (entry.mode === "inbox") return <Heart className="h-4 w-4" />;
  if (entry.mode === "post") return <ImageIcon className="h-4 w-4" />;
  if (entry.id === "whatsapp") return <MessageSquare className="h-4 w-4" />;
  if (entry.id === "ig_dm") return <Send className="h-4 w-4" />;
  return <MessageCircle className="h-4 w-4" />;
}

export const ClassicSlidePickerModal: React.FC<ClassicSlidePickerModalProps> = ({
  open,
  onClose,
  onSelectCard,
  onSelectAnySkin,
  onSelectMultiImages,
  onOpenQuickScript,
  isUploadingImages = false,
}) => {
  const locale = useLanguageStore((s) => s.locale);
  const isId = locale === "id";
  const tr = (enText: string, idText: string) => (isId ? idText : enText);

  const [query, setQuery] = useState("");
  const [selectedCategory, setSelectedCategory] = useState<
    ClassicSkinCategoryId | "all"
  >("all");
  const fileInputRef = useRef<HTMLInputElement | null>(null);
  const searchInputRef = useRef<HTMLInputElement | null>(null);
  const onCloseRef = useRef(onClose);
  onCloseRef.current = onClose;

  useEffect(() => {
    if (!open) return;
    setQuery("");
    setSelectedCategory("all");
    const raf = window.requestAnimationFrame(() => {
      searchInputRef.current?.focus();
    });
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === "Escape") {
        e.preventDefault();
        e.stopPropagation();
        onCloseRef.current();
      }
    };
    window.addEventListener("keydown", onKeyDown, true);
    return () => {
      window.cancelAnimationFrame(raf);
      window.removeEventListener("keydown", onKeyDown, true);
    };
  }, [open]);

  const allGroups = useMemo(() => groupClassicSkinsByApp(), []);
  const trimmedQuery = query.trim();

  const filteredItems = useMemo(
    () =>
      filterClassicSkinCatalog(
        trimmedQuery,
        isId ? "id" : "en",
        selectedCategory,
      ),
    [trimmedQuery, isId, selectedCategory],
  );

  const showGroupedSections = selectedCategory === "all" && !trimmedQuery;

  const handleSelectEntry = (entry: ClassicSkinCatalogEntry) => {
    if (entry.supportsMultiImage) {
      fileInputRef.current?.click();
      return;
    }
    const quickCard = entry.quickCardId
      ? QUICK_CARD_BY_ID.get(entry.quickCardId)
      : undefined;
    if (quickCard) {
      onSelectCard(quickCard);
    } else {
      onSelectAnySkin(entry.mode, entry.id);
    }
    onClose();
  };

  if (!open) return null;

  return (
    <div
      className="fixed inset-0 z-50 flex items-end justify-center bg-black/70 p-0 md:items-center md:p-4"
      role="dialog"
      aria-modal="true"
      aria-label={tr("Add slide", "Tambah slide")}
      onClick={(e) => {
        if (e.target === e.currentTarget) onClose();
      }}
    >
      <div className="flex max-h-[90vh] w-full max-w-2xl flex-col overflow-hidden rounded-t-3xl border border-white/10 bg-[#141720] text-slate-100 shadow-2xl md:rounded-3xl">
        {/* Sticky Header + Search + Category Jump Chips */}
        <div className="border-b border-white/10 bg-[#141720] px-5 pb-3.5 pt-4">
          <div className="flex items-start justify-between gap-3">
            <div>
              <h2 className="text-lg font-bold tracking-tight text-white">
                {tr("Add Slide", "Tambah Slide")}
              </h2>
              <p className="mt-0.5 text-xs text-slate-400">
                {tr(
                  "Browse all slide styles by app, search by keyword, or write a quick script.",
                  "Pilih tipe slide berdasarkan aplikasi, cari dengan kata kunci, atau tulis cepat sekaligus.",
                )}
              </p>
            </div>
            <button
              type="button"
              onClick={onClose}
              aria-label={tr("Close", "Tutup")}
              className="flex min-h-[44px] min-w-[44px] shrink-0 items-center justify-center rounded-xl border border-white/15 bg-[#181C26] text-slate-200 transition hover:bg-white/10 hover:text-white"
            >
              <X className="h-4 w-4" />
            </button>
          </div>

          {/* Search Input */}
          <div className="mt-3">
            <label htmlFor="classic-slide-search" className="sr-only">
              {tr("Search slide type or app", "Cari tipe slide atau aplikasi")}
            </label>
            <div className="relative flex items-center">
              <Search className="pointer-events-none absolute left-3.5 h-4 w-4 text-slate-400" />
              <input
                id="classic-slide-search"
                ref={searchInputRef}
                type="search"
                value={query}
                onChange={(e) => setQuery(e.target.value)}
                placeholder={tr(
                  "Search: WhatsApp, call, narration, notes, email, discord, story...",
                  "Cari: WhatsApp, telepon, narasi, notes, email, discord, story...",
                )}
                className="min-h-[44px] w-full rounded-xl border border-white/15 bg-[#0D0F14] pl-10 pr-10 text-base text-white placeholder:text-slate-500 outline-none focus:border-amber-500 sm:text-xs"
              />
              {query ? (
                <button
                  type="button"
                  onClick={() => {
                    setQuery("");
                    searchInputRef.current?.focus();
                  }}
                  aria-label={tr("Clear search", "Bersihkan pencarian")}
                  className="absolute right-1.5 flex h-9 w-9 items-center justify-center rounded-lg text-slate-400 hover:bg-white/10 hover:text-white"
                >
                  <X className="h-3.5 w-3.5" />
                </button>
              ) : null}
            </div>
          </div>

          {/* Quick-jump Category Chips */}
          <div
            role="tablist"
            aria-label={tr("Slide categories", "Kategori slide")}
            className="mt-3 flex gap-1.5 overflow-x-auto pb-1"
          >
            <button
              type="button"
              role="tab"
              aria-selected={selectedCategory === "all"}
              onClick={() => setSelectedCategory("all")}
              className={`min-h-[44px] shrink-0 rounded-xl border px-3 text-xs font-semibold transition ${
                selectedCategory === "all"
                  ? "border-amber-500/80 bg-amber-600 text-white"
                  : "border-white/15 bg-[#181C26] text-slate-300 hover:bg-white/10 hover:text-white"
              }`}
            >
              {tr("All", "Semua")}
            </button>
            {CLASSIC_SKIN_CATEGORIES.map((cat) => {
              const active = selectedCategory === cat.id;
              return (
                <button
                  key={cat.id}
                  type="button"
                  role="tab"
                  aria-selected={active}
                  onClick={() => setSelectedCategory(cat.id)}
                  className={`min-h-[44px] shrink-0 rounded-xl border px-3 text-xs font-semibold transition ${
                    active
                      ? "border-amber-500/80 bg-amber-600 text-white"
                      : "border-white/15 bg-[#181C26] text-slate-300 hover:bg-white/10 hover:text-white"
                  }`}
                >
                  {isId ? cat.labelId : cat.labelEn}
                </button>
              );
            })}
          </div>
        </div>

        {/* Scrollable Content */}
        <div className="flex-1 space-y-5 overflow-y-auto px-5 py-4">
          {/* Quick Script CTA (shown when not actively searching) */}
          {!trimmedQuery ? (
            <div className="flex flex-col justify-between gap-3 rounded-2xl border border-amber-500/30 bg-[#1A1E2A] p-4 sm:flex-row sm:items-center">
              <div className="min-w-0">
                <div className="flex items-center gap-2 text-sm font-bold text-white">
                  <FileText className="h-4 w-4 text-amber-400" />
                  <span>{tr("Quick Script", "Tulis Cepat")}</span>
                </div>
                <p className="mt-1 text-xs leading-relaxed text-slate-300">
                  {tr(
                    "Paste mixed narration and dialogue (Name: text) to generate structured slides automatically.",
                    "Tempel narasi dan dialog (Nama: pesan) sekaligus untuk otomatis dipecah jadi beberapa slide rapi.",
                  )}
                </p>
              </div>
              <button
                type="button"
                onClick={() => {
                  onClose();
                  onOpenQuickScript();
                }}
                className="inline-flex min-h-[44px] shrink-0 items-center justify-center gap-2 rounded-xl bg-amber-600 px-4 text-xs font-semibold text-white transition hover:bg-amber-500"
              >
                <FileText className="h-3.5 w-3.5" />
                {tr("Open Quick Script", "Buka Tulis Cepat")}
              </button>
            </div>
          ) : null}

          {showGroupedSections ? (
            <div className="space-y-5">
              {allGroups.map((group) => (
                <section key={group.id} className="space-y-2.5">
                  <div className="flex items-center justify-between">
                    <h3 className="text-xs font-bold uppercase tracking-wider text-amber-300">
                      {isId ? group.labelId : group.labelEn}
                    </h3>
                    <span className="text-[11px] tabular-nums text-slate-400">
                      {group.items.length}
                    </span>
                  </div>
                  <div className="grid grid-cols-2 gap-2 sm:grid-cols-3">
                    {group.items.map((entry) => (
                      <button
                        key={`${group.id}:${entry.mode}:${entry.id}`}
                        type="button"
                        disabled={isUploadingImages && entry.supportsMultiImage}
                        onClick={() => handleSelectEntry(entry)}
                        className="group flex min-h-[68px] items-start gap-2.5 rounded-xl border border-white/10 bg-[#181C26] p-3 text-left transition hover:border-amber-500/60 hover:bg-[#1E2330] disabled:opacity-50"
                      >
                        <span className="mt-0.5 flex h-9 w-9 shrink-0 items-center justify-center rounded-xl border border-white/10 bg-[#0D0F14] text-amber-400 transition group-hover:border-amber-500/40">
                          {renderEntryIcon(entry)}
                        </span>
                        <span className="min-w-0 flex-1">
                          <span className="block truncate text-xs font-semibold text-white">
                            {entry.supportsMultiImage && isUploadingImages
                              ? tr("Uploading...", "Mengunggah...")
                              : isId
                                ? entry.labelId
                                : entry.labelEn}
                          </span>
                          <span className="mt-0.5 line-clamp-2 block text-[11px] leading-snug text-slate-400">
                            {isId ? entry.subtitleId : entry.subtitleEn}
                          </span>
                        </span>
                      </button>
                    ))}
                  </div>
                </section>
              ))}
            </div>
          ) : filteredItems.length > 0 ? (
            <div className="space-y-2.5">
              <div className="flex items-center justify-between">
                <span className="text-xs font-semibold text-slate-300">
                  {tr(
                    `${filteredItems.length} slide types found`,
                    `${filteredItems.length} tipe slide ditemukan`,
                  )}
                </span>
                {trimmedQuery ? (
                  <button
                    type="button"
                    onClick={() => {
                      setQuery("");
                      setSelectedCategory("all");
                      searchInputRef.current?.focus();
                    }}
                    className="text-xs font-semibold text-amber-400 hover:underline"
                  >
                    {tr("Reset search", "Reset pencarian")}
                  </button>
                ) : null}
              </div>
              <div className="grid grid-cols-2 gap-2 sm:grid-cols-3">
                {filteredItems.map((entry) => (
                  <button
                    key={`${entry.mode}:${entry.id}`}
                    type="button"
                    disabled={isUploadingImages && entry.supportsMultiImage}
                    onClick={() => handleSelectEntry(entry)}
                    className="group flex min-h-[68px] items-start gap-2.5 rounded-xl border border-white/10 bg-[#181C26] p-3 text-left transition hover:border-amber-500/60 hover:bg-[#1E2330] disabled:opacity-50"
                  >
                    <span className="mt-0.5 flex h-9 w-9 shrink-0 items-center justify-center rounded-xl border border-white/10 bg-[#0D0F14] text-amber-400 transition group-hover:border-amber-500/40">
                      {renderEntryIcon(entry)}
                    </span>
                    <span className="min-w-0 flex-1">
                      <span className="block truncate text-xs font-semibold text-white">
                        {entry.supportsMultiImage && isUploadingImages
                          ? tr("Uploading...", "Mengunggah...")
                          : isId
                            ? entry.labelId
                            : entry.labelEn}
                      </span>
                      <span className="mt-0.5 line-clamp-2 block text-[11px] leading-snug text-slate-400">
                        {isId ? entry.subtitleId : entry.subtitleEn}
                      </span>
                    </span>
                  </button>
                ))}
              </div>
            </div>
          ) : (
            <div className="rounded-2xl border border-dashed border-white/15 bg-[#0D0F14] p-8 text-center">
              <p className="text-sm font-semibold text-white">
                {tr(
                  `No slide type matches "${trimmedQuery}".`,
                  `Tidak ada tipe slide yang cocok dengan "${trimmedQuery}".`,
                )}
              </p>
              <p className="mt-1 text-xs text-slate-400">
                {tr(
                  "Try searching by app name or format such as WhatsApp, call, email, notes, or lockscreen.",
                  "Coba cari nama aplikasi atau format seperti WhatsApp, telepon, email, notes, atau lockscreen.",
                )}
              </p>
              <button
                type="button"
                onClick={() => {
                  setQuery("");
                  setSelectedCategory("all");
                  searchInputRef.current?.focus();
                }}
                className="mt-4 inline-flex min-h-[44px] items-center justify-center rounded-xl bg-amber-600 px-4 text-xs font-semibold text-white hover:bg-amber-500"
              >
                {tr("Reset search", "Reset pencarian")}
              </button>
            </div>
          )}

          <p className="border-t border-white/10 pt-3 text-[11px] leading-relaxed text-slate-400">
            {tr(
              '"Own Images" lets you upload multiple images created outside the app; each file becomes one slide in order.',
              '"Gambar Sendiri" memudahkanmu mengunggah 1 atau banyak gambar sekaligus; tiap file otomatis jadi satu slide sesuai urutan pilih.',
            )}
          </p>
        </div>

        <input
          ref={fileInputRef}
          type="file"
          multiple
          accept="image/*"
          className="hidden"
          onChange={(e) => {
            if (e.target.files && e.target.files.length > 0) {
              onSelectMultiImages(e.target.files);
              e.target.value = "";
              onClose();
            }
          }}
        />
      </div>
    </div>
  );
};
