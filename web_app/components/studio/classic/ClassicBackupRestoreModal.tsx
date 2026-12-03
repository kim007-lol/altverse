"use client";

import React, { useEffect, useState } from "react";
import {
  CheckCircle2,
  Download,
  FileJson,
  Loader2,
  Upload,
  X,
} from "lucide-react";
import { useLanguageStore } from "@/lib/language-store";
import {
  validateAndParseClassicBackupJson,
  type ClassicBackupPreviewSummary,
} from "@/lib/fase3-logic";
import {
  fetchClassicEpisodeBackup,
  restoreClassicEpisodeBackup,
  triggerClassicBackupDownload,
  type ClassicRestoreResultData,
} from "@/lib/classic-studio-api";
import type { ClassicAspectRatio } from "@/lib/classic-render-engine";

export interface ClassicBackupRestoreModalProps {
  open: boolean;
  onClose: () => void;
  episodeId: number;
  aspectRatio: ClassicAspectRatio;
  currentPanelCount: number;
  onBeforeRestore?: () => void;
  onRestored: (result: ClassicRestoreResultData) => void;
}

export const ClassicBackupRestoreModal: React.FC<ClassicBackupRestoreModalProps> = ({
  open,
  onClose,
  episodeId,
  aspectRatio,
  currentPanelCount,
  onBeforeRestore,
  onRestored,
}) => {
  const locale = useLanguageStore((s) => s.locale);
  const isId = locale === "id";
  const tr = (enText: string, idText: string) => (isId ? idText : enText);

  const [exporting, setExporting] = useState(false);
  const [exportNotice, setExportNotice] = useState("");
  const [exportError, setExportError] = useState("");

  const [selectedFileName, setSelectedFileName] = useState("");
  const [parsedBackup, setParsedBackup] = useState<Record<string, any> | null>(null);
  const [previewSummary, setPreviewSummary] =
    useState<ClassicBackupPreviewSummary | null>(null);
  const [parseError, setParseError] = useState("");

  const [restoreMode, setRestoreMode] = useState<"append" | "replace">("append");
  const [confirmReplace, setConfirmReplace] = useState(false);
  const [restoring, setRestoring] = useState(false);
  const [restoreError, setRestoreError] = useState("");
  const [restoreSuccess, setRestoreSuccess] = useState("");

  useEffect(() => {
    if (!open) return;
    setExportNotice("");
    setExportError("");
    setSelectedFileName("");
    setParsedBackup(null);
    setPreviewSummary(null);
    setParseError("");
    setRestoreMode("append");
    setConfirmReplace(false);
    setRestoreError("");
    setRestoreSuccess("");
  }, [open]);

  useEffect(() => {
    if (!open) return;
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === "Escape" && !restoring && !exporting) {
        onClose();
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [open, restoring, exporting, onClose]);

  const handleDownloadBackup = async () => {
    if (!episodeId || exporting) return;
    setExporting(true);
    setExportError("");
    setExportNotice("");
    try {
      const res = await fetchClassicEpisodeBackup(episodeId);
      if (!res.success || !res.data?.backup) {
        setExportError(
          res.message ||
            tr("Failed to download episode backup.", "Gagal mengunduh cadangan episode."),
        );
        return;
      }
      const filename = res.data.filename || `episode-${episodeId}.altverse.json`;
      triggerClassicBackupDownload(filename, res.data.backup);
      setExportNotice(
        tr(
          `Backup downloaded: ${filename}`,
          `Cadangan diunduh: ${filename}`,
        ),
      );
    } finally {
      setExporting(false);
    }
  };

  const handlePickFile = async (file?: File) => {
    setParseError("");
    setRestoreError("");
    setRestoreSuccess("");
    setParsedBackup(null);
    setPreviewSummary(null);
    setConfirmReplace(false);
    if (!file) {
      setSelectedFileName("");
      return;
    }
    setSelectedFileName(file.name);
    try {
      const text = await file.text();
      const validated = validateAndParseClassicBackupJson(text, file.size);
      if (!validated.ok) {
        setParseError(isId ? validated.messageId : validated.messageEn);
        return;
      }
      setParsedBackup(validated.backup);
      setPreviewSummary(validated.summary);
    } catch {
      setParseError(
        tr(
          "Could not read the selected file.",
          "Gagal membaca file yang dipilih.",
        ),
      );
    }
  };

  const handleConfirmRestore = async () => {
    if (!parsedBackup || !episodeId || restoring) return;
    if (restoreMode === "replace" && !confirmReplace) return;
    setRestoring(true);
    setRestoreError("");
    setRestoreSuccess("");
    try {
      onBeforeRestore?.();
      const res = await restoreClassicEpisodeBackup(
        episodeId,
        parsedBackup,
        restoreMode,
        aspectRatio,
      );
      if (!res.success || !res.data) {
        setRestoreError(
          res.message ||
            tr("Failed to restore episode backup.", "Gagal memulihkan cadangan episode."),
        );
        return;
      }
      onRestored(res.data);
      setRestoreSuccess(
        tr(
          `Restored ${res.data.restored_panels_count} slide(s) and ${res.data.restored_characters_count} character(s) (${res.data.mode}).`,
          `Berhasil memulihkan ${res.data.restored_panels_count} slide dan ${res.data.restored_characters_count} tokoh (mode: ${
            res.data.mode === "replace" ? "Ganti Seluruh Slide" : "Tambahkan ke Akhir"
          }).`,
        ),
      );
    } finally {
      setRestoring(false);
    }
  };

  if (!open) return null;

  const canSubmitRestore =
    Boolean(parsedBackup) &&
    !restoring &&
    (restoreMode === "append" || confirmReplace);

  return (
    <div
      role="dialog"
      aria-modal="true"
      aria-label={tr("Backup & Restore JSON", "Cadangkan & Pulihkan JSON")}
      className="fixed inset-0 z-50 flex items-center justify-center bg-black/75 p-4 overflow-y-auto"
      onClick={(e) => {
        if (e.target === e.currentTarget && !restoring && !exporting) onClose();
      }}
    >
      <div className="w-full max-w-xl rounded-2xl border border-white/15 bg-[#141720] p-5 sm:p-6 text-slate-100 shadow-2xl space-y-5 my-6 max-h-[90vh] overflow-y-auto">
        {/* Header */}
        <div className="flex items-start justify-between gap-3">
          <div className="space-y-1">
            <h2 className="text-base sm:text-lg font-extrabold text-white flex items-center gap-2">
              <FileJson className="h-5 w-5 text-amber-400 shrink-0" />
              <span>
                {tr("Backup & Restore JSON", "Cadangkan & Pulihkan JSON")}
              </span>
            </h2>
            <p className="text-xs text-slate-400 leading-relaxed">
              {tr(
                "Save a complete portable backup (.altverse.json) or restore slides and cast safely.",
                "Simpan salinan lengkap episode (.altverse.json) atau pulihkan slide dan tokoh secara aman.",
              )}
            </p>
          </div>
          <button
            type="button"
            disabled={restoring || exporting}
            onClick={onClose}
            aria-label={tr("Close", "Tutup")}
            className="inline-flex min-h-[44px] min-w-[44px] items-center justify-center rounded-xl border border-white/15 bg-[#1A1E2A] text-slate-300 hover:bg-white/10 disabled:opacity-45 cursor-pointer"
          >
            <X className="h-4 w-4" />
          </button>
        </div>

        {/* Section 1: Export Backup */}
        <section className="rounded-xl border border-white/10 bg-[#1A1E2A] p-4 space-y-3">
          <div className="flex flex-wrap items-center justify-between gap-3">
            <div>
              <h3 className="text-xs font-bold text-white">
                {tr("Download Backup (.altverse.json)", "Cadangkan (.altverse.json)")}
              </h3>
              <p className="mt-0.5 text-[11px] text-slate-400">
                {tr(
                  "Includes all saved slides, cast profiles, aspect ratio, and classic settings.",
                  "Mencakup seluruh slide tersimpan, profil tokoh, rasio kanvas, dan pengaturan Classic.",
                )}
              </p>
            </div>
            <button
              type="button"
              disabled={exporting}
              onClick={() => void handleDownloadBackup()}
              className="inline-flex min-h-[44px] items-center gap-2 rounded-xl bg-amber-600 px-4 text-xs font-semibold text-white hover:bg-amber-500 disabled:opacity-45 cursor-pointer"
            >
              {exporting ? (
                <Loader2 className="h-4 w-4 animate-spin" />
              ) : (
                <Download className="h-4 w-4" />
              )}
              <span>
                {exporting
                  ? tr("Exporting...", "Mengunduh...")
                  : tr("Download .altverse.json", "Unduh .altverse.json")}
              </span>
            </button>
          </div>
          {exportError ? (
            <p role="alert" className="text-xs text-rose-400">
              {exportError}
            </p>
          ) : null}
          {exportNotice ? (
            <p role="status" className="flex items-center gap-1.5 text-xs text-emerald-300">
              <CheckCircle2 className="h-4 w-4 shrink-0 text-emerald-400" />
              <span>{exportNotice}</span>
            </p>
          ) : null}
        </section>

        {/* Section 2: Restore Backup */}
        <section className="rounded-xl border border-white/10 bg-[#1A1E2A] p-4 space-y-4">
          <div>
            <h3 className="text-xs font-bold text-white">
              {tr("Restore from JSON (.altverse.json)", "Pulihkan dari JSON (.altverse.json)")}
            </h3>
            <p className="mt-0.5 text-[11px] text-slate-400">
              {tr(
                "Maximum file size 5 MB. Preview slide and cast counts before confirming.",
                "Ukuran file maksimal 5 MB. Pratinjau jumlah slide dan tokoh ditampilkan sebelum konfirmasi.",
              )}
            </p>
          </div>

          <label className="flex min-h-[44px] cursor-pointer items-center justify-between gap-3 rounded-xl border border-dashed border-white/20 bg-[#0D0F14] px-4 py-3 hover:border-amber-500/60">
            <span className="inline-flex items-center gap-2 text-xs font-semibold text-slate-200 truncate">
              <Upload className="h-4 w-4 text-amber-400 shrink-0" />
              <span className="truncate">
                {selectedFileName ||
                  tr("Choose .altverse.json or .json file", "Pilih file .altverse.json atau .json")}
              </span>
            </span>
            <span className="rounded-lg border border-white/15 bg-[#1A1E2A] px-2.5 py-1 text-[11px] font-semibold text-slate-300 shrink-0">
              {tr("Browse", "Pilih File")}
            </span>
            <input
              type="file"
              accept=".json,.altverse.json,application/json"
              className="hidden"
              onChange={(e) => {
                const f = e.target.files?.[0];
                e.target.value = "";
                void handlePickFile(f);
              }}
            />
          </label>

          {parseError ? (
            <p
              role="alert"
              className="rounded-xl border border-rose-500/40 bg-rose-500/10 px-3 py-2 text-xs text-rose-300"
            >
              {parseError}
            </p>
          ) : null}

          {previewSummary ? (
            <div className="space-y-3 rounded-xl border border-amber-500/30 bg-[#0D0F14] p-3.5">
              <div className="flex flex-wrap items-center justify-between gap-2">
                <p className="text-xs font-bold text-white">
                  {previewSummary.episodeTitle || tr("Untitled Episode", "Episode Tanpa Judul")}
                </p>
                <span className="rounded-md border border-amber-500/35 bg-amber-500/10 px-2 py-0.5 text-[10px] font-bold text-amber-200">
                  v{previewSummary.backupVersion} · {previewSummary.aspectRatio}
                </span>
              </div>
              <div className="grid grid-cols-2 gap-2 text-xs">
                <div className="rounded-lg border border-white/10 bg-[#141720] px-3 py-2">
                  <span className="block text-[10px] text-slate-400">
                    {tr("Slides in backup", "Jumlah slide")}
                  </span>
                  <strong className="text-sm tabular-nums text-white">
                    {previewSummary.panelCount}
                  </strong>
                </div>
                <div className="rounded-lg border border-white/10 bg-[#141720] px-3 py-2">
                  <span className="block text-[10px] text-slate-400">
                    {tr("Characters in backup", "Jumlah tokoh")}
                  </span>
                  <strong className="text-sm tabular-nums text-white">
                    {previewSummary.characterCount}
                  </strong>
                </div>
              </div>
              {previewSummary.seriesTitle ? (
                <p className="text-[11px] text-slate-400">
                  {tr("Series:", "Seri:")} {previewSummary.seriesTitle}
                </p>
              ) : null}

              {/* Explicit 2-Mode Radio Selector */}
              <fieldset className="space-y-2 pt-1">
                <legend className="text-xs font-bold text-slate-200 mb-1.5">
                  {tr("Restore mode", "Mode pemulihan")}
                </legend>

                <label
                  className={`flex min-h-[44px] cursor-pointer items-start gap-2.5 rounded-xl border p-3 transition ${
                    restoreMode === "append"
                      ? "border-amber-500/60 bg-amber-500/10"
                      : "border-white/10 bg-[#141720]"
                  }`}
                >
                  <input
                    type="radio"
                    name="classic-restore-mode"
                    value="append"
                    checked={restoreMode === "append"}
                    onChange={() => {
                      setRestoreMode("append");
                      setConfirmReplace(false);
                    }}
                    className="mt-1 accent-amber-500"
                  />
                  <div>
                    <span className="block text-xs font-bold text-white">
                      {tr(
                        "Append to End of Slides (Safe, Default)",
                        "Tambahkan ke Akhir Slide (Aman, Default)",
                      )}
                    </span>
                    <span className="block text-[11px] text-slate-400 mt-0.5">
                      {tr(
                        `Keeps your existing ${currentPanelCount} slide(s) and appends backup slides after them.`,
                        `Mempertahankan ${currentPanelCount} slide saat ini dan menambahkan slide cadangan di belakangnya.`,
                      )}
                    </span>
                  </div>
                </label>

                <label
                  className={`flex min-h-[44px] cursor-pointer items-start gap-2.5 rounded-xl border p-3 transition ${
                    restoreMode === "replace"
                      ? "border-rose-500/60 bg-rose-500/10"
                      : "border-white/10 bg-[#141720]"
                  }`}
                >
                  <input
                    type="radio"
                    name="classic-restore-mode"
                    value="replace"
                    checked={restoreMode === "replace"}
                    onChange={() => setRestoreMode("replace")}
                    className="mt-1 accent-rose-500"
                  />
                  <div>
                    <span className="block text-xs font-bold text-rose-200">
                      {tr("Replace All Draft Slides", "Ganti Seluruh Slide Draf")}
                    </span>
                    <span className="block text-[11px] text-slate-300 mt-0.5">
                      {tr(
                        "Atomically replaces all slides in this episode with the backup file.",
                        "Mengganti seluruh slide di episode ini secara atomik dengan isi file cadangan.",
                      )}
                    </span>
                  </div>
                </label>
              </fieldset>

              {restoreMode === "replace" ? (
                <label className="flex min-h-[44px] cursor-pointer items-start gap-2.5 rounded-xl border border-rose-500/45 bg-rose-500/15 p-3 text-xs text-rose-200">
                  <input
                    type="checkbox"
                    checked={confirmReplace}
                    onChange={(e) => setConfirmReplace(e.target.checked)}
                    className="mt-0.5 h-4 w-4 accent-rose-500"
                  />
                  <span>
                    {tr(
                      `I understand that all ${currentPanelCount} current slide(s) in this episode will be replaced with ${previewSummary.panelCount} slide(s) from the backup.`,
                      `Saya paham seluruh ${currentPanelCount} slide saat ini di episode ini akan diganti dengan ${previewSummary.panelCount} slide dari file cadangan.`,
                    )}
                  </span>
                </label>
              ) : null}
            </div>
          ) : null}

          {restoreError ? (
            <p
              role="alert"
              className="rounded-xl border border-rose-500/40 bg-rose-500/10 px-3 py-2 text-xs text-rose-300"
            >
              {restoreError}
            </p>
          ) : null}

          {restoreSuccess ? (
            <div
              role="status"
              className="flex items-center gap-2 rounded-xl border border-emerald-500/40 bg-emerald-500/10 px-3 py-2.5 text-xs font-semibold text-emerald-300"
            >
              <CheckCircle2 className="h-4 w-4 shrink-0 text-emerald-400" />
              <span>{restoreSuccess}</span>
            </div>
          ) : null}

          <div className="flex flex-wrap justify-end gap-2 pt-1">
            <button
              type="button"
              disabled={restoring}
              onClick={onClose}
              className="min-h-[44px] rounded-xl border border-white/15 bg-[#141720] px-4 text-xs font-semibold text-slate-200 hover:bg-white/10 cursor-pointer"
            >
              {tr("Close", "Tutup")}
            </button>
            <button
              type="button"
              disabled={!canSubmitRestore}
              onClick={() => void handleConfirmRestore()}
              className={`inline-flex min-h-[44px] items-center gap-2 rounded-xl px-4 text-xs font-semibold text-white disabled:opacity-45 cursor-pointer ${
                restoreMode === "replace"
                  ? "bg-rose-600 hover:bg-rose-500"
                  : "bg-amber-600 hover:bg-amber-500"
              }`}
            >
              {restoring ? (
                <Loader2 className="h-4 w-4 animate-spin" />
              ) : (
                <Upload className="h-4 w-4" />
              )}
              <span>
                {restoring
                  ? tr("Restoring...", "Memulihkan...")
                  : restoreMode === "replace"
                    ? tr("Confirm Replace Slides", "Konfirmasi Ganti Slide")
                    : tr("Restore & Append Slides", "Pulihkan & Tambahkan Slide")}
              </span>
            </button>
          </div>
        </section>
      </div>
    </div>
  );
};
