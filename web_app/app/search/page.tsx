"use client";

import React, { useEffect, useState } from "react";
import Link from "next/link";
import {
  Search as SearchIcon,
  History,
  Trash2,
  Sparkles,
  SlidersHorizontal,
  User,
} from "lucide-react";
import { AppShell } from "@/components/layout/app-shell";
import { SeriesCard } from "@/components/shared/series-card";
import {
  apiDelete,
  apiGet,
  applyMediaFallbackOnError,
  getCached,
  resolveMediaUrl,
} from "@/lib/api-client";
import { useAuthStore } from "@/lib/auth-store";
import { useThemeStore } from "@/lib/theme-store";
import { useTranslation } from "@/lib/use-translation";

const ALLOWED_SORTS = new Set(["trending", "popular", "latest", "liked"]);

export default function SearchPage() {
  const { user } = useAuthStore();
  const tokens = useThemeStore((s) => s.tokens);
  const { t } = useTranslation();

  const cachedSeries = getCached("series", { per_page: 24 });
  const cachedGenres = getCached("public/genres");

  const extractSeries = (d: any): any[] => {
    if (!d) return [];
    if (Array.isArray(d)) return d;
    if (Array.isArray(d.series)) return d.series;
    if (Array.isArray(d.items)) return d.items;
    if (Array.isArray(d.data)) return d.data;
    return [];
  };

  const [query, setQuery] = useState("");
  const [selectedGenre, setSelectedGenre] = useState("");
  const [selectedAuType, setSelectedAuType] = useState<string>("all");
  const [sortBy, setSortBy] = useState("trending");
  const [urlHydrated, setUrlHydrated] = useState(false);

  const [seriesResults, setSeriesResults] = useState<any[]>(() =>
    extractSeries(cachedSeries?.data)
  );
  const [authorResults, setAuthorResults] = useState<any[]>([]);
  const [suggestions, setSuggestions] = useState<string[]>([]);
  const [history, setHistory] = useState<string[]>([]);
  const [genres, setGenres] = useState<any[]>(() =>
    Array.isArray(cachedGenres?.data) ? cachedGenres.data : []
  );
  const [isLoading, setIsLoading] = useState<boolean>(
    extractSeries(cachedSeries?.data).length === 0
  );

  // Sync initial ?q=, ?sort=, ?genre=, ?au_type= from URL
  useEffect(() => {
    if (typeof window === "undefined") return;
    const params = new URLSearchParams(window.location.search);
    const urlQ = params.get("q") || params.get("search") || "";
    const urlSort = params.get("sort") || "";
    const urlGenre = params.get("genre") || "";
    const urlFormat = params.get("au_type") || "";
    if (urlQ) setQuery(urlQ);
    if (ALLOWED_SORTS.has(urlSort)) setSortBy(urlSort);
    if (urlGenre) setSelectedGenre(urlGenre);
    if (urlFormat === "modern" || urlFormat === "classic") {
      setSelectedAuType(urlFormat);
    }
    setUrlHydrated(true);
  }, []);

  useEffect(() => {
    apiGet("public/genres").then((res) => {
      if (res.success && Array.isArray(res.data)) setGenres(res.data);
    });
    if (user) {
      apiGet("reader/search/history").then((res) => {
        if (res.success && Array.isArray(res.data)) {
          setHistory(
            res.data
              .map((h: any) =>
                typeof h === "string" ? h : String(h?.query ?? "")
              )
              .filter(Boolean)
          );
        }
      });
    }
  }, [user]);

  useEffect(() => {
    if (!urlHydrated) return;
    let active = true;
    setIsLoading(true);
    const timer = setTimeout(async () => {
      const trimmed = query.trim();
      if (!trimmed && !selectedGenre) {
        const res = await apiGet("series", {
          per_page: 24,
          sort: sortBy,
          ...(selectedAuType !== "all" ? { au_type: selectedAuType } : {}),
        });
        if (!active) return;
        if (res.success) {
          setSeriesResults(extractSeries(res.data));
          setAuthorResults([]);
        }
        setIsLoading(false);
        return;
      }

      setIsLoading(true);
      const endpoint = user ? "reader/search" : "series";
      const params: any = {
        q: trimmed,
        search: trimmed,
        genre: selectedGenre,
        sort: sortBy,
        per_page: 24,
      };
      if (selectedAuType !== "all") {
        params.au_type = selectedAuType;
      }
      const res = await apiGet(endpoint, params);
      if (!active) return;
      if (res.success) {
        setSeriesResults(extractSeries(res.data));
        const authorsList = Array.isArray(res.data?.authors)
          ? res.data.authors
          : Array.isArray(res.data?.users)
          ? res.data.users
          : [];
        setAuthorResults(authorsList);
      } else {
        setSeriesResults([]);
        setAuthorResults([]);
      }
      setIsLoading(false);

      if (trimmed.length >= 2 && user) {
        apiGet("reader/search/suggestions", { q: trimmed }).then((sugRes) => {
          if (!active) return;
          if (sugRes.success && Array.isArray(sugRes.data)) {
            setSuggestions(
              sugRes.data
                .map((s: any) =>
                  typeof s === "string" ? s : s?.title || s?.query
                )
                .filter(Boolean)
                .slice(0, 6)
            );
          }
        });
      } else {
        setSuggestions([]);
      }
    }, 260);

    return () => {
      active = false;
      clearTimeout(timer);
    };
  }, [query, selectedGenre, selectedAuType, sortBy, user, urlHydrated]);

  const handleClearHistory = async () => {
    await apiDelete("reader/search/history");
    setHistory([]);
  };

  return (
    <AppShell>
      <div className="space-y-6">
        <div className="space-y-0.5">
          <h1 className="font-display text-[clamp(1.35rem,2.4vw,1.85rem)] font-extrabold tracking-tight">
            {t.search.title}
          </h1>
          <p style={{ color: tokens.textSecondary }} className="text-xs mt-0.5">
            {t.search.subtitle}
          </p>
        </div>

        {/* Search Input & Sort */}
        <div className="flex flex-col sm:flex-row gap-3">
          <div className="relative flex-1">
            <SearchIcon
              style={{ color: tokens.textSecondary }}
              className="w-4 h-4 absolute left-3.5 top-1/2 -translate-y-1/2 pointer-events-none"
            />
            <input
              type="search"
              value={query}
              onChange={(e) => setQuery(e.target.value)}
              placeholder={t.search.placeholder}
              className="pop-input w-full pl-10 text-sm min-h-11"
            />
          </div>

          <div className="flex items-center gap-2">
            <SlidersHorizontal
              style={{ color: tokens.textSecondary }}
              className="w-4 h-4 shrink-0"
            />
            <select
              value={sortBy}
              onChange={(e) => setSortBy(e.target.value)}
              className="pop-input text-xs font-bold cursor-pointer min-h-11 flex-1 sm:flex-none"
            >
              <option value="trending">{t.search.sortTrending}</option>
              <option value="popular">{t.search.sortPopular}</option>
              <option value="latest">{t.search.sortLatest}</option>
              <option value="liked">{t.search.sortLiked}</option>
            </select>
          </div>
        </div>

        {/* AU Format Filter Buttons */}
        <div className="flex items-center gap-2 overflow-x-auto pb-1 no-scrollbar select-none">
          {[
            { key: "all", label: t.search.allFormats },
            { key: "modern", label: t.search.auModernShort },
            { key: "classic", label: t.search.auClassicShort },
          ].map((item) => {
            const active = selectedAuType === item.key;
            return (
              <button
                key={item.key}
                type="button"
                onClick={() => setSelectedAuType(item.key)}
                style={{
                  backgroundColor: active ? tokens.accent : tokens.surfaceAlt,
                  color: active ? "#ffffff" : tokens.textPrimary,
                  borderColor: active ? tokens.accent : tokens.border,
                }}
                className="min-h-10 px-3.5 py-2 rounded-xl border text-xs font-extrabold shrink-0 transition cursor-pointer"
              >
                {item.label}
              </button>
            );
          })}
        </div>

        {/* Live Suggestions & Search History */}
        {(suggestions.length > 0 || (history.length > 0 && !query)) && (
          <div className="pop-card p-4 space-y-3">
            {suggestions.length > 0 && (
              <div className="space-y-1.5">
                <div
                  style={{ color: tokens.accent }}
                  className="text-xs font-bold flex items-center gap-1"
                >
                  <Sparkles className="w-3.5 h-3.5" />
                  <span>{t.search.quickSuggestions}</span>
                </div>
                <div className="flex flex-wrap gap-2">
                  {suggestions.map((s, idx) => (
                    <button
                      key={idx}
                      type="button"
                      onClick={() => setQuery(s)}
                      style={{
                        backgroundColor: tokens.surfaceAlt,
                        borderColor: tokens.border,
                      }}
                      className="min-h-9 px-3 py-1 rounded-lg border text-xs font-semibold cursor-pointer hover:opacity-80"
                    >
                      {s}
                    </button>
                  ))}
                </div>
              </div>
            )}

            {history.length > 0 && !query && (
              <div className="space-y-1.5">
                <div className="flex items-center justify-between">
                  <span
                    style={{ color: tokens.textSecondary }}
                    className="text-xs font-bold flex items-center gap-1"
                  >
                    <History className="w-3.5 h-3.5" />
                    <span>{t.search.searchHistory}</span>
                  </span>
                  <button
                    type="button"
                    onClick={handleClearHistory}
                    style={{ color: tokens.danger }}
                    className="text-xs font-bold flex items-center gap-1 cursor-pointer hover:underline"
                  >
                    <Trash2 className="w-3 h-3" />
                    <span>{t.search.clear}</span>
                  </button>
                </div>
                <div className="flex flex-wrap gap-2">
                  {history.map((h, idx) => (
                    <button
                      key={idx}
                      type="button"
                      onClick={() => setQuery(h)}
                      style={{
                        backgroundColor: tokens.surfaceAlt,
                        borderColor: tokens.border,
                      }}
                      className="min-h-9 px-3 py-1 rounded-lg border text-xs font-semibold cursor-pointer hover:opacity-80"
                    >
                      {h}
                    </button>
                  ))}
                </div>
              </div>
            )}
          </div>
        )}

        {/* Genre Filter Chips */}
        <div className="flex items-center gap-2 overflow-x-auto pb-1 no-scrollbar select-none">
          <button
            type="button"
            onClick={() => setSelectedGenre("")}
            style={{
              backgroundColor: !selectedGenre ? tokens.accent : tokens.surface,
              color: !selectedGenre ? "#fff" : tokens.textPrimary,
              borderColor: !selectedGenre ? tokens.accent : tokens.border,
            }}
            className="min-h-10 px-4 py-1.5 rounded-full border text-xs font-bold shrink-0 cursor-pointer"
          >
            {t.search.allGenres}
          </button>
          {genres.map((g: any) => {
            const val = String(g.slug || g.id);
            const active = selectedGenre === val;
            return (
              <button
                key={g.id ?? val}
                type="button"
                onClick={() => setSelectedGenre(val)}
                style={{
                  backgroundColor: active ? tokens.accent : tokens.surface,
                  color: active ? "#fff" : tokens.textPrimary,
                  borderColor: active ? tokens.accent : tokens.border,
                }}
                className="min-h-10 px-4 py-1.5 rounded-full border text-xs font-bold shrink-0 cursor-pointer"
              >
                {g.name}
              </button>
            );
          })}
        </div>

        {/* Author Results */}
        {authorResults.length > 0 && (
          <div className="space-y-3">
            <h2 className="font-display text-base font-extrabold">
              {t.search.authorsFound}
            </h2>
            <div className="grid grid-cols-1 sm:grid-cols-2 md:grid-cols-3 gap-3">
              {authorResults.map((a: any) => (
                <Link
                  key={a.id}
                  href={`/author-profile/${a.id}`}
                  className="pop-card hover-lift p-3.5 flex items-center gap-3 transition"
                >
                  {a.avatar_url ? (
                    <img
                      src={resolveMediaUrl(a.avatar_url)}
                      alt={a.name || t.common.creatorFallback}
                      onError={(e) =>
                        applyMediaFallbackOnError(e.currentTarget)
                      }
                      className="w-11 h-11 rounded-full object-cover shrink-0"
                    />
                  ) : (
                    <div
                      style={{ backgroundColor: tokens.accent }}
                      className="w-11 h-11 rounded-full flex items-center justify-center text-white font-bold shrink-0"
                    >
                      <User className="w-5 h-5" />
                    </div>
                  )}
                  <div className="min-w-0">
                    <div className="text-xs sm:text-sm font-extrabold truncate">
                      {a.display_name || a.name || a.username}
                    </div>
                    <div
                      style={{ color: tokens.textSecondary }}
                      className="text-xs truncate"
                    >
                      @{a.username || "author"}
                    </div>
                  </div>
                </Link>
              ))}
            </div>
          </div>
        )}

        {/* Series Results Grid */}
        {isLoading ? (
          <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 xl:grid-cols-5 gap-4">
            {Array.from({ length: 10 }).map((_, i) => (
              <div
                key={i}
                style={{ backgroundColor: tokens.surface }}
                className="aspect-[3/4] rounded-2xl animate-pulse"
              />
            ))}
          </div>
        ) : seriesResults.length === 0 ? (
          <div className="pop-card p-10 text-center space-y-2">
            <div className="font-display font-bold text-sm">
              {t.search.noResultsTitle}
            </div>
            <p style={{ color: tokens.textSecondary }} className="text-xs">
              {t.search.noResultsSubtitle}
            </p>
          </div>
        ) : (
          <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 xl:grid-cols-5 gap-4">
            {seriesResults.map((s: any) => (
              <SeriesCard key={s.id} series={s} />
            ))}
          </div>
        )}
      </div>
    </AppShell>
  );
}
