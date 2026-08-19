"use client";

import React, { useEffect, useMemo, useState } from "react";
import {
  BookOpen,
  Check,
  CheckCircle2,
  Globe,
  Loader2,
  RefreshCw,
  Upload,
  Users,
  X,
} from "lucide-react";
import { resolveMediaUrl } from "@/lib/api-client";
import { useLanguageStore } from "@/lib/language-store";
import { useThemeStore } from "@/lib/theme-store";
import type { ClassicCastMember } from "@/lib/classic-studio-logic";
import { mergeModernCharactersFromImport } from "@/lib/fase3-logic";
import {
  importClassicCharacters,
  importModernCharacters,
  listCastSources,
  listUniverseCharacters,
  upsertUniverseCharacter,
  type CastSourceSeriesSummary,
  type UniverseSummary,
} from "@/lib/universe-api";

export interface UnifiedCastImportModalProps {
  open: boolean;
  onClose: () => void;
  mode: "classic" | "modern";
  themeVariant: "obsidian" | "editorial";
  seriesId: number;
  currentClassicCharacters?: ClassicCastMember[];
  currentModernCharacters?: Record<string, any>[];
  onImportedClassic?: (
    characters: ClassicCastMember[],
    summary: { importedCount: number; skippedCount: number },
  ) => void;
  onImportedModern?: (
    characters: Record<string, any>[],
    summary: { importedCount: number; skippedCount: number },
  ) => void;
}

type SelectedSource =
  | { type: "universe"; id: number; name: string; count: number }
  | { type: "series"; id: number; name: string; count: number; auType: string };

export const UnifiedCastImportModal: React.FC<UnifiedCastImportModalProps> = ({
  open,
  onClose,
  mode,
  themeVariant,
  seriesId,
  currentClassicCharacters = [],
  currentModernCharacters = [],
  onImportedClassic,
  onImportedModern,
}) => {
  const locale = useLanguageStore((s) => s.locale);
  const tr = (enText: string, idText: string) => (locale === "id" ? idText : enText);
  const tokens = useThemeStore((s) => s.tokens);
  const isObsidian = themeVariant === "obsidian";

  const [tab, setTab] = useState<"import" | "push">("import");
  const [loadingSources, setLoadingSources] = useState(false);
  const [sourcesError, setSourcesError] = useState("");
  const [universes, setUniverses] = useState<UniverseSummary[]>([]);
  const [seriesSources, setSeriesSources] = useState<CastSourceSeriesSummary[]>([]);

  const [selectedSource, setSelectedSource] = useState<SelectedSource | null>(null);
  const [previewChars, setPreviewChars] = useState<ClassicCastMember[]>([]);
  const [loadingPreview, setLoadingPreview] = useState(false);
  const [previewError, setPreviewError] = useState("");
  const [selectedKeys, setSelectedKeys] = useState<string[]>([]);

  const [importing, setImporting] = useState(false);
  const [importError, setImportError] = useState("");
  const [importFeedback, setImportFeedback] = useState("");

  // Push to Universe state
  const [targetUniverseId, setTargetUniverseId] = useState<number>(0);
  const [pushSelectedKeys, setPushSelectedKeys] = useState<string[]>([]);
  const [pushing, setPushing] = useState(false);
  const [pushError, setPushError] = useState("");
  const [pushFeedback, setPushFeedback] = useState("");

  const currentLocalCast = useMemo(() => {
    if (mode === "classic") {
      return currentClassicCharacters.map((c) => ({
        char_key: c.char_key,
        display_name: c.display_name,
        full_name: c.full_name || "",
        handle: c.handle || "",
        avatar_url: c.avatar_url || "",
        avatar_color: c.avatar_color || "#D97706",
        role_color: c.role_color || c.avatar_color || "#D97706",
        role_tag: c.role_tag || "",
        verified_tier: c.verified_tier || "none",
        is_protagonist: Boolean(c.is_protagonist),
        gender: c.gender || "unspecified",
        default_theme: c.default_theme || "auto",
        contact_aliases: c.contact_aliases || {},
      }));
    }
    return currentModernCharacters
      .filter((c) => c && typeof c === "object" && c.role !== "group")
      .map((c, idx) => {
        const key = String(c.id || c.char_key || `c_mod_${idx + 1}`).trim();
        const name = String(c.name || c.display_name || "Tokoh").trim() || "Tokoh";
        return {
          char_key: key,
          display_name: name,
          full_name: String(c.contact_name || c.full_name || ""),
          handle: String(c.handle || "").replace(/^@/, ""),
          avatar_url: String(c.avatar || c.avatar_url || ""),
          avatar_color: String(c.color || c.avatar_color || "#D97706"),
          role_color: String(c.color || c.avatar_color || "#D97706"),
          role_tag: typeof c.role === "string" ? c.role : "",
          verified_tier: "none" as const,
          is_protagonist: c.role === "owner" || Boolean(c.is_owner),
          gender: "unspecified" as const,
          default_theme: "auto" as const,
          contact_aliases:
            c.contact_aliases && typeof c.contact_aliases === "object"
              ? c.contact_aliases
              : {},
        };
      });
  }, [mode, currentClassicCharacters, currentModernCharacters]);

  const loadSources = async () => {
    setLoadingSources(true);
    setSourcesError("");
    const res = await listCastSources();
    if (res.success && res.data) {
      const nextUniverses = Array.isArray(res.data.universes) ? res.data.universes : [];
      const nextSeries = Array.isArray(res.data.series)
        ? res.data.series.filter((item) => Number(item.id) !== Number(seriesId))
        : [];
      setUniverses(nextUniverses);
      setSeriesSources(nextSeries);
      if (nextUniverses.length > 0) {
        setTargetUniverseId((prev) =>
          prev > 0 && nextUniverses.some((u) => u.id === prev) ? prev : nextUniverses[0].id,
        );
      } else {
        setTargetUniverseId(0);
      }
    } else {
      setSourcesError(
        res.message ||
          tr("Failed to load character sources.", "Gagal memuat sumber tokoh."),
      );
    }
    setLoadingSources(false);
  };

  useEffect(() => {
    if (!open) return;
    setImportError("");
    setImportFeedback("");
    setPushError("");
    setPushFeedback("");
    setSelectedSource(null);
    setPreviewChars([]);
    setSelectedKeys([]);
    setPushSelectedKeys(currentLocalCast.map((c) => c.char_key));
    void loadSources();
  }, [open, seriesId]);

  useEffect(() => {
    if (!open) return;
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === "Escape") onClose();
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [open, onClose]);

  const handleSelectSource = async (src: SelectedSource) => {
    setSelectedSource(src);
    setImportError("");
    setImportFeedback("");
    setPreviewError("");
    setPreviewChars([]);
    setSelectedKeys([]);

    if (src.type === "universe") {
      setLoadingPreview(true);
      const res = await listUniverseCharacters(src.id);
      if (res.success) {
        setPreviewChars(res.characters);
        setSelectedKeys(res.characters.map((c) => c.char_key));
      } else {
        setPreviewError(
          res.message ||
            tr(
              "Could not load universe character preview.",
              "Gagal memuat daftar tokoh Universe.",
            ),
        );
      }
      setLoadingPreview(false);
    }
  };

  const toggleSelectedKey = (charKey: string) => {
    setSelectedKeys((prev) =>
      prev.includes(charKey) ? prev.filter((k) => k !== charKey) : [...prev, charKey],
    );
  };

  const togglePushKey = (charKey: string) => {
    setPushSelectedKeys((prev) =>
      prev.includes(charKey) ? prev.filter((k) => k !== charKey) : [...prev, charKey],
    );
  };

  const handleRunImport = async () => {
    if (!selectedSource || !seriesId || importing) return;
    setImporting(true);
    setImportError("");
    setImportFeedback("");
    try {
      const charKeysPayload =
        selectedSource.type === "universe" && previewChars.length > 0
          ? selectedKeys
          : undefined;
      if (
        selectedSource.type === "universe" &&
        previewChars.length > 0 &&
        (!charKeysPayload || charKeysPayload.length === 0)
      ) {
        setImportError(
          tr("Select at least 1 character to import.", "Pilih minimal 1 tokoh untuk diimpor."),
        );
        return;
      }

      if (mode === "classic") {
        const res = await importClassicCharacters(seriesId, {
          source_type: selectedSource.type,
          source_id: selectedSource.id,
          ...(charKeysPayload ? { char_keys: charKeysPayload } : {}),
        });
        if (!res.success || !res.data) {
          setImportError(
            res.message || tr("Failed to import characters.", "Gagal mengimpor tokoh."),
          );
          return;
        }
        onImportedClassic?.(res.data.characters, {
          importedCount: res.data.imported_count,
          skippedCount: res.data.skipped_count,
        });
        setImportFeedback(
          tr(
            `${res.data.imported_count} character(s) added, ${res.data.skipped_count} already existed and skipped.`,
            `${res.data.imported_count} tokoh ditambahkan, ${res.data.skipped_count} sudah ada dilewati.`,
          ),
        );
      } else {
        const res = await importModernCharacters(seriesId, {
          source_type: selectedSource.type,
          source_id: selectedSource.id,
          existing_characters: currentModernCharacters,
          ...(charKeysPayload ? { char_keys: charKeysPayload } : {}),
        });
        if (!res.success || !res.data) {
          setImportError(
            res.message || tr("Failed to import characters.", "Gagal mengimpor tokoh."),
          );
          return;
        }
        const merged = mergeModernCharactersFromImport(
          currentModernCharacters,
          Array.isArray(res.data.characters) ? res.data.characters : [],
        );
        onImportedModern?.(merged, {
          importedCount: Number(res.data.imported_count || 0),
          skippedCount: Number(res.data.skipped_count || 0),
        });
        setImportFeedback(
          tr(
            `${res.data.imported_count} character(s) added, ${res.data.skipped_count} already existed and skipped.`,
            `${res.data.imported_count} tokoh ditambahkan, ${res.data.skipped_count} sudah ada dilewati.`,
          ),
        );
      }
    } finally {
      setImporting(false);
    }
  };

  const handlePushToUniverse = async () => {
    if (!targetUniverseId || pushSelectedKeys.length === 0 || pushing) return;
    setPushing(true);
    setPushError("");
    setPushFeedback("");
    try {
      const toPush = currentLocalCast.filter((c) => pushSelectedKeys.includes(c.char_key));
      let savedCount = 0;
      for (let i = 0; i < toPush.length; i++) {
        const res = await upsertUniverseCharacter(targetUniverseId, toPush[i], i);
        if (!res.success) {
          setPushError(
            res.message ||
              tr(
                "Some characters could not be saved to the Universe.",
                "Sebagian tokoh gagal disimpan ke Universe.",
              ),
          );
          break;
        }
        savedCount++;
      }
      if (savedCount > 0) {
        setPushFeedback(
          tr(
            `${savedCount} character(s) saved to the Universe cast library.`,
            `${savedCount} tokoh berhasil disimpan ke pustaka tokoh Universe.`,
          ),
        );
        await loadSources();
      }
    } finally {
      setPushing(false);
    }
  };

  if (!open) return null;

  const surfaceStyle: React.CSSProperties = isObsidian
    ? {
        backgroundColor: "#141720",
        borderColor: "rgba(255,255,255,0.12)",
        color: "#F8FAFC",
      }
    : {
        backgroundColor: tokens.surface,
        borderColor: tokens.border,
        color: tokens.textPrimary,
      };

  const cardStyle: React.CSSProperties = isObsidian
    ? {
        backgroundColor: "#1A1E2A",
        borderColor: "rgba(255,255,255,0.10)",
      }
    : {
        backgroundColor: tokens.surfaceAlt,
        borderColor: tokens.border,
      };

  const inputStyle: React.CSSProperties = isObsidian
    ? {
        backgroundColor: "#0D0F14",
        borderColor: "rgba(255,255,255,0.15)",
        color: "#FFFFFF",
      }
    : {
        backgroundColor: tokens.background,
        borderColor: tokens.border,
        color: tokens.textPrimary,
      };

  const mutedColor = isObsidian ? "#94A3B8" : tokens.textSecondary;
  const accentBg = isObsidian ? "#D97706" : tokens.accent;

  const hasAnyImportSource =
    universes.some((u) => u.character_count > 0) ||
    seriesSources.some((s) => s.character_count > 0);

  return (
    <div
      role="dialog"
      aria-modal="true"
      aria-label={tr("Import Characters from Universe or Series", "Ambil Tokoh dari Universe atau Seri Lain")}
      className="fixed inset-0 z-50 flex items-center justify-center bg-black/75 p-4 overflow-y-auto"
      onClick={(e) => {
        if (e.target === e.currentTarget) onClose();
      }}
    >
      <div
        style={surfaceStyle}
        className="w-full max-w-2xl rounded-2xl border p-5 sm:p-6 shadow-2xl space-y-4 my-6 max-h-[90vh] overflow-y-auto"
      >
        {/* Header */}
        <div className="flex items-start justify-between gap-3">
          <div className="space-y-1">
            <h2 className="text-base sm:text-lg font-extrabold flex items-center gap-2">
              <Users className="w-5 h-5 shrink-0" style={{ color: accentBg }} />
              <span>
                {tr("Unified Cast Library", "Pustaka Tokoh Lintas Seri")}
              </span>
            </h2>
            <p className="text-xs leading-relaxed" style={{ color: mutedColor }}>
              {tr(
                "Reuse characters from a Universe or another series without overwriting or deleting existing characters.",
                "Gunakan ulang tokoh dari Universe atau seri lain secara aman tanpa menimpa atau menghapus tokoh yang sudah ada.",
              )}
            </p>
          </div>
          <button
            type="button"
            onClick={onClose}
            aria-label={tr("Close", "Tutup")}
            className="inline-flex min-h-[44px] min-w-[44px] items-center justify-center rounded-xl border transition hover:opacity-80 cursor-pointer"
            style={cardStyle}
          >
            <X className="w-4 h-4" />
          </button>
        </div>

        {/* Mode Switcher */}
        <div className="flex flex-wrap gap-2">
          <button
            type="button"
            onClick={() => setTab("import")}
            style={
              tab === "import"
                ? { backgroundColor: accentBg, color: "#FFFFFF", borderColor: accentBg }
                : cardStyle
            }
            className="inline-flex min-h-[44px] items-center gap-1.5 rounded-xl border px-3.5 text-xs font-bold cursor-pointer"
          >
            <Users className="w-3.5 h-3.5" />
            <span>{tr("Import into This Series", "Ambil ke Seri Ini")}</span>
          </button>
          <button
            type="button"
            onClick={() => setTab("push")}
            style={
              tab === "push"
                ? { backgroundColor: accentBg, color: "#FFFFFF", borderColor: accentBg }
                : cardStyle
            }
            className="inline-flex min-h-[44px] items-center gap-1.5 rounded-xl border px-3.5 text-xs font-bold cursor-pointer"
          >
            <Upload className="w-3.5 h-3.5" />
            <span>{tr("Save Cast to Universe", "Simpan Tokoh ke Universe")}</span>
          </button>
        </div>

        {loadingSources ? (
          <div className="space-y-2.5 py-4">
            {Array.from({ length: 3 }).map((_, idx) => (
              <div
                key={idx}
                style={cardStyle}
                className="h-14 rounded-xl border animate-pulse"
              />
            ))}
          </div>
        ) : sourcesError ? (
          <div
            role="alert"
            style={cardStyle}
            className="rounded-xl border p-4 flex flex-wrap items-center justify-between gap-3 text-xs"
          >
            <span>{sourcesError}</span>
            <button
              type="button"
              onClick={() => void loadSources()}
              style={{ backgroundColor: accentBg, color: "#FFFFFF" }}
              className="inline-flex min-h-[44px] items-center gap-1.5 rounded-xl px-4 text-xs font-bold cursor-pointer"
            >
              <RefreshCw className="w-3.5 h-3.5" />
              {tr("Retry", "Coba Lagi")}
            </button>
          </div>
        ) : tab === "import" ? (
          <div className="space-y-4">
            {!hasAnyImportSource && universes.length === 0 && seriesSources.length === 0 ? (
              <div
                style={cardStyle}
                className="rounded-xl border border-dashed p-6 text-center space-y-2"
              >
                <p className="text-xs font-semibold">
                  {tr(
                    "No other Universe or series cast available yet.",
                    "Belum ada Universe atau seri lain yang memiliki tokoh.",
                  )}
                </p>
                <p className="text-xs" style={{ color: mutedColor }}>
                  {tr(
                    "Create a Universe on the Series page or save characters from this series to a Universe first.",
                    "Buat Universe di halaman Daftar Seri atau simpan tokoh dari seri ini ke Universe terlebih dahulu.",
                  )}
                </p>
              </div>
            ) : (
              <>
                {/* Universes */}
                {universes.length > 0 && (
                  <div className="space-y-2">
                    <h3 className="text-xs font-bold uppercase tracking-wide" style={{ color: mutedColor }}>
                      {tr("Your Universes", "Universe Milikmu")}
                    </h3>
                    <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5">
                      {universes.map((u) => {
                        const active =
                          selectedSource?.type === "universe" && selectedSource.id === u.id;
                        return (
                          <button
                            key={`u-${u.id}`}
                            type="button"
                            disabled={u.character_count === 0}
                            onClick={() =>
                              void handleSelectSource({
                                type: "universe",
                                id: u.id,
                                name: u.name,
                                count: u.character_count,
                              })
                            }
                            style={{
                              ...cardStyle,
                              borderColor: active ? accentBg : cardStyle.borderColor,
                            }}
                            className="min-h-[44px] rounded-xl border p-3 text-left flex items-center justify-between gap-2 transition hover:opacity-90 disabled:opacity-45 cursor-pointer"
                          >
                            <div className="min-w-0">
                              <p className="text-xs font-bold truncate flex items-center gap-1.5">
                                <Globe className="w-3.5 h-3.5 shrink-0" style={{ color: accentBg }} />
                                <span className="truncate">{u.name}</span>
                              </p>
                              <p className="text-[11px] tabular-nums" style={{ color: mutedColor }}>
                                {u.character_count} {tr("characters", "tokoh")}
                              </p>
                            </div>
                            {active && <Check className="w-4 h-4 shrink-0" style={{ color: accentBg }} />}
                          </button>
                        );
                      })}
                    </div>
                  </div>
                )}

                {/* Other Series */}
                {seriesSources.length > 0 && (
                  <div className="space-y-2">
                    <h3 className="text-xs font-bold uppercase tracking-wide" style={{ color: mutedColor }}>
                      {tr("Other Series", "Seri Lain Milikmu")}
                    </h3>
                    <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5">
                      {seriesSources.map((sr) => {
                        const active =
                          selectedSource?.type === "series" && selectedSource.id === sr.id;
                        return (
                          <button
                            key={`s-${sr.id}`}
                            type="button"
                            disabled={sr.character_count === 0}
                            onClick={() =>
                              void handleSelectSource({
                                type: "series",
                                id: sr.id,
                                name: sr.title,
                                count: sr.character_count,
                                auType: sr.au_type,
                              })
                            }
                            style={{
                              ...cardStyle,
                              borderColor: active ? accentBg : cardStyle.borderColor,
                            }}
                            className="min-h-[44px] rounded-xl border p-3 text-left flex items-center justify-between gap-2 transition hover:opacity-90 disabled:opacity-45 cursor-pointer"
                          >
                            <div className="min-w-0">
                              <p className="text-xs font-bold truncate flex items-center gap-1.5">
                                <BookOpen className="w-3.5 h-3.5 shrink-0" style={{ color: accentBg }} />
                                <span className="truncate">{sr.title}</span>
                              </p>
                              <p className="text-[11px] tabular-nums" style={{ color: mutedColor }}>
                                {sr.au_type === "modern" ? "AU Modern" : "AU Classic"} ·{" "}
                                {sr.character_count} {tr("characters", "tokoh")}
                              </p>
                            </div>
                            {active && <Check className="w-4 h-4 shrink-0" style={{ color: accentBg }} />}
                          </button>
                        );
                      })}
                    </div>
                  </div>
                )}

                {/* Preview Box for Selected Source */}
                {selectedSource && (
                  <div style={cardStyle} className="rounded-xl border p-3.5 space-y-3">
                    <div className="flex flex-wrap items-center justify-between gap-2">
                      <p className="text-xs font-bold">
                        {tr("Selected source:", "Sumber terpilih:")} {selectedSource.name}
                      </p>
                      {selectedSource.type === "universe" && previewChars.length > 0 && (
                        <button
                          type="button"
                          onClick={() =>
                            setSelectedKeys(
                              selectedKeys.length === previewChars.length
                                ? []
                                : previewChars.map((c) => c.char_key),
                            )
                          }
                          className="text-[11px] font-bold underline cursor-pointer"
                          style={{ color: accentBg }}
                        >
                          {selectedKeys.length === previewChars.length
                            ? tr("Deselect all", "Batal pilih semua")
                            : tr("Select all", "Pilih semua")}
                        </button>
                      )}
                    </div>

                    {selectedSource.type === "universe" ? (
                      loadingPreview ? (
                        <div className="flex items-center gap-2 text-xs" style={{ color: mutedColor }}>
                          <Loader2 className="w-4 h-4 animate-spin" />
                          <span>{tr("Loading characters...", "Memuat daftar tokoh...")}</span>
                        </div>
                      ) : previewError ? (
                        <p role="alert" className="text-xs text-rose-400">
                          {previewError}
                        </p>
                      ) : previewChars.length === 0 ? (
                        <p className="text-xs" style={{ color: mutedColor }}>
                          {tr("No characters in this Universe yet.", "Belum ada tokoh di Universe ini.")}
                        </p>
                      ) : (
                        <div className="flex flex-wrap gap-2">
                          {previewChars.map((ch) => {
                            const checked = selectedKeys.includes(ch.char_key);
                            return (
                              <button
                                key={ch.char_key}
                                type="button"
                                onClick={() => toggleSelectedKey(ch.char_key)}
                                style={{
                                  backgroundColor: checked
                                    ? isObsidian
                                      ? "rgba(217,119,6,0.2)"
                                      : tokens.background
                                    : inputStyle.backgroundColor,
                                  borderColor: checked ? accentBg : inputStyle.borderColor,
                                }}
                                className="inline-flex min-h-[40px] items-center gap-2 rounded-full border px-3 py-1 text-xs font-semibold cursor-pointer"
                              >
                                <span
                                  style={{ backgroundColor: ch.avatar_color || "#D97706" }}
                                  className="flex h-5 w-5 items-center justify-center overflow-hidden rounded-full text-[10px] font-bold text-white shrink-0"
                                >
                                  {ch.avatar_url ? (
                                    <img
                                      src={resolveMediaUrl(ch.avatar_url)}
                                      alt={ch.display_name}
                                      className="h-full w-full object-cover"
                                    />
                                  ) : (
                                    ch.display_name.slice(0, 1).toUpperCase()
                                  )}
                                </span>
                                <span>{ch.display_name}</span>
                                {checked && (
                                  <Check className="w-3.5 h-3.5" style={{ color: accentBg }} />
                                )}
                              </button>
                            );
                          })}
                        </div>
                      )
                    ) : (
                      <p className="text-xs" style={{ color: mutedColor }}>
                        {tr(
                          `All ${selectedSource.count} character(s) from "${selectedSource.name}" will be imported. Existing characters with matching IDs are kept safely.`,
                          `Seluruh ${selectedSource.count} tokoh dari "${selectedSource.name}" akan diimpor. Tokoh yang sudah ada di seri ini tetap aman dan tidak ditimpa.`,
                        )}
                      </p>
                    )}
                  </div>
                )}

                {importError && (
                  <p role="alert" className="rounded-xl border border-rose-500/40 bg-rose-500/10 px-3 py-2 text-xs text-rose-400">
                    {importError}
                  </p>
                )}

                {importFeedback && (
                  <div
                    role="status"
                    className="flex items-center gap-2 rounded-xl border border-emerald-500/40 bg-emerald-500/10 px-3 py-2.5 text-xs font-semibold text-emerald-500"
                  >
                    <CheckCircle2 className="w-4 h-4 shrink-0" />
                    <span>{importFeedback}</span>
                  </div>
                )}

                <div className="flex flex-wrap justify-end gap-2 pt-2">
                  <button
                    type="button"
                    onClick={onClose}
                    style={cardStyle}
                    className="min-h-[44px] rounded-xl border px-4 text-xs font-bold cursor-pointer"
                  >
                    {tr("Close", "Tutup")}
                  </button>
                  <button
                    type="button"
                    disabled={!selectedSource || importing || loadingPreview}
                    onClick={() => void handleRunImport()}
                    style={{ backgroundColor: accentBg, color: "#FFFFFF" }}
                    className="inline-flex min-h-[44px] items-center gap-2 rounded-xl px-4 text-xs font-bold disabled:opacity-45 cursor-pointer"
                  >
                    {importing ? (
                      <Loader2 className="w-4 h-4 animate-spin" />
                    ) : (
                      <Users className="w-4 h-4" />
                    )}
                    <span>
                      {importing
                        ? tr("Importing...", "Mengimpor...")
                        : tr(
                            "Import Characters (Non-Destructive)",
                            "Impor Tokoh (Aman / Tanpa Hapus)",
                          )}
                    </span>
                  </button>
                </div>
              </>
            )}
          </div>
        ) : (
          /* Push current series characters into a Universe */
          <div className="space-y-4">
            {universes.length === 0 ? (
              <div
                style={cardStyle}
                className="rounded-xl border border-dashed p-5 text-xs leading-relaxed"
              >
                {tr(
                  "You do not have a Universe yet. Create one first in the Author Series page.",
                  "Kamu belum memiliki Universe. Buat Universe terlebih dahulu di halaman Daftar Seri Author.",
                )}
              </div>
            ) : currentLocalCast.length === 0 ? (
              <div
                style={cardStyle}
                className="rounded-xl border border-dashed p-5 text-xs leading-relaxed"
              >
                {tr(
                  "Add at least 1 character in this series before saving to a Universe.",
                  "Tambahkan minimal 1 tokoh di seri ini sebelum menyimpan ke Universe.",
                )}
              </div>
            ) : (
              <>
                <div className="space-y-1.5">
                  <label className="block text-xs font-bold">
                    {tr("Target Universe", "Universe Tujuan")}
                  </label>
                  <select
                    value={targetUniverseId}
                    onChange={(e) => setTargetUniverseId(Number(e.target.value))}
                    style={inputStyle}
                    className="min-h-[44px] w-full rounded-xl border px-3 text-xs font-semibold outline-none"
                  >
                    {universes.map((u) => (
                      <option key={u.id} value={u.id}>
                        {u.name} ({u.character_count} {tr("cast", "tokoh")})
                      </option>
                    ))}
                  </select>
                </div>

                <div className="space-y-2">
                  <div className="flex items-center justify-between gap-2">
                    <span className="text-xs font-bold">
                      {tr("Select characters to save", "Pilih tokoh untuk disimpan")}
                    </span>
                    <button
                      type="button"
                      onClick={() =>
                        setPushSelectedKeys(
                          pushSelectedKeys.length === currentLocalCast.length
                            ? []
                            : currentLocalCast.map((c) => c.char_key),
                        )
                      }
                      className="text-[11px] font-bold underline cursor-pointer"
                      style={{ color: accentBg }}
                    >
                      {pushSelectedKeys.length === currentLocalCast.length
                        ? tr("Deselect all", "Batal pilih semua")
                        : tr("Select all", "Pilih semua")}
                    </button>
                  </div>
                  <div className="flex flex-wrap gap-2">
                    {currentLocalCast.map((ch) => {
                      const checked = pushSelectedKeys.includes(ch.char_key);
                      return (
                        <button
                          key={ch.char_key}
                          type="button"
                          onClick={() => togglePushKey(ch.char_key)}
                          style={{
                            backgroundColor: checked
                              ? isObsidian
                                ? "rgba(217,119,6,0.2)"
                                : tokens.background
                              : inputStyle.backgroundColor,
                            borderColor: checked ? accentBg : inputStyle.borderColor,
                          }}
                          className="inline-flex min-h-[40px] items-center gap-2 rounded-full border px-3 py-1 text-xs font-semibold cursor-pointer"
                        >
                          <span
                            style={{ backgroundColor: ch.avatar_color || "#D97706" }}
                            className="flex h-5 w-5 items-center justify-center overflow-hidden rounded-full text-[10px] font-bold text-white shrink-0"
                          >
                            {ch.avatar_url ? (
                              <img
                                src={resolveMediaUrl(ch.avatar_url)}
                                alt={ch.display_name}
                                className="h-full w-full object-cover"
                              />
                            ) : (
                              ch.display_name.slice(0, 1).toUpperCase()
                            )}
                          </span>
                          <span>{ch.display_name}</span>
                          {checked && (
                            <Check className="w-3.5 h-3.5" style={{ color: accentBg }} />
                          )}
                        </button>
                      );
                    })}
                  </div>
                </div>

                {pushError && (
                  <p role="alert" className="rounded-xl border border-rose-500/40 bg-rose-500/10 px-3 py-2 text-xs text-rose-400">
                    {pushError}
                  </p>
                )}

                {pushFeedback && (
                  <div
                    role="status"
                    className="flex items-center gap-2 rounded-xl border border-emerald-500/40 bg-emerald-500/10 px-3 py-2.5 text-xs font-semibold text-emerald-500"
                  >
                    <CheckCircle2 className="w-4 h-4 shrink-0" />
                    <span>{pushFeedback}</span>
                  </div>
                )}

                <div className="flex flex-wrap justify-end gap-2 pt-2">
                  <button
                    type="button"
                    onClick={onClose}
                    style={cardStyle}
                    className="min-h-[44px] rounded-xl border px-4 text-xs font-bold cursor-pointer"
                  >
                    {tr("Close", "Tutup")}
                  </button>
                  <button
                    type="button"
                    disabled={!targetUniverseId || pushSelectedKeys.length === 0 || pushing}
                    onClick={() => void handlePushToUniverse()}
                    style={{ backgroundColor: accentBg, color: "#FFFFFF" }}
                    className="inline-flex min-h-[44px] items-center gap-2 rounded-xl px-4 text-xs font-bold disabled:opacity-45 cursor-pointer"
                  >
                    {pushing ? (
                      <Loader2 className="w-4 h-4 animate-spin" />
                    ) : (
                      <Upload className="w-4 h-4" />
                    )}
                    <span>
                      {pushing
                        ? tr("Saving...", "Menyimpan...")
                        : tr("Save to Universe", "Simpan ke Universe")}
                    </span>
                  </button>
                </div>
              </>
            )}
          </div>
        )}
      </div>
    </div>
  );
};
