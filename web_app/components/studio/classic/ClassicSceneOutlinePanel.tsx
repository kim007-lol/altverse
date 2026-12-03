"use client";

import React, { useState } from "react";
import {
  ArrowDown,
  ArrowUp,
  CheckCircle2,
  ChevronDown,
  ChevronUp,
  FileText,
  ListChecks,
  Plus,
  Trash2,
} from "lucide-react";
import { useLanguageStore } from "@/lib/language-store";
import { makeClassicUid, type ClassicCastMember } from "@/lib/classic-studio-logic";
import {
  CLASSIC_OUTLINE_MAX_ITEMS,
  CLASSIC_OUTLINE_SKIN_OPTIONS,
  buildScriptSkeletonFromOutline,
  computeOutlineProgress,
  type ClassicOutlineItem,
} from "@/lib/fase3-logic";

export interface ClassicSceneOutlinePanelProps {
  items: ClassicOutlineItem[];
  cast: ClassicCastMember[];
  saving?: boolean;
  onChange: (nextItems: ClassicOutlineItem[]) => void;
  onGenerateSkeleton: (skeletonText: string) => void;
  onDiscussWithAI?: () => void;
}

export const ClassicSceneOutlinePanel: React.FC<ClassicSceneOutlinePanelProps> = ({
  items,
  cast,
  saving = false,
  onChange,
  onGenerateSkeleton,
  onDiscussWithAI,
}) => {
  const locale = useLanguageStore((s) => s.locale);
  const isId = locale === "id";
  const tr = (enText: string, idText: string) => (isId ? idText : enText);

  const [collapsed, setCollapsed] = useState(false);
  const progress = computeOutlineProgress(items);

  const handleAddItem = () => {
    if (items.length >= CLASSIC_OUTLINE_MAX_ITEMS) return;
    const next: ClassicOutlineItem = {
      id: makeClassicUid("out"),
      title: "",
      summary: "",
      target_skin: "whatsapp",
      done: false,
    };
    onChange([...items, next]);
    if (collapsed) setCollapsed(false);
  };

  const handleUpdateItem = (id: string, patch: Partial<ClassicOutlineItem>) => {
    onChange(items.map((item) => (item.id === id ? { ...item, ...patch } : item)));
  };

  const handleDeleteItem = (id: string) => {
    onChange(items.filter((item) => item.id !== id));
  };

  const handleMoveItem = (index: number, delta: -1 | 1) => {
    const target = index + delta;
    if (target < 0 || target >= items.length) return;
    const next = [...items];
    const [moved] = next.splice(index, 1);
    next.splice(target, 0, moved);
    onChange(next);
  };

  const handleTurnIntoSkeleton = () => {
    const skeleton = buildScriptSkeletonFromOutline(
      items,
      cast,
      isId ? "id" : "en",
    );
    if (!skeleton) return;
    onGenerateSkeleton(skeleton);
  };

  const hasContent = items.some(
    (item) => item.title.trim().length > 0 || item.summary.trim().length > 0,
  );

  return (
    <section
      aria-label={tr("Scene Outline", "Outline Adegan")}
      className="rounded-2xl border border-white/10 bg-[#141720] p-4 sm:p-5 space-y-3"
    >
      <div className="flex flex-wrap items-center justify-between gap-2">
        <button
          type="button"
          onClick={() => setCollapsed((v) => !v)}
          className="inline-flex min-h-[44px] items-center gap-2 text-left cursor-pointer"
          aria-expanded={!collapsed}
        >
          <ListChecks className="h-4 w-4 shrink-0 text-amber-400" />
          <span className="text-sm sm:text-base font-bold text-white">
            {tr("Scene Outline", "Outline Adegan")}
          </span>
          <span className="rounded-lg border border-amber-500/35 bg-amber-500/10 px-2.5 py-0.5 text-[11px] font-semibold tabular-nums text-amber-200">
            {tr(
              `${progress.done}/${progress.total} scenes done`,
              `${progress.done}/${progress.total} adegan selesai`,
            )}
          </span>
          {saving ? (
            <span className="text-[11px] text-slate-400">
              {tr("Saving...", "Menyimpan...")}
            </span>
          ) : null}
          {collapsed ? (
            <ChevronDown className="h-4 w-4 text-slate-400" />
          ) : (
            <ChevronUp className="h-4 w-4 text-slate-400" />
          )}
        </button>

        <div className="flex flex-wrap items-center gap-2">
          {onDiscussWithAI ? (
            <button
              type="button"
              onClick={onDiscussWithAI}
              className="inline-flex min-h-[44px] items-center gap-1.5 rounded-xl border border-white/15 bg-[#1A1E2A] px-3 text-xs font-semibold text-slate-200 hover:bg-white/10 cursor-pointer"
            >
              <span>{tr("Discuss with AI Partner", "Diskusikan di Teman AI")}</span>
            </button>
          ) : null}
          <button
            type="button"
            onClick={handleAddItem}
            disabled={items.length >= CLASSIC_OUTLINE_MAX_ITEMS}
            className="inline-flex min-h-[44px] items-center gap-1.5 rounded-xl border border-amber-500/40 bg-amber-500/15 px-3 text-xs font-semibold text-amber-200 hover:bg-amber-500/25 disabled:opacity-45 cursor-pointer"
          >
            <Plus className="h-3.5 w-3.5" />
            <span>
              {tr("Add Scene", "Tambah Adegan")} ({items.length}/{CLASSIC_OUTLINE_MAX_ITEMS})
            </span>
          </button>
        </div>
      </div>

      {!collapsed && (
        <div className="space-y-3 pt-1">
          {items.length === 0 ? (
            <div className="rounded-xl border border-dashed border-white/15 bg-[#0D0F14] p-4 flex flex-col sm:flex-row sm:items-center justify-between gap-3">
              <p className="text-xs text-slate-400 leading-relaxed">
                {tr(
                  "Plan your episode scenes before writing. Each outline beat can be turned directly into a Quick Script skeleton.",
                  "Susun urutan adegan episode sebelum menulis. Setiap poin outline bisa langsung dijadikan kerangka Tulis Cepat.",
                )}
              </p>
              <button
                type="button"
                onClick={handleAddItem}
                className="inline-flex min-h-[44px] shrink-0 items-center justify-center gap-1.5 rounded-xl bg-amber-600 px-3.5 text-xs font-semibold text-white hover:bg-amber-500 cursor-pointer"
              >
                <Plus className="h-3.5 w-3.5" />
                <span>{tr("Add First Scene", "Tambah Adegan Pertama")}</span>
              </button>
            </div>
          ) : (
            <div className="space-y-2.5">
              {items.map((item, idx) => (
                <div
                  key={item.id}
                  className={`rounded-xl border p-3 space-y-2.5 transition ${
                    item.done
                      ? "border-emerald-500/30 bg-[#1A1E2A]/75"
                      : "border-white/10 bg-[#1A1E2A]"
                  }`}
                >
                  <div className="flex flex-wrap items-center gap-2">
                    <button
                      type="button"
                      onClick={() => handleUpdateItem(item.id, { done: !item.done })}
                      aria-label={
                        item.done
                          ? tr("Mark scene not done", "Tandai belum selesai")
                          : tr("Mark scene done", "Tandai selesai")
                      }
                      aria-pressed={item.done}
                      className={`inline-flex min-h-[44px] min-w-[44px] items-center justify-center rounded-xl border transition cursor-pointer ${
                        item.done
                          ? "border-emerald-500/50 bg-emerald-500/15 text-emerald-300"
                          : "border-white/15 bg-[#0D0F14] text-slate-400 hover:text-white"
                      }`}
                    >
                      <CheckCircle2 className="h-4 w-4" />
                    </button>

                    <span className="text-[11px] font-bold tabular-nums text-slate-400 w-5 text-center">
                      {idx + 1}.
                    </span>

                    <input
                      type="text"
                      value={item.title}
                      maxLength={140}
                      onChange={(e) =>
                        handleUpdateItem(item.id, { title: e.target.value })
                      }
                      placeholder={tr(
                        `Scene ${idx + 1} title (e.g. Rain at campus lobby)`,
                        `Judul adegan ${idx + 1} (mis. Hujan di lobi kampus)`,
                      )}
                      className={`min-h-[44px] min-w-[160px] flex-1 rounded-xl border border-white/15 bg-[#0D0F14] px-3 text-base sm:text-xs outline-none focus:border-amber-500 ${
                        item.done ? "line-through text-slate-400" : "text-white"
                      }`}
                    />

                    <select
                      aria-label={tr("Target slide skin", "Format slide tujuan")}
                      value={item.target_skin}
                      onChange={(e) =>
                        handleUpdateItem(item.id, { target_skin: e.target.value })
                      }
                      className="min-h-[44px] rounded-xl border border-white/15 bg-[#0D0F14] px-2.5 text-base sm:text-xs text-slate-200 outline-none focus:border-amber-500"
                    >
                      {CLASSIC_OUTLINE_SKIN_OPTIONS.map((opt) => (
                        <option key={opt.id} value={opt.id}>
                          {isId ? opt.labelId : opt.labelEn}
                        </option>
                      ))}
                    </select>

                    <div className="flex items-center gap-1">
                      <button
                        type="button"
                        disabled={idx === 0}
                        onClick={() => handleMoveItem(idx, -1)}
                        aria-label={tr("Move scene up", "Geser adegan ke atas")}
                        className="inline-flex min-h-[44px] min-w-[44px] items-center justify-center rounded-xl border border-white/10 bg-[#0D0F14] text-slate-300 hover:bg-white/10 disabled:opacity-35 cursor-pointer"
                      >
                        <ArrowUp className="h-3.5 w-3.5" />
                      </button>
                      <button
                        type="button"
                        disabled={idx === items.length - 1}
                        onClick={() => handleMoveItem(idx, 1)}
                        aria-label={tr("Move scene down", "Geser adegan ke bawah")}
                        className="inline-flex min-h-[44px] min-w-[44px] items-center justify-center rounded-xl border border-white/10 bg-[#0D0F14] text-slate-300 hover:bg-white/10 disabled:opacity-35 cursor-pointer"
                      >
                        <ArrowDown className="h-3.5 w-3.5" />
                      </button>
                      <button
                        type="button"
                        onClick={() => handleDeleteItem(item.id)}
                        aria-label={tr("Delete scene", "Hapus adegan")}
                        className="inline-flex min-h-[44px] min-w-[44px] items-center justify-center rounded-xl border border-rose-500/25 bg-rose-500/10 text-rose-300 hover:bg-rose-500/20 cursor-pointer"
                      >
                        <Trash2 className="h-3.5 w-3.5" />
                      </button>
                    </div>
                  </div>

                  <textarea
                    rows={2}
                    maxLength={600}
                    value={item.summary}
                    onChange={(e) =>
                      handleUpdateItem(item.id, { summary: e.target.value })
                    }
                    placeholder={tr(
                      "Short scene summary, conflict, or key dialogue beat...",
                      "Ringkasan adegan, konflik, atau poin dialog penting...",
                    )}
                    className="w-full rounded-xl border border-white/10 bg-[#0D0F14] px-3 py-2 text-base sm:text-xs text-slate-200 outline-none focus:border-amber-500"
                  />
                </div>
              ))}
            </div>
          )}

          {items.length > 0 && (
            <div className="flex flex-wrap items-center justify-between gap-2 border-t border-white/10 pt-3">
              <p className="text-[11px] text-slate-400">
                {tr(
                  "Outline is saved automatically to this episode's settings.",
                  "Outline tersimpan otomatis ke pengaturan episode ini.",
                )}
              </p>
              <button
                type="button"
                disabled={!hasContent}
                onClick={handleTurnIntoSkeleton}
                className="inline-flex min-h-[44px] items-center gap-2 rounded-xl bg-amber-600 px-4 text-xs font-semibold text-white hover:bg-amber-500 disabled:opacity-45 cursor-pointer"
              >
                <FileText className="h-3.5 w-3.5" />
                <span>
                  {tr("Turn into Script Skeleton", "Jadikan Kerangka Naskah")}
                </span>
              </button>
            </div>
          )}
        </div>
      )}
    </section>
  );
};
