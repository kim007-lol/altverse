"use client";

import React, { useEffect, useState } from "react";
import Link from "next/link";
import { Trophy, Sparkles, Coins, Award, Info, X } from "lucide-react";
import { AppShell } from "@/components/layout/app-shell";
import { apiGet, getCached, resolveMediaUrl } from "@/lib/api-client";
import { useThemeStore } from "@/lib/theme-store";

type RankTab = "xp" | "supporters" | "authors";

export default function LeaderboardPage() {
  const tokens = useThemeStore((s) => s.getTokens());

  const extractList = (d: any): any[] => {
    if (!d) return [];
    if (Array.isArray(d)) return d;
    if (Array.isArray(d.data)) return d.data;
    if (Array.isArray(d.leaderboard)) return d.leaderboard;
    if (Array.isArray(d.items)) return d.items;
    return [];
  };

  const cachedOverview = getCached("leaderboard/overview");
  const cachedXp = getCached("leaderboard/top-xp");

  const [activeTab, setActiveTab] = useState<RankTab>("xp");
  const [loadedTabs, setLoadedTabs] = useState<Record<string, boolean>>({});
  const [overview, setOverview] = useState<any>(() => cachedOverview?.data ?? {});
  const [season, setSeason] = useState<any>(
    () => cachedOverview?.data?.season ?? null
  );
  const [topXp, setTopXp] = useState<any[]>(() => extractList(cachedXp?.data));
  const [topSupporters, setTopSupporters] = useState<any[]>(() =>
    extractList(getCached("leaderboard/top-supporters")?.data)
  );
  const [topAuthors, setTopAuthors] = useState<any[]>(() =>
    extractList(getCached("leaderboard/top-authors")?.data)
  );
  const [showGuideModal, setShowGuideModal] = useState(false);

  // Lazy load ONLY the selected Leaderboard tab
  useEffect(() => {
    if (loadedTabs[activeTab]) return;
    let mounted = true;

    async function loadTab() {
      if (activeTab === "xp") {
        const [ovRes, xpRes] = await Promise.all([
          apiGet("leaderboard/overview"),
          apiGet("leaderboard/top-xp"),
        ]);
        if (!mounted) return;
        if (ovRes.success && ovRes.data) {
          setOverview(ovRes.data);
          if (ovRes.data.season) setSeason(ovRes.data.season);
        }
        if (xpRes.success) setTopXp(extractList(xpRes.data));
      } else if (activeTab === "supporters") {
        const res = await apiGet("leaderboard/top-supporters");
        if (!mounted) return;
        if (res.success) setTopSupporters(extractList(res.data));
      } else if (activeTab === "authors") {
        const res = await apiGet("leaderboard/top-authors");
        if (!mounted) return;
        if (res.success) setTopAuthors(extractList(res.data));
      }
      if (mounted) {
        setLoadedTabs((prev) => ({ ...prev, [activeTab]: true }));
      }
    }

    loadTab();
    return () => {
      mounted = false;
    };
  }, [activeTab, loadedTabs]);

  const currentList =
    activeTab === "xp"
      ? topXp
      : activeTab === "supporters"
      ? topSupporters
      : topAuthors;

  return (
    <AppShell>
      <div className="space-y-6">
        {/* Header & Guide Button */}
        <div className="flex items-center justify-between gap-4 flex-wrap">
          <div>
            <h1 className="font-display text-2xl font-extrabold flex items-center gap-2">
              <Trophy className="w-6 h-6 text-amber-400" />
              <span>Papan Peringkat (Leaderboard)</span>
            </h1>
            <p style={{ color: tokens.textSecondary }} className="text-xs">
              {season?.name
                ? `${season.name} sedang berlangsung`
                : "Peringkat pembaca & kreator terbaik Altverse"}
            </p>
          </div>

          <button
            onClick={() => setShowGuideModal(true)}
            style={{
              backgroundColor: tokens.surface,
              borderColor: tokens.border,
            }}
            className="px-3.5 py-2 rounded-xl border text-xs font-bold flex items-center gap-1.5 cursor-pointer"
          >
            <Info style={{ color: tokens.accent }} className="w-4 h-4" />
            <span>Panduan Tier & XP</span>
          </button>
        </div>

        {/* My Rank Summary Card */}
        {overview && (overview.my_rank || overview.my_xp !== undefined) && (
          <div className="pop-card p-4 sm:p-5 flex flex-wrap items-center justify-between gap-4">
            <div className="space-y-0.5">
              <div
                style={{ color: tokens.textSecondary }}
                className="text-[11px] font-bold uppercase"
              >
                Posisi Peringkatmu Saat Ini
              </div>
              <div className="font-display text-xl font-extrabold">
                Peringkat #{overview.my_rank || "-"}
              </div>
            </div>
            <div className="flex items-center gap-6 text-xs font-extrabold">
              <span style={{ color: tokens.accent }}>
                {Number(overview.my_xp ?? 0).toLocaleString("id-ID")} XP Season
              </span>
              <Link href="/missions" className="pop-btn-primary px-4 py-2 text-xs">
                Kejar XP di Misi
              </Link>
            </div>
          </div>
        )}

        {/* Sub-Tabs */}
        <div className="flex flex-wrap gap-2">
          <button
            onClick={() => setActiveTab("xp")}
            style={{
              backgroundColor:
                activeTab === "xp" ? tokens.accent : tokens.surface,
              color: activeTab === "xp" ? "#fff" : tokens.textPrimary,
              borderColor: activeTab === "xp" ? tokens.accent : tokens.border,
            }}
            className="px-4 py-2.5 rounded-xl border text-xs font-extrabold flex items-center gap-2 cursor-pointer"
          >
            <Sparkles className="w-4 h-4" />
            <span>Top XP Reader</span>
          </button>

          <button
            onClick={() => setActiveTab("supporters")}
            style={{
              backgroundColor:
                activeTab === "supporters" ? tokens.accent : tokens.surface,
              color: activeTab === "supporters" ? "#fff" : tokens.textPrimary,
              borderColor:
                activeTab === "supporters" ? tokens.accent : tokens.border,
            }}
            className="px-4 py-2.5 rounded-xl border text-xs font-extrabold flex items-center gap-2 cursor-pointer"
          >
            <Coins className="w-4 h-4" />
            <span>Top Supporter</span>
          </button>

          <button
            onClick={() => setActiveTab("authors")}
            style={{
              backgroundColor:
                activeTab === "authors" ? tokens.accent : tokens.surface,
              color: activeTab === "authors" ? "#fff" : tokens.textPrimary,
              borderColor:
                activeTab === "authors" ? tokens.accent : tokens.border,
            }}
            className="px-4 py-2.5 rounded-xl border text-xs font-extrabold flex items-center gap-2 cursor-pointer"
          >
            <Award className="w-4 h-4" />
            <span>Top Author</span>
          </button>
        </div>

        {/* Ranking List */}
        <div className="pop-card divide-y" style={{ borderColor: tokens.border }}>
          {currentList.length === 0 ? (
            <div
              style={{ color: tokens.textSecondary }}
              className="p-10 text-center text-xs"
            >
              Belum ada data peringkat untuk kategori ini.
            </div>
          ) : (
            currentList.map((item: any, idx: number) => {
              const rank = item.rank ?? idx + 1;
              const u = item.user ?? item.author ?? item;
              const uId = u.id ?? item.user_id ?? item.author_id;
              const name =
                u.display_name || u.name || u.username || `Peserta #${rank}`;
              const avatar = resolveMediaUrl(u.avatar_url || item.avatar_url);
              const score =
                activeTab === "xp"
                  ? `${Number(
                      item.xp ?? item.total_xp ?? item.lifetime_xp ?? 0
                    ).toLocaleString("id-ID")} XP`
                  : activeTab === "supporters"
                  ? `${Number(
                      item.total_coins ?? item.coins_spent ?? item.amount ?? 0
                    ).toLocaleString("id-ID")} Koin`
                  : `${Number(
                      item.score ?? item.total_earnings ?? item.total_views ?? 0
                    ).toLocaleString("id-ID")} Poin`;

              const href =
                activeTab === "authors"
                  ? `/author-profile/${uId}`
                  : `/u/${uId}`;

              return (
                <Link
                  key={uId ?? idx}
                  href={uId ? href : "#"}
                  className="p-4 flex items-center justify-between gap-4 hover:opacity-85 transition"
                >
                  <div className="flex items-center gap-3.5 min-w-0">
                    <div
                      className={`w-8 h-8 rounded-xl flex items-center justify-center font-display font-black text-xs shrink-0 ${
                        rank === 1
                          ? "bg-amber-400 text-zinc-950"
                          : rank === 2
                          ? "bg-slate-300 text-zinc-950"
                          : rank === 3
                          ? "bg-amber-700 text-white"
                          : ""
                      }`}
                      style={
                        rank > 3
                          ? {
                              backgroundColor: tokens.surfaceAlt,
                              color: tokens.textSecondary,
                            }
                          : undefined
                      }
                    >
                      #{rank}
                    </div>

                    {avatar ? (
                      <img
                        src={avatar}
                        alt={name}
                        className="w-10 h-10 rounded-full object-cover shrink-0"
                      />
                    ) : (
                      <div
                        style={{ backgroundColor: tokens.accent }}
                        className="w-10 h-10 rounded-full flex items-center justify-center text-white font-bold text-sm shrink-0"
                      >
                        {name.charAt(0).toUpperCase()}
                      </div>
                    )}

                    <div className="min-w-0">
                      <div className="text-sm font-extrabold truncate">
                        {name}
                      </div>
                      <div
                        style={{ color: tokens.textSecondary }}
                        className="text-[11px] truncate"
                      >
                        @{u.username || activeTab}
                      </div>
                    </div>
                  </div>

                  <div
                    style={{ color: tokens.accent }}
                    className="text-xs sm:text-sm font-extrabold shrink-0"
                  >
                    {score}
                  </div>
                </Link>
              );
            })
          )}
        </div>

        {/* Modal: Panduan Ranking & Tier */}
        {showGuideModal && (
          <div className="fixed inset-0 z-50 bg-black/70 flex items-center justify-center p-4">
            <div className="pop-card w-full max-w-lg p-6 space-y-4">
              <div className="flex items-center justify-between">
                <h3 className="font-display font-extrabold text-base">
                  Panduan Peringkat, XP & Tier Altverse
                </h3>
                <button
                  onClick={() => setShowGuideModal(false)}
                  className="p-1 cursor-pointer"
                >
                  <X className="w-4 h-4" />
                </button>
              </div>
              <div
                style={{ color: tokens.textSecondary }}
                className="space-y-2.5 text-xs leading-relaxed"
              >
                <p>
                  <strong>1. Top XP Reader:</strong> Dihitung dari aktivitas membaca episode, login harian, komentar, dan penyelesaian misi.
                </p>
                <p>
                  <strong>2. Top Supporter:</strong> Dihitung dari jumlah koin yang digunakan untuk membuka episode dan memberikan tip kepada Author selama season berlangsung.
                </p>
                <p>
                  <strong>3. Top Author:</strong> Dihitung dari akumulasi pembaca, tingkat interaksi, dan dukungan koin pada karya yang diterbitkan.
                </p>
              </div>
            </div>
          </div>
        )}
      </div>
    </AppShell>
  );
}

