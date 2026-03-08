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
} from "lucide-react";
import { AppShell } from "@/components/layout/app-shell";
import { apiGet, getCached, resolveMediaUrl } from "@/lib/api-client";
import { useAuthStore } from "@/lib/auth-store";
import { useThemeStore } from "@/lib/theme-store";
import { UserNameplate } from "@/components/shared/user-nameplate";
import { translateServerMessage } from "@/lib/i18n";
import { useTranslation } from "@/lib/use-translation";

type RankTab = "xp" | "supporters" | "authors";

export default function LeaderboardPage() {
  const { user } = useAuthStore();
  const tokens = useThemeStore((s) => s.tokens);
  const { t, locale, formatNumber } = useTranslation();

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

  useEffect(() => {
    if (typeof window === "undefined") return;
    const param = new URLSearchParams(window.location.search).get("tab");
    if (param === "authors" || param === "supporters" || param === "xp") {
      setActiveTab(param);
    }
  }, []);

  useEffect(() => {
    setLoadedTabs({});
  }, [locale]);

  useEffect(() => {
    if (loadedTabs[activeTab]) return;
    let mounted = true;

    async function loadTab() {
      if (activeTab === "xp") {
        const [ovRes, xpRes] = await Promise.all([
          apiGet("leaderboard/overview", undefined, { forceRefresh: true }),
          apiGet("leaderboard/top-xp", undefined, { forceRefresh: true }),
        ]);
        if (!mounted) return;
        if (ovRes.success && ovRes.data) {
          setOverview(ovRes.data);
          if (ovRes.data.season) setSeason(ovRes.data.season);
        }
        if (xpRes.success) setTopXp(extractList(xpRes.data));
      } else if (activeTab === "supporters") {
        const res = await apiGet("leaderboard/top-supporters", undefined, { forceRefresh: true });
        if (!mounted) return;
        if (res.success) {
          setTopSupporters(extractList(res.data));
          if (res.data?.season) setSeason(res.data.season);
        }
      } else if (activeTab === "authors") {
        const res = await apiGet("leaderboard/top-authors", undefined, { forceRefresh: true });
        if (!mounted) return;
        if (res.success) {
          setTopAuthors(extractList(res.data));
          if (res.data?.season) setSeason(res.data.season);
        }
      }
      if (mounted) {
        setLoadedTabs((prev) => ({ ...prev, [activeTab]: true }));
      }
    }

    loadTab();
    return () => {
      mounted = false;
    };
  }, [activeTab, loadedTabs, locale]);

  const daysRemaining = (() => {
    if (typeof overview?.days_remaining === "number") {
      return Math.max(0, overview.days_remaining);
    }
    if (season?.end_date) {
      const diffMs = new Date(season.end_date).getTime() - Date.now();
      return Math.max(0, Math.ceil(diffMs / 86400000));
    }
    return null;
  })();

  const activeUserRank =
    activeTab === "authors"
      ? overview?.my_author_rank ?? overview?.my_rank
      : activeTab === "supporters"
      ? overview?.my_supporter_rank ?? overview?.my_rank
      : overview?.my_rank;

  const seasonXpVal =
    typeof overview?.my_season_xp === "object"
      ? overview.my_season_xp?.xp ?? 0
      : Number(overview?.my_season_xp ?? 0);
  const seasonSpentVal =
    typeof overview?.my_season_spending === "object"
      ? overview.my_season_spending?.total_spent ?? 0
      : Number(overview?.my_season_spending ?? 0);
  const seasonEarnedVal =
    typeof overview?.my_season_earning === "object"
      ? overview.my_season_earning?.total_earned ?? 0
      : Number(overview?.my_season_earning ?? 0);

  const currentList =
    activeTab === "xp"
      ? topXp.filter((item: any) => {
          const role = String(item?.user?.role ?? item?.role ?? "").toLowerCase();
          return role !== "author" && role !== "admin";
        })
      : activeTab === "supporters"
      ? topSupporters
      : topAuthors.slice(0, 10);

  return (
    <AppShell>
      <div className="space-y-6">
        {/* Header & Guide Button */}
        <div className="flex items-center justify-between gap-4 flex-wrap">
          <div>
            <h1 className="font-display text-2xl font-extrabold flex items-center gap-2">
              <Trophy className="w-6 h-6 text-amber-400" />
              <span>{t.leaderboard.title}</span>
            </h1>
            <p style={{ color: tokens.textSecondary }} className="text-xs">
              {season?.name
                ? daysRemaining !== null
                  ? `${translateServerMessage(season.name, locale)} • ${daysRemaining} ${t.leaderboard.daysLeftSuffix}`
                  : `${translateServerMessage(season.name, locale)} ${t.leaderboard.seasonActiveSuffix}`
                : t.leaderboard.subtitleFallback}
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
            <span>{t.leaderboard.tierAndXpGuideBtn}</span>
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
                {t.leaderboard.yourCurrentRank}
              </div>
              <div className="font-display text-xl font-extrabold flex items-center gap-2">
                <span>
                  {activeUserRank
                    ? `${t.leaderboard.rankPrefix}${activeUserRank}`
                    : `${t.leaderboard.levelPrefix} ${overview?.my_level ?? 1}`}
                </span>
                {activeUserRank && (
                  <span
                    style={{
                      backgroundColor: tokens.surfaceAlt,
                      borderColor: tokens.border,
                      color: tokens.textSecondary,
                    }}
                    className="text-[11px] font-bold px-2 py-0.5 rounded-lg border"
                  >
                    {t.leaderboard.levelPrefix} {overview?.my_level ?? 1}
                  </span>
                )}
              </div>
            </div>
            <div className="flex flex-wrap items-center gap-3 sm:gap-4 text-xs font-extrabold">
              <span style={{ color: tokens.accent }} className="tabular-nums">
                {formatNumber(seasonXpVal)} {t.leaderboard.seasonXpSuffix}
              </span>
              {seasonSpentVal > 0 && (
                <span
                  style={{ color: tokens.textSecondary }}
                  className="tabular-nums"
                >
                  {formatNumber(seasonSpentVal)} {t.common.coins} ({t.leaderboard.seasonSpentLabel})
                </span>
              )}
              {seasonEarnedVal > 0 && (
                <span
                  style={{ color: tokens.textSecondary }}
                  className="tabular-nums"
                >
                  {formatNumber(seasonEarnedVal)} {t.common.coins} ({t.leaderboard.seasonEarnedLabel})
                </span>
              )}
              <Link href="/missions" className="pop-btn-primary px-4 py-2 text-xs">
                {t.leaderboard.earnXpInMissions}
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
                <span>{t.leaderboard.guestTitle}</span>
              </div>
              <p style={{ color: tokens.textSecondary }} className="text-xs">
                {t.leaderboard.guestSubtitle}
              </p>
            </div>
            <Link
              href="/login"
              className="pop-btn-primary px-4 py-2 text-xs font-bold shrink-0 flex items-center gap-1.5"
            >
              <LogIn className="w-4 h-4" />
              <span>{t.leaderboard.signInNow}</span>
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
            <span>{t.leaderboard.tabTopXp}</span>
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
            <span>{t.leaderboard.tabTopSupporters}</span>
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
            <span>{t.leaderboard.tabTopAuthors}</span>
          </button>
        </div>

        {/* Ranking List */}
        <div className="pop-card divide-y" style={{ borderColor: tokens.border }}>
          {currentList.length === 0 ? (
            <div
              style={{ color: tokens.textSecondary }}
              className="p-10 text-center text-xs"
            >
              {t.leaderboard.emptyCategory}
            </div>
          ) : (
            currentList.map((item: any, idx: number) => {
              const rank = item.rank ?? idx + 1;
              const u = item.user ?? item.author ?? item;
              const uId = u.id ?? item.user_id ?? item.author_id;
              const name =
                activeTab === "authors"
                  ? u.pen_name ||
                    u.display_name ||
                    u.name ||
                    u.username ||
                    `${t.leaderboard.participantPrefix}${rank}`
                  : u.display_name ||
                    u.name ||
                    u.username ||
                    `${t.leaderboard.participantPrefix}${rank}`;
              const rawHandle =
                u.username ||
                u.handle ||
                (u.pen_name
                  ? u.pen_name
                      .toLowerCase()
                      .trim()
                      .replace(/\s+/g, "")
                      .replace(/[^a-z0-9_]/g, "")
                  : null) ||
                (name
                  ? name
                      .toLowerCase()
                      .trim()
                      .replace(/\s+/g, "")
                      .replace(/[^a-z0-9_]/g, "")
                  : `user_${uId || rank}`);
              const cleanHandle = String(rawHandle).replace(/^@+/, "");
              const avatar = resolveMediaUrl(
                activeTab === "authors"
                  ? u.author_avatar_url || u.avatar_url || item.avatar_url
                  : u.avatar_url || item.avatar_url
              );
              const score =
                activeTab === "xp"
                  ? `${formatNumber(
                      item.xp ?? item.total_xp ?? item.lifetime_xp ?? 0
                    )} ${t.common.xp}`
                  : activeTab === "supporters"
                  ? `${formatNumber(
                      item.total_spent ??
                        item.coins_spent ??
                        item.total_coins ??
                        item.amount ??
                        0
                    )} ${t.common.coins}`
                  : `${formatNumber(
                      item.total_earned ??
                        item.total_earnings ??
                        item.score ??
                        0
                    )} ${t.common.coins}`;

              const href =
                activeTab === "authors"
                  ? `/author-profile/${uId}`
                  : `/u/${uId}`;

              const livePlate =
                activeTab === "xp"
                  ? rank === 1
                    ? "gold_champion"
                    : rank === 2
                    ? "silver_podium"
                    : rank === 3
                    ? "bronze_podium"
                    : rank <= 10
                    ? "top_ten"
                    : "default"
                  : activeTab === "supporters"
                  ? rank <= 3
                    ? "royal_gem"
                    : rank <= 10
                    ? "top_ten"
                    : "default"
                  : rank === 1
                  ? "gold_champion"
                  : rank === 2
                  ? "silver_podium"
                  : rank === 3
                  ? "bronze_podium"
                  : rank <= 10
                  ? "top_ten"
                  : "default";

              const liveBadge =
                activeTab === "xp"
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
                    : rank <= 10
                    ? "top_supporter"
                    : null
                  : rank === 1
                  ? "author_of_season"
                  : rank === 2
                  ? "elite_author"
                  : rank === 3
                  ? "podium_author"
                  : rank <= 10
                  ? "top_10_author"
                  : null;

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
                        nameplateId={livePlate}
                        specialBadge={liveBadge}
                        authorTier={activeTab === "authors" ? u.author_tier : null}
                        isAuthorPro={Boolean(u.is_author_pro)}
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

        {/* Modal: Season Tournament Rewards & Guide */}
        {showGuideModal && (
          <div
            onClick={() => setShowGuideModal(false)}
            className="fixed inset-0 z-50 bg-black/75 flex items-center justify-center p-4 overflow-y-auto"
          >
            <div
              onClick={(e) => e.stopPropagation()}
              className="pop-card w-full max-w-2xl p-6 space-y-5 my-8 max-h-[90vh] overflow-y-auto"
            >
              <div
                className="flex items-center justify-between border-b pb-3"
                style={{ borderColor: tokens.border }}
              >
                <div className="flex items-center gap-2">
                  <Gift style={{ color: tokens.accent }} className="w-5 h-5" />
                  <h3 className="font-display font-black text-lg">
                    {t.leaderboard.modalTitle}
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
                  <span>{t.leaderboard.tournamentSystemTitle}</span>
                </div>
                <p className="leading-relaxed opacity-90">
                  {t.leaderboard.tournamentSystemBody}
                </p>
              </div>

              {/* Top Reader Table */}
              <div className="space-y-2.5">
                <div className="font-display font-extrabold text-sm flex items-center gap-2">
                  <Trophy className="w-4 h-4 text-amber-400" />
                  <span>{t.leaderboard.topReaderCategory}</span>
                </div>
                <div className="space-y-2 text-xs">
                  <div className="p-3 rounded-xl border flex items-center justify-between gap-3 bg-amber-500/15 border-amber-400/50">
                    <div className="flex items-center gap-2.5">
                      <span className="w-6 h-6 rounded-lg bg-amber-400 text-zinc-950 font-black flex items-center justify-center text-xs">
                        1
                      </span>
                      <div>
                        <div className="font-extrabold text-amber-300">
                          {t.leaderboard.rank1ReaderTitle}
                        </div>
                        <div className="text-[11px] opacity-80">
                          {t.leaderboard.rank1ReaderSub}
                        </div>
                      </div>
                    </div>
                    <div className="font-black text-amber-400 text-sm">
                      100 {t.common.coins}
                    </div>
                  </div>

                  <div className="p-3 rounded-xl border flex items-center justify-between gap-3 bg-slate-400/15 border-slate-300/40">
                    <div className="flex items-center gap-2.5">
                      <span className="w-6 h-6 rounded-lg bg-slate-300 text-zinc-950 font-black flex items-center justify-center text-xs">
                        2
                      </span>
                      <div>
                        <div className="font-extrabold text-slate-200">
                          {t.leaderboard.rank2ReaderTitle}
                        </div>
                        <div className="text-[11px] opacity-80">
                          {t.leaderboard.rank2ReaderSub}
                        </div>
                      </div>
                    </div>
                    <div className="font-black text-slate-300 text-sm">
                      60 {t.common.coins}
                    </div>
                  </div>

                  <div className="p-3 rounded-xl border flex items-center justify-between gap-3 bg-amber-800/15 border-amber-700/50">
                    <div className="flex items-center gap-2.5">
                      <span className="w-6 h-6 rounded-lg bg-amber-700 text-white font-black flex items-center justify-center text-xs">
                        3
                      </span>
                      <div>
                        <div className="font-extrabold text-amber-300">
                          {t.leaderboard.rank3ReaderTitle}
                        </div>
                        <div className="text-[11px] opacity-80">
                          {t.leaderboard.rank3ReaderSub}
                        </div>
                      </div>
                    </div>
                    <div className="font-black text-amber-400 text-sm">
                      40 {t.common.coins}
                    </div>
                  </div>

                  <div
                    className="p-3 rounded-xl border flex items-center justify-between gap-3"
                    style={{
                      backgroundColor: tokens.surfaceAlt,
                      borderColor: tokens.border,
                    }}
                  >
                    <div className="flex items-center gap-2.5">
                      <span
                        className="w-6 h-6 rounded-lg border font-bold flex items-center justify-center text-xs"
                        style={{ borderColor: tokens.border }}
                      >
                        4-10
                      </span>
                      <div>
                        <div className="font-bold">
                          {t.leaderboard.rank4To10ReaderTitle}
                        </div>
                        <div className="text-[11px] opacity-80">
                          {t.leaderboard.rank4To10ReaderSub}
                        </div>
                      </div>
                    </div>
                    <div
                      className="font-black text-sm"
                      style={{ color: tokens.accent }}
                    >
                      20 {t.common.coins}
                    </div>
                  </div>
                </div>
              </div>

              {/* Top Author Table */}
              <div className="space-y-2.5 pt-2">
                <div className="font-display font-extrabold text-sm flex items-center gap-2">
                  <Sparkles className="w-4 h-4 text-rose-400" />
                  <span>{t.leaderboard.topAuthorCategory}</span>
                </div>
                <div className="space-y-2 text-xs">
                  <div className="p-3 rounded-xl border flex items-center justify-between gap-3 bg-gradient-to-r from-rose-500/15 to-orange-500/15 border-rose-400/40">
                    <div>
                      <div className="font-extrabold text-rose-300">
                        {t.leaderboard.rank1AuthorTitle}
                      </div>
                      <div className="text-[11px] opacity-80">
                        {t.leaderboard.rank1AuthorSub}
                      </div>
                    </div>
                    <div className="font-black text-rose-300 text-sm shrink-0">
                      {t.leaderboard.rank1AuthorReward}
                    </div>
                  </div>

                  <div
                    className="p-3 rounded-xl border flex items-center justify-between gap-3"
                    style={{
                      backgroundColor: tokens.surfaceAlt,
                      borderColor: tokens.border,
                    }}
                  >
                    <div>
                      <div className="font-bold">
                        {t.leaderboard.rank2To3AuthorTitle}
                      </div>
                      <div className="text-[11px] opacity-80">
                        {t.leaderboard.rank2To3AuthorSub}
                      </div>
                    </div>
                    <div
                      className="font-black text-sm shrink-0"
                      style={{ color: tokens.accent }}
                    >
                      {t.leaderboard.rank2To3AuthorReward}
                    </div>
                  </div>

                  <div
                    className="p-3 rounded-xl border flex items-center justify-between gap-3"
                    style={{
                      backgroundColor: tokens.surfaceAlt,
                      borderColor: tokens.border,
                    }}
                  >
                    <div>
                      <div className="font-bold">
                        {t.leaderboard.rank4To10AuthorTitle}
                      </div>
                      <div className="text-[11px] opacity-80">
                        {t.leaderboard.rank4To10AuthorSub}
                      </div>
                    </div>
                    <div
                      className="font-black text-sm shrink-0"
                      style={{ color: tokens.accent }}
                    >
                      {t.leaderboard.rank4To10AuthorReward}
                    </div>
                  </div>

                  <div
                    className="p-3 rounded-xl border flex items-center justify-between gap-3"
                    style={{
                      backgroundColor: tokens.surfaceAlt,
                      borderColor: tokens.border,
                    }}
                  >
                    <div>
                      <div className="font-bold">
                        {t.leaderboard.rank4To10AuthorBadgeTitle}
                      </div>
                      <div className="text-[11px] opacity-80">
                        {t.leaderboard.rank4To10AuthorBadgeSub}
                      </div>
                    </div>
                    <div
                      className="font-black text-sm shrink-0"
                      style={{ color: tokens.accent }}
                    >
                      {t.leaderboard.rank4To10AuthorBadgeReward}
                    </div>
                  </div>
                </div>
              </div>

              {/* Top Supporter Table */}
              <div className="space-y-2.5 pt-2">
                <div className="font-display font-extrabold text-sm flex items-center gap-2">
                  <Gem className="w-4 h-4 text-emerald-400" />
                  <span>{t.leaderboard.topSupporterCategory}</span>
                </div>
                <div className="space-y-2 text-xs">
                  <div className="p-3 rounded-xl border flex items-center justify-between gap-3 bg-purple-500/15 border-purple-400/40">
                    <div>
                      <div className="font-extrabold text-purple-300">
                        {t.leaderboard.rank1SupporterTitle}
                      </div>
                      <div className="text-[11px] opacity-80">
                        {t.leaderboard.rank1SupporterSub}
                      </div>
                    </div>
                    <div className="font-extrabold text-purple-300">
                      {t.leaderboard.rank1SupporterReward}
                    </div>
                  </div>

                  <div
                    className="p-3 rounded-xl border flex items-center justify-between gap-3"
                    style={{
                      backgroundColor: tokens.surfaceAlt,
                      borderColor: tokens.border,
                    }}
                  >
                    <div>
                      <div className="font-bold">
                        {t.leaderboard.rank2To3SupporterTitle}
                      </div>
                      <div className="text-[11px] opacity-80">
                        {t.leaderboard.rank2To3SupporterSub}
                      </div>
                    </div>
                    <div className="font-bold" style={{ color: tokens.accent }}>
                      {t.leaderboard.rank2To3SupporterReward}
                    </div>
                  </div>

                  <div
                    className="p-3 rounded-xl border flex items-center justify-between gap-3"
                    style={{
                      backgroundColor: tokens.surfaceAlt,
                      borderColor: tokens.border,
                    }}
                  >
                    <div>
                      <div className="font-bold">
                        {t.leaderboard.rank4To10SupporterTitle}
                      </div>
                      <div className="text-[11px] opacity-80">
                        {t.leaderboard.rank4To10SupporterSub}
                      </div>
                    </div>
                    <div className="font-bold" style={{ color: tokens.accent }}>
                      {t.leaderboard.rank4To10SupporterReward}
                    </div>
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
