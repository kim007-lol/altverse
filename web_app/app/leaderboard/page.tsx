"use client";

import React, { useEffect, useState } from "react";
import Link from "next/link";
import {
  Trophy,
  Sparkles,
  Coins,
  Award,
  Info,
  X,
  LogIn,
  Crown,
  Gem,
  Gift,
  ShieldCheck,
} from "lucide-react";
import { AppShell } from "@/components/layout/app-shell";
import { apiGet, getCached, resolveMediaUrl } from "@/lib/api-client";
import { useAuthStore } from "@/lib/auth-store";
import { useThemeStore } from "@/lib/theme-store";
import { UserNameplate } from "@/components/shared/user-nameplate";

type RankTab = "xp" | "supporters" | "authors";

export default function LeaderboardPage() {
  const { user } = useAuthStore();
  const tokens = useThemeStore((s) => s.tokens);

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

        {/* My Rank Summary Card or Guest Prompt */}
        {user ? (
          <div className="pop-card p-4 sm:p-5 flex flex-wrap items-center justify-between gap-4">
            <div className="space-y-0.5">
              <div
                style={{ color: tokens.textSecondary }}
                className="text-[11px] font-bold uppercase"
              >
                Posisi Peringkatmu Saat Ini
              </div>
              <div className="font-display text-xl font-extrabold">
                {overview?.my_rank ? `Peringkat #${overview.my_rank}` : `Level ${overview?.my_level ?? 1}`}
              </div>
            </div>
            <div className="flex items-center gap-6 text-xs font-extrabold">
              <span style={{ color: tokens.accent }}>
                {(typeof overview?.my_season_xp === "object"
                  ? overview.my_season_xp?.xp ?? 0
                  : typeof overview?.my_xp === "object"
                  ? overview.my_xp?.total_xp ?? 0
                  : Number(overview?.my_xp ?? 0)
                ).toLocaleString("id-ID")}{" "}
                XP Season
              </span>
              <Link href="/missions" className="pop-btn-primary px-4 py-2 text-xs">
                Kejar XP di Misi
              </Link>
            </div>
          </div>
        ) : (
          <div
            style={{
              backgroundColor: tokens.surfaceAlt,
              borderColor: tokens.border,
            }}
            className="pop-card p-4 sm:p-5 flex flex-col sm:flex-row items-start sm:items-center justify-between gap-4 border-[1.5px]"
          >
            <div className="space-y-1">
              <div className="font-display font-extrabold text-sm flex items-center gap-2">
                <Sparkles style={{ color: tokens.accent }} className="w-4 h-4" />
                <span>Masuk untuk Ikut Bersaing di Leaderboard</span>
              </div>
              <p style={{ color: tokens.textSecondary }} className="text-xs">
                Kumpulkan XP dari membaca AU Classic & menyelesaikan misi untuk memuncaki peringkat musim ini!
              </p>
            </div>
            <Link
              href="/login"
              className="pop-btn-primary px-4 py-2 text-xs font-bold shrink-0 flex items-center gap-1.5"
            >
              <LogIn className="w-4 h-4" />
              <span>Masuk Sekarang</span>
            </Link>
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
              const rawHandle =
                u.username ||
                u.handle ||
                (u.pen_name
                  ? u.pen_name.toLowerCase().trim().replace(/\s+/g, "").replace(/[^a-z0-9_]/g, "")
                  : null) ||
                (name
                  ? name.toLowerCase().trim().replace(/\s+/g, "").replace(/[^a-z0-9_]/g, "")
                  : `user_${uId || rank}`);
              const cleanHandle = String(rawHandle).replace(/^@+/, "");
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
                      <UserNameplate
                        name={name}
                        username={cleanHandle}
                        nameplateId={
                          u.nameplate_id ??
                          (activeTab === "xp"
                            ? rank === 1
                              ? "gold_champion"
                              : rank === 2
                              ? "silver_podium"
                              : rank === 3
                              ? "bronze_podium"
                              : rank <= 10
                              ? "top_ten"
                              : "default"
                            : activeTab === "supporters" && rank <= 3
                            ? "royal_gem"
                            : activeTab === "authors"
                            ? "pro_author"
                            : "default")
                        }
                        specialBadge={
                          u.special_badge ??
                          (activeTab === "xp"
                            ? rank === 1
                              ? "season_champion"
                              : rank === 2
                              ? "season_runner_up"
                              : rank === 3
                              ? "season_bronze"
                              : rank <= 10
                              ? "top_10"
                              : null
                            : activeTab === "supporters"
                            ? rank === 1
                              ? "emperor_supporter"
                              : rank <= 3
                              ? "royal_supporter"
                              : "top_supporter"
                            : activeTab === "authors"
                            ? rank === 1
                              ? "author_of_season"
                              : "pro"
                            : null)
                        }
                        authorTier={u.author_tier}
                        isAuthorPro={u.is_author_pro || u.role === "author"}
                        role={u.role}
                        rank={rank}
                        size="sm"
                        showHandle={true}
                      />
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

        {/* Modal: Katalog Hadiah Turnamen Musim & Panduan */}
        {showGuideModal && (
          <div className="fixed inset-0 z-50 bg-black/75 flex items-center justify-center p-4 overflow-y-auto">
            <div className="pop-card w-full max-w-2xl p-6 space-y-5 my-8 max-h-[90vh] overflow-y-auto">
              <div className="flex items-center justify-between border-b pb-3" style={{ borderColor: tokens.border }}>
                <div className="flex items-center gap-2">
                  <Gift style={{ color: tokens.accent }} className="w-5 h-5" />
                  <h3 className="font-display font-black text-lg">
                    Hadiah Resmi Turnamen Musim Leaderboard
                  </h3>
                </div>
                <button
                  onClick={() => setShowGuideModal(false)}
                  className="p-1.5 rounded-lg hover:opacity-75 transition cursor-pointer"
                  style={{ backgroundColor: tokens.surfaceAlt }}
                >
                  <X className="w-4 h-4" />
                </button>
              </div>

              <div className="p-3.5 rounded-xl border space-y-1.5 text-xs bg-amber-500/10 border-amber-500/30 text-amber-200">
                <div className="font-black flex items-center gap-1.5 text-amber-300">
                  <Crown className="w-4 h-4 text-amber-400" />
                  <span>Sistem Hadiah Turnamen 90 Hari</span>
                </div>
                <p className="leading-relaxed opacity-90">
                  Koin di Altverse hanya bisa didapatkan melalui Top Up resmi atau dimenangkan sebagai hadiah grand prize turnamen musim 90 hari bagi Top 10 pembaca global. Seluruh hadiah didistribusikan otomatis saat musim ditutup oleh sistem.
                </p>
              </div>

              {/* Tabel Hadiah Top Reader */}
              <div className="space-y-2.5">
                <div className="font-display font-extrabold text-sm flex items-center gap-2">
                  <Trophy className="w-4 h-4 text-amber-400" />
                  <span>Kategori Top Reader XP</span>
                </div>
                <div className="space-y-2 text-xs">
                  <div className="p-3 rounded-xl border flex items-center justify-between gap-3 bg-amber-500/15 border-amber-400/50">
                    <div className="flex items-center gap-2.5">
                      <span className="w-6 h-6 rounded-lg bg-amber-400 text-zinc-950 font-black flex items-center justify-center text-xs">1</span>
                      <div>
                        <div className="font-extrabold text-amber-300">Peringkat #1 (Season Champion)</div>
                        <div className="text-[11px] opacity-80">Crown Rare Badge + Apex Gold Nameplate</div>
                      </div>
                    </div>
                    <div className="font-black text-amber-400 text-sm">100 Koin</div>
                  </div>

                  <div className="p-3 rounded-xl border flex items-center justify-between gap-3 bg-slate-400/15 border-slate-300/40">
                    <div className="flex items-center gap-2.5">
                      <span className="w-6 h-6 rounded-lg bg-slate-300 text-zinc-950 font-black flex items-center justify-center text-xs">2</span>
                      <div>
                        <div className="font-extrabold text-slate-200">Peringkat #2 (Podium Perak)</div>
                        <div className="text-[11px] opacity-80">Podium Perak Badge + Silver Sheen Nameplate</div>
                      </div>
                    </div>
                    <div className="font-black text-slate-300 text-sm">60 Koin</div>
                  </div>

                  <div className="p-3 rounded-xl border flex items-center justify-between gap-3 bg-amber-800/15 border-amber-700/50">
                    <div className="flex items-center gap-2.5">
                      <span className="w-6 h-6 rounded-lg bg-amber-700 text-white font-black flex items-center justify-center text-xs">3</span>
                      <div>
                        <div className="font-extrabold text-amber-300">Peringkat #3 (Podium Perunggu)</div>
                        <div className="text-[11px] opacity-80">Podium Perunggu Badge + Bronze Sheen Nameplate</div>
                      </div>
                    </div>
                    <div className="font-black text-amber-400 text-sm">40 Koin</div>
                  </div>

                  <div className="p-3 rounded-xl border flex items-center justify-between gap-3" style={{ backgroundColor: tokens.surfaceAlt, borderColor: tokens.border }}>
                    <div className="flex items-center gap-2.5">
                      <span className="w-6 h-6 rounded-lg border font-bold flex items-center justify-center text-xs" style={{ borderColor: tokens.border }}>4-10</span>
                      <div>
                        <div className="font-bold">Peringkat #4 - #10 (Top 10 Global)</div>
                        <div className="text-[11px] opacity-80">Top 10 Global Rare Badge + Top 10 Slate Nameplate</div>
                      </div>
                    </div>
                    <div className="font-black text-sm" style={{ color: tokens.accent }}>20 Koin</div>
                  </div>
                </div>
              </div>

              {/* Tabel Hadiah Top Author */}
              <div className="space-y-2.5 pt-2">
                <div className="font-display font-extrabold text-sm flex items-center gap-2">
                  <Sparkles className="w-4 h-4 text-rose-400" />
                  <span>Kategori Top Kreator / Author</span>
                </div>
                <div className="space-y-2 text-xs">
                  <div className="p-3 rounded-xl border flex items-center justify-between gap-3 bg-gradient-to-r from-rose-500/15 to-orange-500/15 border-rose-400/40">
                    <div>
                      <div className="font-extrabold text-rose-300">Peringkat #1 Kreator</div>
                      <div className="text-[11px] opacity-80">Banner Featured di Beranda + Author of the Season Badge + Pro Nameplate</div>
                    </div>
                    <div className="font-black text-rose-300 text-sm shrink-0">60 Hari Pro</div>
                  </div>

                  <div className="p-3 rounded-xl border flex items-center justify-between gap-3" style={{ backgroundColor: tokens.surfaceAlt, borderColor: tokens.border }}>
                    <div>
                      <div className="font-bold">Peringkat #2 & #3 Kreator</div>
                      <div className="text-[11px] opacity-80">Slot Rekomendasi Unggulan + Elite Author Badge</div>
                    </div>
                    <div className="font-black text-sm shrink-0" style={{ color: tokens.accent }}>30 Hari Pro</div>
                  </div>

                  <div className="p-3 rounded-xl border flex items-center justify-between gap-3" style={{ backgroundColor: tokens.surfaceAlt, borderColor: tokens.border }}>
                    <div>
                      <div className="font-bold">Peringkat #4 - #10 Kreator</div>
                      <div className="text-[11px] opacity-80">Top Author Badge + Pro Nameplate</div>
                    </div>
                    <div className="font-black text-sm shrink-0" style={{ color: tokens.accent }}>14 Hari Pro</div>
                  </div>
                </div>
              </div>

              {/* Kategori Top Supporter */}
              <div className="space-y-2.5 pt-2">
                <div className="font-display font-extrabold text-sm flex items-center gap-2">
                  <Gem className="w-4 h-4 text-emerald-400" />
                  <span>Kategori Top Supporter Sultan</span>
                </div>
                <div className="space-y-2 text-xs">
                  <div className="p-3 rounded-xl border flex items-center justify-between gap-3 bg-purple-500/15 border-purple-400/40">
                    <div>
                      <div className="font-extrabold text-purple-300">Peringkat #1 Supporter (Emperor)</div>
                      <div className="text-[11px] opacity-80">Emperor Supporter Rare Badge + Imperial Violet Nameplate + Spotlight</div>
                    </div>
                    <div className="font-extrabold text-purple-300">Gelar Sultan</div>
                  </div>

                  <div className="p-3 rounded-xl border flex items-center justify-between gap-3" style={{ backgroundColor: tokens.surfaceAlt, borderColor: tokens.border }}>
                    <div>
                      <div className="font-bold">Peringkat #2 & #3 (Royal Supporter)</div>
                      <div className="text-[11px] opacity-80">Royal Supporter Rare Badge + Royal Diamond Nameplate</div>
                    </div>
                    <div className="font-bold" style={{ color: tokens.accent }}>Royal Title</div>
                  </div>
                </div>
              </div>
            </div>
          </div>
        )}
      </div>
    </AppShell>
  );
}

