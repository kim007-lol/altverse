"use client";

import React from "react";
import { Plus, Trash2 } from "lucide-react";
import {
  CLASSIC_SEARCH_LIMITS,
  extractGoogleSearchDoc,
  type ClassicGoogleSearchTab,
} from "@/lib/classic-search-logic";
import {
  makeClassicUid,
  type ClassicPanelDocJson,
  type ClassicPanelRecord,
} from "@/lib/classic-studio-logic";
import { useLanguageStore } from "@/lib/language-store";

export interface ClassicSearchInspectorProps {
  panel: ClassicPanelRecord;
  onPatchDoc: (patch: Partial<ClassicPanelDocJson>) => void;
}

export const ClassicSearchInspector: React.FC<ClassicSearchInspectorProps> = ({
  panel,
  onPatchDoc,
}) => {
  const locale = useLanguageStore((s) => s.locale);
  const isId = locale === "id";
  const tr = (enText: string, idText: string) => (isId ? idText : enText);
  const d = extractGoogleSearchDoc(panel.doc_json);

  const tabs: Array<{ id: ClassicGoogleSearchTab; label: string }> = [
    { id: "all", label: tr("All", "Semua") },
    { id: "images", label: tr("Images", "Gambar") },
    { id: "news", label: tr("News", "Berita") },
    { id: "videos", label: tr("Videos", "Video") },
  ];

  return (
    <div className="space-y-4 rounded-2xl border border-white/10 bg-[#141720] p-4 text-xs text-slate-200">
      {/* Search Query */}
      <div className="space-y-1.5">
        <label className="block font-semibold text-slate-200">
          {tr("Search Query", "Kata Kunci Pencarian")}
        </label>
        <input
          type="text"
          value={d.query}
          onChange={(e) => onPatchDoc({ query: e.target.value })}
          placeholder={tr("Type Google search query...", "Ketik kata kunci Google...")}
          className="min-h-[44px] w-full rounded-xl border border-white/15 bg-[#0D0F14] px-3 text-xs text-white outline-none focus:border-amber-500"
        />
      </div>

      {/* Active Tab */}
      <div className="space-y-1.5">
        <span className="block text-[11px] font-medium text-slate-400">
          {tr("Active Search Tab", "Tab Pencarian Aktif")}
        </span>
        <div className="grid grid-cols-4 gap-1 rounded-xl border border-white/10 bg-[#0D0F14] p-1">
          {tabs.map((tab) => (
            <button
              key={tab.id}
              type="button"
              onClick={() => onPatchDoc({ activeTab: tab.id })}
              className={`min-h-[40px] rounded-lg px-2 text-[11px] font-semibold transition ${
                d.activeTab === tab.id
                  ? "bg-amber-600 text-white"
                  : "text-slate-300 hover:bg-white/5 hover:text-white"
              }`}
            >
              {tab.label}
            </button>
          ))}
        </div>
      </div>

      {/* Autocomplete Toggle */}
      <label className="flex min-h-[44px] items-center justify-between rounded-xl border border-white/10 bg-[#1A1E2A] px-3">
        <span className="font-medium text-slate-200">
          {tr("Show autocomplete suggestions", "Tampilkan saran autocomplete")}
        </span>
        <input
          type="checkbox"
          checked={d.showSuggestions}
          onChange={(e) => onPatchDoc({ showSuggestions: e.target.checked })}
          className="h-4 w-4 accent-amber-500"
        />
      </label>

      {/* Autocomplete Suggestions List */}
      {d.showSuggestions ? (
        <div className="space-y-2 rounded-xl border border-white/10 bg-[#0D0F14] p-3">
          <div className="flex items-center justify-between gap-2">
            <span className="font-semibold text-slate-200">
              {tr("Suggestions", "Saran Pencarian")} ({d.suggestions.length}/
              {CLASSIC_SEARCH_LIMITS.maxSuggestions})
            </span>
            {d.suggestions.length < CLASSIC_SEARCH_LIMITS.maxSuggestions ? (
              <button
                type="button"
                onClick={() =>
                  onPatchDoc({
                    suggestions: [
                      ...d.suggestions,
                      d.query ? `${d.query} ...` : "saran pencarian baru",
                    ],
                  })
                }
                className="inline-flex min-h-[36px] items-center gap-1 rounded-lg bg-amber-600 px-2.5 text-[11px] font-semibold text-white hover:bg-amber-500"
              >
                <Plus className="h-3.5 w-3.5" /> {tr("Add", "Tambah")}
              </button>
            ) : null}
          </div>
          {d.suggestions.map((sug, idx) => (
            <div key={idx} className="flex items-center gap-1.5">
              <input
                type="text"
                value={sug}
                onChange={(e) => {
                  const next = [...d.suggestions];
                  next[idx] = e.target.value;
                  onPatchDoc({ suggestions: next });
                }}
                className="min-h-[40px] flex-1 rounded-lg border border-white/15 bg-[#141720] px-2.5 text-xs text-white outline-none focus:border-amber-500"
              />
              <button
                type="button"
                aria-label={tr("Delete suggestion", "Hapus saran")}
                onClick={() =>
                  onPatchDoc({
                    suggestions: d.suggestions.filter((_, i) => i !== idx),
                  })
                }
                className="inline-flex h-10 w-10 items-center justify-center rounded-lg border border-rose-500/30 bg-rose-500/10 text-rose-300 hover:bg-rose-500/20"
              >
                <Trash2 className="h-3.5 w-3.5" />
              </button>
            </div>
          ))}
        </div>
      ) : null}

      {/* Search Results List */}
      <div className="space-y-2.5">
        <div className="flex items-center justify-between gap-2">
          <span className="font-semibold text-slate-200">
            {tr("Search Results", "Hasil Pencarian")} ({d.searchResults.length}/
            {CLASSIC_SEARCH_LIMITS.maxSearchResults})
          </span>
          {d.searchResults.length < CLASSIC_SEARCH_LIMITS.maxSearchResults ? (
            <button
              type="button"
              onClick={() =>
                onPatchDoc({
                  searchResults: [
                    ...d.searchResults,
                    {
                      id: makeClassicUid("sr"),
                      siteName: "Portal Fiksi",
                      displayUrl: "portalfiksi.id > berita",
                      title: "Artikel terkait pencarian ini",
                      snippet: "Ringkasan singkat isi halaman yang muncul di hasil pencarian.",
                      dateText: "Hari ini",
                    },
                  ],
                })
              }
              className="inline-flex min-h-[36px] items-center gap-1 rounded-lg bg-amber-600 px-2.5 text-[11px] font-semibold text-white hover:bg-amber-500"
            >
              <Plus className="h-3.5 w-3.5" /> {tr("Result", "Hasil")}
            </button>
          ) : null}
        </div>

        {d.searchResults.map((res, idx) => (
          <div
            key={res.id}
            className="space-y-2 rounded-xl border border-white/10 bg-[#1A1E2A] p-3"
          >
            <div className="flex items-center justify-between gap-2">
              <span className="text-[11px] font-semibold text-amber-300">
                #{idx + 1}
              </span>
              <button
                type="button"
                aria-label={tr("Delete result", "Hapus hasil")}
                onClick={() =>
                  onPatchDoc({
                    searchResults: d.searchResults.filter((_, i) => i !== idx),
                  })
                }
                className="inline-flex h-8 w-8 items-center justify-center rounded-lg text-rose-400 hover:bg-rose-500/15"
              >
                <Trash2 className="h-3.5 w-3.5" />
              </button>
            </div>
            <div className="grid grid-cols-2 gap-1.5">
              <input
                type="text"
                value={res.siteName}
                onChange={(e) => {
                  const next = [...d.searchResults];
                  next[idx] = { ...res, siteName: e.target.value };
                  onPatchDoc({ searchResults: next });
                }}
                placeholder={tr("Site name", "Nama situs")}
                className="min-h-[40px] rounded-lg border border-white/15 bg-[#0D0F14] px-2.5 text-xs text-white"
              />
              <input
                type="text"
                value={res.displayUrl}
                onChange={(e) => {
                  const next = [...d.searchResults];
                  next[idx] = { ...res, displayUrl: e.target.value };
                  onPatchDoc({ searchResults: next });
                }}
                placeholder="domain.id > artikel"
                className="min-h-[40px] rounded-lg border border-white/15 bg-[#0D0F14] px-2.5 text-xs text-white"
              />
            </div>
            <input
              type="text"
              value={res.title}
              onChange={(e) => {
                const next = [...d.searchResults];
                next[idx] = { ...res, title: e.target.value };
                onPatchDoc({ searchResults: next });
              }}
              placeholder={tr("Result title", "Judul hasil")}
              className="min-h-[40px] w-full rounded-lg border border-white/15 bg-[#0D0F14] px-2.5 text-xs text-white"
            />
            <textarea
              rows={2}
              value={res.snippet}
              onChange={(e) => {
                const next = [...d.searchResults];
                next[idx] = { ...res, snippet: e.target.value };
                onPatchDoc({ searchResults: next });
              }}
              placeholder={tr("Snippet text...", "Teks cuplikan...")}
              className="w-full rounded-lg border border-white/15 bg-[#0D0F14] px-2.5 py-1.5 text-xs text-white"
            />
          </div>
        ))}
      </div>
    </div>
  );
};
