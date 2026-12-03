"use client";

import React, { useEffect, useMemo, useState } from "react";
import {
  ArrowRight,
  Check,
  CheckSquare,
  Copy,
  Download,
  ExternalLink,
  FileDown,
  FileText,
  Plus,
  Share2,
  Trash2,
  X,
} from "lucide-react";
import { chunkSlidesForX } from "@/lib/classic-autosplit";
import {
  CLASSIC_EXPORT_PRESETS,
  buildClassicExportFilename,
  buildEpisodePromoCopy,
  chunkSlidesForPlatform,
  type ClassicExportPresetId,
} from "@/lib/classic-export-helpers";
import { useLanguageStore } from "@/lib/language-store";
import type {
  ClassicCastMember,
  ClassicPanelRecord,
} from "@/lib/classic-studio-logic";
import type { ClassicEmojiStyle } from "@/lib/classic-emoji";
import { ClassicSlideCanvas } from "./ClassicSlideCanvas";

export interface ClassicExportProgressState {
  current: number;
  total: number;
  label?: string;
}

export interface ClassicDeretanSlideViewProps {
  panels: ClassicPanelRecord[];
  selectedIdx: number;
  cast: ClassicCastMember[];
  watermarkText: string;
  defaultWaWallpaperUrl?: string;
  defaultEmojiStyle?: ClassicEmojiStyle;
  seriesTitle?: string;
  episodeTitle?: string;
  episodeNumber?: number | string;
  episodeSynopsis?: string;
  episodeUrl?: string;
  targetSlides: number;
  onChangeTargetSlides: (nextTarget: number) => void;
  onSelectSlide: (idx: number) => void;
  onOpenAddPicker: () => void;
  onDuplicateSlide?: (idx: number) => void;
  onDeleteSlide: (idx: number) => void;
  onDeleteMultipleSlides: (indices: number[]) => void;
  onMoveOverflow: () => Promise<void> | void;
  isMovingOverflow?: boolean;
  onCopySlideImage: (idx: number) => Promise<void> | void;
  onExportSelected: (
    indices: number[],
    format: "png" | "zip" | "pdf",
    preset?: ClassicExportPresetId,
  ) => Promise<void> | void;
  isExporting?: boolean;
  exportProgress?: ClassicExportProgressState | null;
  onCancelExport?: () => void;
}

function getSlideShortLabel(panel: ClassicPanelRecord, isId = false): string {
  if (panel.mode === "narration") return isId ? "Narasi" : "Narration";
  if (panel.mode === "call") return isId ? "Telepon" : "Call";
  if (panel.mode === "lockscreen") return isId ? "Layar Notif" : "Lock Screen";
  if (panel.mode === "image") return isId ? "Gambar" : "Image";
  if (panel.mode === "cover") return "Cover";
  if (panel.mode === "post") {
    if (panel.skin === "twitter") return "Post X";
    if (panel.skin === "x_home") return isId ? "Beranda X" : "X Home";
    if (panel.skin === "instagram") return "Post IG";
    if (panel.skin === "threads_post") return "Threads";
    if (panel.skin === "tiktok_post") return "TikTok";
    return "Post";
  }
  if (panel.mode === "story") {
    if (panel.skin === "wa_status") return isId ? "Status WA" : "WA Status";
    return "IG Story";
  }
  if (panel.mode === "dating") {
    if (panel.skin === "bumble_match") return "Bumble Match";
    return "Bumble Swipe";
  }
  if (panel.mode === "search") return "Google";
  if (panel.mode === "profile") return isId ? "Profil" : "Profile";
  if (panel.mode === "inbox") {
    if (panel.skin === "x_dm_inbox") return "X DM Inbox";
    return isId ? "Notif IG" : "IG Activity";
  }
  if (panel.mode === "chat") {
    if (panel.skin === "whatsapp") return "WhatsApp";
    if (panel.skin === "imessage_glass" || panel.skin === "imessage")
      return "iMessage";
    if (panel.skin === "ig_dm") return "DM IG";
    if (panel.skin === "bumble_chat") return "Bumble Chat";
    if (panel.skin === "x_dm") return "X DM";
    if (panel.skin === "line") return "LINE";
    if (panel.skin === "telegram") return "Telegram";
    if (panel.skin === "discord") return "Discord";
    return "Chat";
  }
  return panel.mode;
}

function getSlidePreviewSnippet(panel: ClassicPanelRecord): string {
  const doc = (panel.doc_json || {}) as Record<string, any>;
  if (Array.isArray(doc.messages) && doc.messages.length > 0) {
    const first = doc.messages.find(
      (m: any) => typeof m?.text === "string" && m.text.trim(),
    );
    if (first?.text) return String(first.text).trim().slice(0, 48);
  }
  if (Array.isArray(doc.paragraphs) && doc.paragraphs.length > 0) {
    const first = doc.paragraphs.find(
      (p: any) => typeof p === "string" && p.trim(),
    );
    if (first) return String(first).trim().slice(0, 48);
  }
  for (const key of [
    "postText",
    "titleText",
    "sceneHeader",
    "caption",
    "text",
    "body",
    "bio",
  ]) {
    if (typeof doc[key] === "string" && doc[key].trim()) {
      return String(doc[key]).trim().slice(0, 48);
    }
  }
  return "";
}

const PRESET_ORDER: ClassicExportPresetId[] = ["instagram", "x", "tiktok"];

export const ClassicDeretanSlideView: React.FC<
  ClassicDeretanSlideViewProps
> = ({
  panels,
  selectedIdx,
  cast,
  watermarkText,
  defaultWaWallpaperUrl = "",
  defaultEmojiStyle = "native",
  seriesTitle = "AU Classic",
  episodeTitle = "",
  episodeNumber,
  episodeSynopsis = "",
  episodeUrl = "",
  targetSlides,
  onChangeTargetSlides,
  onSelectSlide,
  onOpenAddPicker,
  onDuplicateSlide,
  onDeleteSlide,
  onDeleteMultipleSlides,
  onMoveOverflow,
  isMovingOverflow = false,
  onCopySlideImage,
  onExportSelected,
  isExporting = false,
  exportProgress = null,
  onCancelExport,
}) => {
  const locale = useLanguageStore((s) => s.locale);
  const isId = locale === "id";
  const tr = (enText: string, idText: string) => (isId ? idText : enText);
  const [selectMode, setSelectMode] = useState(false);
  const [selectedOrder, setSelectedOrder] = useState<number[]>([]);
  const [showShareXModal, setShowShareXModal] = useState(false);
  const [showExportModal, setShowExportModal] = useState(false);
  const [exportPreset, setExportPreset] =
    useState<ClassicExportPresetId>("instagram");
  const [copiedIdx, setCopiedIdx] = useState<number | null>(null);
  const [copiedPromo, setCopiedPromo] = useState(false);

  useEffect(() => {
    if (!showShareXModal && !showExportModal) return;
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape") {
        setShowShareXModal(false);
        if (!isExporting) setShowExportModal(false);
      }
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [showShareXModal, showExportModal, isExporting]);

  const safeTarget = Math.max(5, Math.min(100, targetSlides || 20));
  const overflowCount = Math.max(0, panels.length - safeTarget);
  const progressPct = Math.min(
    100,
    Math.round((panels.length / safeTarget) * 100),
  );

  const toggleIndexSelection = (idx: number) => {
    setSelectedOrder((prev) =>
      prev.includes(idx) ? prev.filter((i) => i !== idx) : [...prev, idx],
    );
  };

  const activeIndices = useMemo(() => {
    if (selectMode && selectedOrder.length > 0) return selectedOrder;
    return panels.map((_, i) => i);
  }, [selectMode, selectedOrder, panels]);

  const xPostGroups = useMemo(
    () => chunkSlidesForX(activeIndices, 4),
    [activeIndices],
  );

  const platformPlan = useMemo(
    () => chunkSlidesForPlatform(activeIndices, exportPreset),
    [activeIndices, exportPreset],
  );

  const sampleFilename = useMemo(
    () =>
      buildClassicExportFilename({
        slideIndex: (activeIndices[0] ?? 0) + 1,
        episodeNumber,
        episodeTitle,
        seriesTitle,
        ext: "png",
      }),
    [activeIndices, episodeNumber, episodeTitle, seriesTitle],
  );

  const promoCopyText = useMemo(
    () =>
      buildEpisodePromoCopy({
        seriesTitle,
        episodeNumber,
        episodeTitle,
        synopsis: episodeSynopsis,
        url: episodeUrl,
        locale: isId ? "id" : "en",
      }),
    [seriesTitle, episodeNumber, episodeTitle, episodeSynopsis, episodeUrl, isId],
  );

  const handleCopyOne = async (idx: number) => {
    await onCopySlideImage(idx);
    setCopiedIdx(idx);
    window.setTimeout(() => {
      setCopiedIdx((curr) => (curr === idx ? null : curr));
    }, 1800);
  };

  const handleCopyPromoText = async () => {
    try {
      if (navigator?.clipboard?.writeText) {
        await navigator.clipboard.writeText(promoCopyText);
      } else {
        const ta = document.createElement("textarea");
        ta.value = promoCopyText;
        ta.style.position = "fixed";
        ta.style.opacity = "0";
        document.body.appendChild(ta);
        ta.select();
        document.execCommand("copy");
        document.body.removeChild(ta);
      }
      setCopiedPromo(true);
      window.setTimeout(() => setCopiedPromo(false), 2000);
    } catch {
      // Ignore restricted clipboard failures
    }
  };

  const activePresetMeta = CLASSIC_EXPORT_PRESETS[exportPreset];
  const exportPct =
    exportProgress && exportProgress.total > 0
      ? Math.min(
          100,
          Math.round((exportProgress.current / exportProgress.total) * 100),
        )
      : 0;

  return (
    <div className="space-y-4">
      {/* Header + Target Slide Progress */}
      <div className="rounded-2xl border border-white/10 bg-[#141720] p-4">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <div>
            <h2 className="text-lg font-bold tracking-tight text-white">
              {tr("Slide Grid", "Deretan Slide")}
            </h2>
            <div className="mt-1 flex items-center gap-2 text-xs text-slate-300">
              <span className="font-semibold tabular-nums text-white">
                {panels.length} / {safeTarget} {tr("slides", "slide")}
              </span>
              <span className="text-slate-500">·</span>
              <label className="inline-flex items-center gap-1.5 text-[11px] text-slate-400">
                Target:
                <input
                  type="number"
                  min={5}
                  max={100}
                  value={safeTarget}
                  onChange={(e) =>
                    onChangeTargetSlides(
                      Math.max(5, Math.min(100, Number(e.target.value) || 20)),
                    )
                  }
                  className="w-14 rounded-lg border border-white/15 bg-[#0D0F14] px-2 py-0.5 text-center text-xs text-white"
                />
              </label>
            </div>
          </div>

          <div className="flex flex-wrap items-center gap-2">
            <button
              type="button"
              onClick={() => {
                setSelectMode((v) => {
                  const next = !v;
                  if (!next) setSelectedOrder([]);
                  return next;
                });
              }}
              className={`inline-flex min-h-[44px] items-center gap-1.5 rounded-xl border px-3 text-xs font-semibold transition ${
                selectMode
                  ? "border-amber-500/70 bg-amber-600/20 text-amber-200"
                  : "border-white/15 bg-[#181C26] text-slate-200 hover:bg-white/10"
              }`}
            >
              <CheckSquare className="h-3.5 w-3.5" />
              {selectMode
                ? tr(
                    `Done (${selectedOrder.length})`,
                    `Selesai Pilih (${selectedOrder.length})`,
                  )
                : tr("Multi-select", "Pilih banyak")}
            </button>

            <button
              type="button"
              onClick={onOpenAddPicker}
              className="inline-flex min-h-[44px] items-center gap-1.5 rounded-xl bg-amber-600 px-3.5 text-xs font-semibold text-white transition hover:bg-amber-500"
            >
              <Plus className="h-3.5 w-3.5" />
              {tr("Add Slide", "Tambah Slide")}
            </button>
          </div>
        </div>

        {/* Progress bar */}
        <div className="mt-3 h-2 w-full overflow-hidden rounded-full bg-white/10">
          <div
            style={{ width: `${progressPct}%` }}
            className={`h-full rounded-full transition-all duration-300 ${
              overflowCount > 0 ? "bg-rose-500" : "bg-amber-500"
            }`}
          />
        </div>

        {/* Soft Overflow Banner (non-blocking) */}
        {overflowCount > 0 ? (
          <div className="mt-3 flex flex-wrap items-center justify-between gap-2.5 rounded-xl border border-amber-500/40 bg-amber-500/10 px-3.5 py-2.5 text-xs">
            <p className="text-amber-100">
              {isId ? (
                <>
                  Episode ini punya <strong>{overflowCount} slide kelebihan</strong>{" "}
                  dari target {safeTarget} slide. Kamu tetap boleh lanjut, atau
                  pindahkan slide #{safeTarget + 1}..#{panels.length} ke episode
                  berikutnya.
                </>
              ) : (
                <>
                  This episode has{" "}
                  <strong>{overflowCount} overflow slides</strong> above the
                  target of {safeTarget} slides. You can keep editing or move
                  slides #{safeTarget + 1}..#{panels.length} to the next episode.
                </>
              )}
            </p>
            <button
              type="button"
              disabled={isMovingOverflow}
              onClick={onMoveOverflow}
              className="inline-flex min-h-[44px] shrink-0 items-center gap-1.5 rounded-xl bg-amber-500 px-3.5 text-xs font-semibold text-slate-950 transition hover:bg-amber-400 disabled:opacity-50"
            >
              <span>
                {isMovingOverflow
                  ? tr("Moving...", "Memindahkan...")
                  : tr("Move Overflow", "Pindahkan Kelebihan")}
              </span>
              <ArrowRight className="h-3.5 w-3.5" />
            </button>
          </div>
        ) : null}
      </div>

      {/* Action / Promo Export Bar */}
      <div className="flex flex-wrap items-center justify-between gap-2 rounded-2xl border border-white/10 bg-[#141720] px-3.5 py-2.5">
        <div className="flex flex-wrap items-center gap-2">
          {selectMode ? (
            <>
              <button
                type="button"
                onClick={() => setSelectedOrder(panels.map((_, i) => i))}
                className="min-h-[36px] rounded-lg border border-white/15 bg-[#181C26] px-2.5 text-[11px] font-medium text-slate-200 hover:bg-white/10"
              >
                {tr("Select all", "Pilih semua")}
              </button>
              <button
                type="button"
                onClick={() => setSelectedOrder([])}
                className="min-h-[36px] rounded-lg border border-white/15 bg-[#181C26] px-2.5 text-[11px] font-medium text-slate-300 hover:bg-white/10"
              >
                {tr("Clear", "Bersihkan")}
              </button>
            </>
          ) : (
            <span className="text-[11px] text-slate-400">
              {isId ? (
                <>
                  Klik slide untuk mengedit, atau gunakan <strong>Ekspor Slide</strong>{" "}
                  untuk Instagram, X, &amp; TikTok.
                </>
              ) : (
                <>
                  Click a slide to edit, or use <strong>Export Slides</strong>{" "}
                  for Instagram, X, &amp; TikTok.
                </>
              )}
            </span>
          )}
        </div>

        <div className="flex flex-wrap items-center gap-1.5">
          <button
            type="button"
            onClick={() => void handleCopyPromoText()}
            className={`inline-flex min-h-[44px] items-center gap-1.5 rounded-xl border px-3 text-[11px] font-semibold transition ${
              copiedPromo
                ? "border-emerald-500/60 bg-emerald-500/20 text-emerald-200"
                : "border-white/15 bg-[#181C26] text-slate-100 hover:bg-white/10"
            }`}
          >
            {copiedPromo ? (
              <>
                <Check className="h-3.5 w-3.5 text-emerald-400" />
                {tr("Copied!", "Tersalin!")}
              </>
            ) : (
              <>
                <FileText className="h-3.5 w-3.5 text-amber-400" />
                {tr(
                  "Copy Title + Synopsis + Link",
                  "Salin Judul + Sinopsis + Tautan",
                )}
              </>
            )}
          </button>

          <button
            type="button"
            disabled={isExporting || panels.length === 0}
            onClick={() =>
              void handleCopyOne(
                selectMode && selectedOrder.length > 0
                  ? selectedOrder[0]
                  : selectedIdx,
              )
            }
            className="inline-flex min-h-[44px] items-center gap-1.5 rounded-xl border border-white/15 bg-[#181C26] px-3 text-[11px] font-semibold text-slate-100 hover:bg-white/10 disabled:opacity-40"
          >
            <Copy className="h-3.5 w-3.5" />
            {tr("Copy Image", "Salin Gambar")}
          </button>

          <button
            type="button"
            disabled={isExporting || activeIndices.length === 0}
            onClick={() => setShowShareXModal(true)}
            className="inline-flex min-h-[44px] items-center gap-1.5 rounded-xl border border-white/15 bg-[#181C26] px-3 text-[11px] font-semibold text-slate-100 hover:bg-white/10 disabled:opacity-40"
          >
            <Share2 className="h-3.5 w-3.5 text-amber-400" />
            {tr(
              `X Thread (${xPostGroups.length} posts)`,
              `Thread X (${xPostGroups.length} post)`,
            )}
          </button>

          <button
            type="button"
            disabled={activeIndices.length === 0}
            onClick={() => setShowExportModal(true)}
            className="inline-flex min-h-[44px] items-center gap-1.5 rounded-xl bg-amber-600 px-3.5 text-[11px] font-semibold text-white transition hover:bg-amber-500 disabled:opacity-40"
          >
            <Download className="h-3.5 w-3.5" />
            {tr("Export Slides", "Ekspor Slide")}
          </button>

          {selectMode && selectedOrder.length > 0 ? (
            <button
              type="button"
              onClick={() => {
                onDeleteMultipleSlides(selectedOrder);
                setSelectedOrder([]);
              }}
              className="inline-flex min-h-[44px] items-center gap-1 rounded-xl border border-rose-500/40 bg-rose-500/15 px-3 text-[11px] font-semibold text-rose-200 hover:bg-rose-500/25"
            >
              <Trash2 className="h-3.5 w-3.5" />
              {tr(
                `Delete (${selectedOrder.length})`,
                `Hapus (${selectedOrder.length})`,
              )}
            </button>
          ) : null}
        </div>
      </div>

      {/* 3-Column Visual Thumbnail Grid */}
      <div className="grid grid-cols-2 gap-3 sm:grid-cols-3 lg:grid-cols-4">
        {panels.map((panel, idx) => {
          const isCurrent = idx === selectedIdx;
          const pickPos = selectedOrder.indexOf(idx);
          const isPicked = pickPos >= 0;
          const isOverflow = idx >= safeTarget;

          return (
            <div
              key={panel.client_uid || panel.panel_uid || idx}
              className="group relative flex flex-col items-center"
            >
              <div
                role="button"
                tabIndex={0}
                onClick={() => {
                  if (selectMode) {
                    toggleIndexSelection(idx);
                  } else {
                    onSelectSlide(idx);
                  }
                }}
                onKeyDown={(e) => {
                  if (e.key === "Enter" || e.key === " ") {
                    e.preventDefault();
                    if (selectMode) toggleIndexSelection(idx);
                    else onSelectSlide(idx);
                  }
                }}
                className={`relative flex w-full justify-center overflow-hidden rounded-2xl border bg-[#0C0E14] p-1.5 transition ${
                  isPicked
                    ? "border-amber-400 ring-2 ring-amber-400/50"
                    : isCurrent
                      ? "border-amber-500/80 ring-2 ring-amber-500/35"
                      : isOverflow
                        ? "border-amber-500/45 hover:border-amber-400"
                        : "border-white/10 hover:border-white/30"
                }`}
              >
                <div className="pointer-events-none overflow-hidden rounded-xl">
                  <ClassicSlideCanvas
                    mode={panel.mode}
                    skin={panel.skin}
                    theme={panel.theme}
                    aspectRatio={panel.aspect_ratio}
                    watermarkText={watermarkText}
                    defaultWaWallpaperUrl={defaultWaWallpaperUrl}
                    defaultEmojiStyle={defaultEmojiStyle}
                    slideNumber={idx + 1}
                    cast={cast}
                    docJson={panel.doc_json}
                    scale={0.28}
                  />
                </div>

                {/* Selection number badge OR delete button */}
                {selectMode ? (
                  <span
                    className={`absolute right-2 top-2 flex h-7 w-7 items-center justify-center rounded-full border text-xs font-bold shadow ${
                      isPicked
                        ? "border-amber-300 bg-amber-500 text-slate-950"
                        : "border-white/30 bg-black/60 text-white"
                    }`}
                  >
                    {isPicked ? pickPos + 1 : ""}
                  </span>
                ) : (
                  <div className="absolute right-2 top-2 flex items-center gap-1.5">
                    {onDuplicateSlide ? (
                      <button
                        type="button"
                        aria-label={tr(
                          `Duplicate slide ${idx + 1}`,
                          `Duplikat slide ${idx + 1}`,
                        )}
                        title={tr("Duplicate slide", "Duplikat slide")}
                        onClick={(e) => {
                          e.stopPropagation();
                          onDuplicateSlide(idx);
                        }}
                        className="flex h-8 w-8 items-center justify-center rounded-full border border-white/25 bg-slate-900/90 text-slate-100 shadow-md transition hover:bg-amber-500 hover:text-slate-950"
                      >
                        <Copy className="h-3.5 w-3.5" />
                      </button>
                    ) : null}
                    <button
                      type="button"
                      aria-label={tr(
                        `Delete slide ${idx + 1}`,
                        `Hapus slide ${idx + 1}`,
                      )}
                      title={tr("Delete slide", "Hapus slide")}
                      onClick={(e) => {
                        e.stopPropagation();
                        onDeleteSlide(idx);
                      }}
                      className="flex h-8 w-8 items-center justify-center rounded-full bg-rose-600 text-white shadow-md transition hover:bg-rose-500"
                    >
                      <X className="h-3.5 w-3.5" />
                    </button>
                  </div>
                )}

                {isOverflow ? (
                  <span className="absolute bottom-2 left-2 rounded-full bg-amber-500/90 px-2 py-0.5 text-[9.5px] font-bold text-slate-950">
                    {tr("Overflow", "Kelebihan")}
                  </span>
                ) : null}
              </div>

              <span className="mt-1.5 text-xs font-medium text-slate-200">
                {idx + 1} · {getSlideShortLabel(panel, isId)}
              </span>
              {getSlidePreviewSnippet(panel) ? (
                <span
                  title={getSlidePreviewSnippet(panel)}
                  className="mt-0.5 max-w-full truncate px-1 text-[10.5px] text-slate-400"
                >
                  {getSlidePreviewSnippet(panel)}
                </span>
              ) : null}
            </div>
          );
        })}

        {/* Add Slide Tile */}
        <button
          type="button"
          onClick={onOpenAddPicker}
          className="flex min-h-[190px] flex-col items-center justify-center gap-2 rounded-2xl border border-dashed border-white/20 bg-[#141720] p-4 text-slate-300 transition hover:border-amber-500/60 hover:bg-[#1A1E2A] hover:text-white"
        >
          <span className="flex h-11 w-11 items-center justify-center rounded-full bg-amber-500/20 text-amber-300">
            <Plus className="h-5 w-5" />
          </span>
          <span className="text-xs font-semibold">
            {tr("Add Slide", "Tambah Slide")}
          </span>
        </button>
      </div>

      {/* Platform-Targeted Export Modal (Instagram 4:5, X, TikTok 9:16 + Cancellable Progress) */}
      {showExportModal ? (
        <div
          className="fixed inset-0 z-50 flex items-end justify-center bg-black/75 p-0 md:items-center md:p-4"
          role="dialog"
          aria-modal="true"
          aria-label={tr("Export Slides", "Ekspor Slide")}
          onClick={(e) => {
            if (e.target === e.currentTarget && !isExporting) {
              setShowExportModal(false);
            }
          }}
        >
          <div className="max-h-[90vh] w-full max-w-xl overflow-y-auto rounded-t-3xl border border-white/10 bg-[#141720] p-5 text-slate-100 shadow-2xl md:rounded-3xl">
            <div className="mb-4 flex items-start justify-between gap-3">
              <div>
                <h3 className="text-base font-bold text-white">
                  {tr(
                    `Export ${activeIndices.length} Slide(s)`,
                    `Ekspor ${activeIndices.length} Slide`,
                  )}
                </h3>
                <p className="mt-0.5 text-xs text-slate-400">
                  {tr(
                    "Choose a target platform preset, copy promo text, or download with clean automatic filenames.",
                    "Pilih preset platform tujuan, salin teks promo, atau unduh dengan nama file otomatis yang rapi.",
                  )}
                </p>
              </div>
              <button
                type="button"
                disabled={isExporting}
                aria-label={tr("Close export dialog", "Tutup dialog ekspor")}
                onClick={() => setShowExportModal(false)}
                className="flex min-h-[44px] min-w-[44px] items-center justify-center rounded-xl border border-white/15 bg-[#181C26] text-slate-200 hover:bg-white/10 disabled:opacity-40"
              >
                <X className="h-4 w-4" />
              </button>
            </div>

            {/* Platform Preset Selector */}
            <div className="space-y-2">
              <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-400">
                {tr("Target Platform", "Preset Platform")}
              </span>
              <div className="grid grid-cols-1 gap-2 sm:grid-cols-3">
                {PRESET_ORDER.map((presetId) => {
                  const meta = CLASSIC_EXPORT_PRESETS[presetId];
                  const active = exportPreset === presetId;
                  return (
                    <button
                      key={presetId}
                      type="button"
                      disabled={isExporting}
                      onClick={() => setExportPreset(presetId)}
                      className={`flex min-h-[54px] flex-col items-start justify-center rounded-xl border px-3 py-2 text-left transition ${
                        active
                          ? "border-amber-500 bg-amber-600/20 text-white"
                          : "border-white/15 bg-[#181C26] text-slate-300 hover:bg-white/10"
                      }`}
                    >
                      <span className="text-xs font-bold">{meta.shortLabel}</span>
                      <span className="mt-0.5 text-[10.5px] text-slate-400">
                        {meta.width}x{meta.height}
                      </span>
                    </button>
                  );
                })}
              </div>
              <div className="rounded-xl border border-white/10 bg-[#0D0F14] px-3.5 py-2.5 text-xs text-slate-300 space-y-1">
                <p>
                  <strong className="text-amber-300">
                    {isId ? activePresetMeta.labelId : activePresetMeta.labelEn}
                  </strong>
                  : {isId ? activePresetMeta.guidanceId : activePresetMeta.guidanceEn}
                </p>
                {exportPreset === "x" ? (
                  <p className="text-[11px] text-slate-400">
                    {tr(
                      `Plan: ${platformPlan.posts.length} post(s) across ${platformPlan.threads.length} thread(s) (4 images/post, max 20/thread).`,
                      `Rencana: ${platformPlan.posts.length} post dalam ${platformPlan.threads.length} thread (4 gambar/post, maks 20/thread).`,
                    )}
                  </p>
                ) : exportPreset === "instagram" && activeIndices.length > 20 ? (
                  <p className="text-[11px] text-amber-300">
                    {tr(
                      `Selected ${activeIndices.length} slides exceeds Instagram's 20-slide carousel limit (${platformPlan.posts.length} carousels).`,
                      `${activeIndices.length} slide melebihi batas 20 slide per carousel Instagram (${platformPlan.posts.length} carousel).`,
                    )}
                  </p>
                ) : null}
                <p className="truncate text-[11px] text-slate-400">
                  {tr("Filename format:", "Format nama file:")}{" "}
                  <code className="text-slate-200">{sampleFilename}</code>
                </p>
              </div>
            </div>

            {/* 1-Click Promo Copy inside Export Modal */}
            <div className="mt-4 flex flex-wrap items-center justify-between gap-2 rounded-xl border border-white/10 bg-[#1A1E2A] px-3.5 py-3">
              <div className="min-w-0 flex-1">
                <p className="text-xs font-semibold text-white">
                  {tr("Promo Copy Toolkit", "Teks Promo Episode")}
                </p>
                <p className="truncate text-[11px] text-slate-400">
                  {promoCopyText.split("\n")[0]}
                </p>
              </div>
              <button
                type="button"
                onClick={() => void handleCopyPromoText()}
                className={`inline-flex min-h-[44px] shrink-0 items-center gap-1.5 rounded-xl border px-3 text-xs font-semibold transition ${
                  copiedPromo
                    ? "border-emerald-500/60 bg-emerald-500/20 text-emerald-200"
                    : "border-white/15 bg-[#181C26] text-white hover:bg-white/10"
                }`}
              >
                {copiedPromo ? (
                  <>
                    <Check className="h-3.5 w-3.5 text-emerald-400" />
                    {tr("Copied!", "Tersalin!")}
                  </>
                ) : (
                  <>
                    <Copy className="h-3.5 w-3.5 text-amber-400" />
                    {tr(
                      "Copy Title + Synopsis + Link",
                      "Salin Judul + Sinopsis + Tautan",
                    )}
                  </>
                )}
              </button>
            </div>

            {/* Cancellable Progress Bar */}
            {isExporting && exportProgress ? (
              <div
                role="status"
                aria-live="polite"
                className="mt-4 space-y-2 rounded-xl border border-amber-500/40 bg-amber-500/10 p-3.5"
              >
                <div className="flex items-center justify-between gap-2 text-xs">
                  <span className="font-semibold text-amber-100">
                    {exportProgress.label ||
                      tr(
                        `Generating image ${exportProgress.current} / ${exportProgress.total}...`,
                        `Membuat gambar ${exportProgress.current} / ${exportProgress.total}...`,
                      )}
                  </span>
                  {onCancelExport ? (
                    <button
                      type="button"
                      onClick={onCancelExport}
                      className="min-h-[36px] rounded-lg border border-rose-500/45 bg-rose-500/15 px-3 text-[11px] font-semibold text-rose-200 hover:bg-rose-500/25"
                    >
                      {tr("Cancel", "Batalkan")}
                    </button>
                  ) : null}
                </div>
                <div className="h-2 w-full overflow-hidden rounded-full bg-black/40">
                  <div
                    style={{ width: `${exportPct}%` }}
                    className="h-full rounded-full bg-amber-500 transition-all duration-200"
                  />
                </div>
              </div>
            ) : null}

            {/* Export Action Buttons */}
            <div className="mt-4 flex flex-wrap items-center justify-end gap-2 border-t border-white/10 pt-4">
              <button
                type="button"
                disabled={isExporting || activeIndices.length === 0}
                onClick={() =>
                  void onExportSelected(activeIndices, "pdf", exportPreset)
                }
                className="inline-flex min-h-[44px] items-center gap-1.5 rounded-xl border border-white/15 bg-[#181C26] px-4 text-xs font-semibold text-slate-100 hover:bg-white/10 disabled:opacity-40"
              >
                <FileDown className="h-3.5 w-3.5" />
                {tr("Download PDF", "Unduh PDF")}
              </button>
              <button
                type="button"
                disabled={isExporting || activeIndices.length === 0}
                onClick={() =>
                  void onExportSelected(
                    activeIndices,
                    activeIndices.length === 1 ? "png" : "zip",
                    exportPreset,
                  )
                }
                className="inline-flex min-h-[44px] items-center gap-1.5 rounded-xl bg-amber-600 px-4 text-xs font-semibold text-white hover:bg-amber-500 disabled:opacity-40"
              >
                <Download className="h-3.5 w-3.5" />
                {activeIndices.length === 1
                  ? tr("Download PNG", "Unduh PNG")
                  : tr("Download ZIP", "Unduh ZIP")}
              </button>
            </div>
          </div>
        </div>
      ) : null}

      {/* Share to X Modal (Auto-Grouped Per 4 Images) */}
      {showShareXModal ? (
        <div
          className="fixed inset-0 z-50 flex items-end justify-center bg-black/70 p-0 md:items-center md:p-4"
          role="dialog"
          aria-modal="true"
          aria-label={tr("Share to X", "Bagikan ke X")}
          onClick={(e) => {
            if (e.target === e.currentTarget) setShowShareXModal(false);
          }}
        >
          <div className="max-h-[88vh] w-full max-w-2xl overflow-y-auto rounded-t-3xl border border-white/10 bg-[#141720] p-5 text-slate-100 shadow-2xl md:rounded-3xl">
            <div className="mb-4 flex items-center justify-between gap-3">
              <div>
                <h3 className="text-base font-bold text-white">
                  {tr(
                    `Share to X (${activeIndices.length} slides · ${xPostGroups.length} posts)`,
                    `Bagikan ke X (${activeIndices.length} slide · ${xPostGroups.length} postingan)`,
                  )}
                </h3>
                <p className="text-xs text-slate-400">
                  {tr(
                    "Automatically grouped into 4 images per post so they are ready to paste into an X thread.",
                    "Otomatis dibagi per 4 gambar agar siap ditempel berurutan di thread X.",
                  )}
                </p>
              </div>
              <button
                type="button"
                aria-label={tr("Close", "Tutup")}
                onClick={() => setShowShareXModal(false)}
                className="flex min-h-[44px] min-w-[44px] items-center justify-center rounded-xl border border-white/15 bg-[#181C26] text-slate-200 hover:bg-white/10"
              >
                <X className="h-4 w-4" />
              </button>
            </div>

            <div className="space-y-4">
              {xPostGroups.map((group, gIdx) => (
                <div
                  key={gIdx}
                  className="rounded-2xl border border-white/10 bg-[#1A1E2A] p-3.5"
                >
                  <div className="mb-2.5 flex items-center justify-between">
                    <span className="text-xs font-bold text-amber-300">
                      {tr(
                        `Post ${gIdx + 1} / ${xPostGroups.length} (${group.length} images)`,
                        `Postingan ${gIdx + 1} / ${xPostGroups.length} (${group.length} gambar)`,
                      )}
                    </span>
                    <a
                      href={`https://x.com/intent/tweet?text=${encodeURIComponent(
                        `Part ${gIdx + 1}/${xPostGroups.length} #AUAltVerse`,
                      )}`}
                      target="_blank"
                      rel="noreferrer"
                      className="inline-flex min-h-[36px] items-center gap-1 rounded-lg border border-amber-500/40 bg-amber-500/15 px-3 text-[11px] font-semibold text-amber-200 hover:bg-amber-500/25"
                    >
                      {tr("Open X", "Buka X")}{" "}
                      <ExternalLink className="h-3 w-3" />
                    </a>
                  </div>

                  <div className="grid grid-cols-2 gap-2.5 sm:grid-cols-4">
                    {group.map((slideIdx) => {
                      const p = panels[slideIdx];
                      if (!p) return null;
                      const isCopied = copiedIdx === slideIdx;
                      return (
                        <div
                          key={slideIdx}
                          className="flex flex-col items-center gap-1.5 rounded-xl border border-white/10 bg-[#0D0F14] p-2"
                        >
                          <div className="pointer-events-none overflow-hidden rounded-lg">
                            <ClassicSlideCanvas
                              mode={p.mode}
                              skin={p.skin}
                              theme={p.theme}
                              aspectRatio={p.aspect_ratio}
                              watermarkText={watermarkText}
                              defaultWaWallpaperUrl={defaultWaWallpaperUrl}
                              defaultEmojiStyle={defaultEmojiStyle}
                              slideNumber={slideIdx + 1}
                              cast={cast}
                              docJson={p.doc_json}
                              scale={0.18}
                            />
                          </div>
                          <span className="text-[11px] text-slate-300">
                            Slide {slideIdx + 1}
                          </span>
                          <button
                            type="button"
                            onClick={() => void handleCopyOne(slideIdx)}
                            className={`inline-flex min-h-[36px] w-full items-center justify-center gap-1 rounded-lg px-2 text-[11px] font-semibold transition ${
                              isCopied
                                ? "bg-emerald-500 text-slate-950"
                                : "bg-white/10 text-white hover:bg-white/20"
                            }`}
                          >
                            {isCopied ? (
                              <>
                                <Check className="h-3 w-3" />{" "}
                                {tr("Copied", "Tersalin")}
                              </>
                            ) : (
                              <>
                                <Copy className="h-3 w-3" />{" "}
                                {tr("Copy", "Salin")}
                              </>
                            )}
                          </button>
                        </div>
                      );
                    })}
                  </div>
                </div>
              ))}
            </div>
          </div>
        </div>
      ) : null}
    </div>
  );
};
