"use client";

import React, { useEffect, useState } from "react";
import Link from "next/link";
import { useParams, useRouter } from "next/navigation";
import {
  ArrowLeft,
  UserPlus,
  UserCheck,
  Award,
  Trophy,
  Users,
  Coins,
  Camera,
  Music2,
  BookOpen,
  AtSign,
  Globe,
  Sparkles,
  CheckCircle2,
} from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/layout/app-shell";
import { ProfileBadgeCard } from "@/components/shared/badge-chip";
import { ProfileBannerHero } from "@/components/shared/profile-banner-hero";
import { SeriesCard } from "@/components/shared/series-card";
import {
  apiDelete,
  apiGet,
  apiPost,
  getCached,
  invalidateApiCache,
  resolveMediaUrl,
} from "@/lib/api-client";
import { useAuthStore } from "@/lib/auth-store";
import {
  cleanPublicHandle,
  formatAuthorTierLabel,
  getAuthorTierStyle,
} from "@/lib/badge-tier-visuals";
import { useThemeStore } from "@/lib/theme-store";
import { useTranslation } from "@/lib/use-translation";

export default function AuthorPublicProfilePage() {
  const params = useParams();
  const router = useRouter();
  const authorId = Number(params?.id);
  const { user, refreshProfile } = useAuthStore();
  const tokens = useThemeStore((s) => s.tokens);
  const { t, tr, locale, formatNumber } = useTranslation();

  const cached = getCached(`reader/author/${authorId}/profile`);
  const [profile, setProfile] = useState<any>(() => cached?.data ?? null);
  const [isFollowing, setIsFollowing] = useState<boolean>(
    Boolean(cached?.data?.is_following)
  );
  const [followersCount, setFollowersCount] = useState<number>(
    Number(cached?.data?.followers_count ?? 0)
  );
  const [isLoading, setIsLoading] = useState<boolean>(!cached?.data);
  const [showTipModal, setShowTipModal] = useState(false);
  const [tipAmount, setTipAmount] = useState(5);
  const [tipMessage, setTipMessage] = useState("");
  const [isSendingTip, setIsSendingTip] = useState(false);
  const [isUploadingBanner, setIsUploadingBanner] = useState(false);

  const reloadAuthorProfile = async () => {
    if (!authorId) return;
    const res = await apiGet(`reader/author/${authorId}/profile`, undefined, {
      forceRefresh: true,
    });
    if (res.success && res.data) {
      setProfile(res.data);
      setIsFollowing(Boolean(res.data.is_following));
      setFollowersCount(
        Number(
          res.data.followers_count ??
            res.data.author?.followers_count ??
            0
        ) || 0
      );
    }
  };

  const handleAuthorBannerSelect = async (file: File) => {
    setIsUploadingBanner(true);
    try {
      const form = new FormData();
      form.append("profile_role", "author");
      form.append("banner", file);
      const res = await apiPost("user/profile/banner", form);
      if (res.success) {
        toast.success(tr("Author banner updated!", "Banner Author berhasil diperbarui!"));
        invalidateApiCache(`reader/author/${authorId}/profile`);
        await reloadAuthorProfile();
        await refreshProfile();
      } else {
        toast.error(res.message || tr("Failed to upload banner", "Gagal mengunggah banner"));
      }
    } finally {
      setIsUploadingBanner(false);
    }
  };

  const handleAuthorBannerRemove = async () => {
    setIsUploadingBanner(true);
    try {
      const res = await apiDelete("user/profile/banner?profile_role=author");
      if (res.success) {
        toast.success(tr("Author banner removed", "Banner Author berhasil dihapus"));
        invalidateApiCache(`reader/author/${authorId}/profile`);
        await reloadAuthorProfile();
        await refreshProfile();
      } else {
        toast.error(res.message || tr("Failed to remove banner", "Gagal menghapus banner"));
      }
    } finally {
      setIsUploadingBanner(false);
    }
  };

  useEffect(() => {
    if (!authorId) return;
    let mounted = true;
    apiGet(`reader/author/${authorId}/profile`, undefined, {
      forceRefresh: true,
    }).then((res) => {
      if (!mounted) return;
      if (res.success && res.data) {
        setProfile(res.data);
        setIsFollowing(Boolean(res.data.is_following));
        setFollowersCount(
          Number(
            res.data.followers_count ??
              res.data.author?.followers_count ??
              0
          )
        );
      }
      setIsLoading(false);
    });
    return () => {
      mounted = false;
    };
  }, [authorId, locale]);

  const handleToggleFollow = async () => {
    if (!user) {
      toast.info(t.publicAuthorProfile.loginToFollowToast);
      return;
    }
    if (user.role === "author") {
      toast.error(t.publicAuthorProfile.readerOnlyFollowToast);
      return;
    }
    const prev = isFollowing;
    setIsFollowing(!prev);
    setFollowersCount((c) => (prev ? Math.max(0, c - 1) : c + 1));
    const res = await apiPost(`reader/follow/${authorId}/toggle`, {});
    if (!res.success) {
      setIsFollowing(prev);
      setFollowersCount((c) => (prev ? c + 1 : Math.max(0, c - 1)));
      toast.error(res.message);
    }
  };

  const handleSendTip = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!user) {
      toast.info(t.publicAuthorProfile.loginToTipToast);
      return;
    }
    const currentCoins = Number(user?.coins ?? user?.coin_balance ?? 0);
    if (tipAmount > currentCoins) {
      toast.error(
        t.publicAuthorProfile.insufficientCoinsToast(currentCoins, tipAmount)
      );
      return;
    }
    setIsSendingTip(true);
    try {
      const res = await apiPost("wallet/tip", {
        author_id: Number(authorId),
        amount: Number(tipAmount),
        message: tipMessage.trim(),
      });
      if (res.success) {
        toast.success(t.publicAuthorProfile.tipSentToast(tipAmount));
        setShowTipModal(false);
        setTipMessage("");
        await refreshProfile();
        const refreshed = await apiGet(`reader/author/${authorId}/profile`, undefined, {
          forceRefresh: true,
        });
        if (refreshed.success && refreshed.data) {
          setProfile(refreshed.data);
        }
      } else {
        toast.error(res.message || t.publicAuthorProfile.tipFailedToast);
      }
    } finally {
      setIsSendingTip(false);
    }
  };

  const author = profile?.author ?? profile?.user ?? profile ?? {};
  const seriesList: any[] = Array.isArray(profile?.series)
    ? profile.series
    : [];
  const topSupporters: any[] = Array.isArray(profile?.top_supporters)
    ? profile.top_supporters
    : [];
  const authorBadges: any[] = Array.isArray(profile?.badges)
    ? profile.badges
    : [];
  const banner = resolveMediaUrl(
    author.author_banner_url || author.banner_url || profile?.banner_url
  );
  const avatar = resolveMediaUrl(
    author.author_avatar_url || author.avatar_url || profile?.avatar_url
  );
  const name =
    author.pen_name ||
    author.display_name ||
    author.name ||
    author.username ||
    t.common.creatorAltverse;
  const authorHandle = cleanPublicHandle(author.username);
  const tierStyle = getAuthorTierStyle(author.author_tier);
  const isAuthorPro = Boolean(author.is_author_pro);
  const isVerified = Boolean(author.is_verified);
  const isSelf = Boolean(profile?.is_self) || (Boolean(user?.id) && Number(user?.id) === authorId);
  const canCustomizeBanner =
    typeof author.can_customize_banner === "boolean"
      ? author.can_customize_banner
      : author.can_customize_banner === 1 ||
        isAuthorPro ||
        (typeof author.author_tier === "string" &&
          author.author_tier.toLowerCase() !== "bronze");
  const totalViews = Number(profile?.total_views ?? author.total_views ?? 0) || 0;

  return (
    <AppShell>
      <div className="space-y-6 max-w-5xl mx-auto">
        {isLoading && !profile ? (
          <div
            style={{ backgroundColor: tokens.surface }}
            className="h-72 rounded-2xl animate-pulse"
          />
        ) : (
          <>
            {/* TikTok-Style Full-Bleed Author Banner & Header */}
            <ProfileBannerHero
              bannerUrl={banner}
              avatarUrl={avatar}
              displayName={name}
              avatarRingColor={author.author_tier ? tierStyle.badgeBorder : tokens.accent}
              isSelf={isSelf}
              canCustomizeBanner={canCustomizeBanner}
              bannerLockInfo={{
                role: "author",
                authorTier: author.author_tier,
              }}
              isUploadingBanner={isUploadingBanner}
              onBannerSelect={handleAuthorBannerSelect}
              onBannerRemove={handleAuthorBannerRemove}
              topLeftSlot={
                <button
                  type="button"
                  onClick={() => router.back()}
                  className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-full text-xs font-bold text-white bg-black/45 hover:bg-black/65 backdrop-blur-md border border-white/15 transition cursor-pointer"
                >
                  <ArrowLeft className="w-3.5 h-3.5" />
                  <span>{t.publicAuthorProfile.back}</span>
                </button>
              }
              identitySlot={
                <div className="space-y-0.5 min-w-0">
                  <div className="flex items-center gap-1.5 flex-wrap">
                    <h1 className="font-display text-xl sm:text-2xl font-extrabold leading-tight break-words">
                      {name}
                    </h1>
                    {isVerified && (
                      <span
                        title={tr("Verified Popular Creator", "Kreator Popular Terverifikasi")}
                        className="inline-flex items-center text-violet-400 shrink-0"
                      >
                        <CheckCircle2 className="w-4 h-4" />
                      </span>
                    )}
                  </div>
                  {authorHandle && (
                    <p
                      style={{ color: tokens.textSecondary }}
                      className="text-xs font-mono truncate"
                    >
                      @{authorHandle}
                    </p>
                  )}
                </div>
              }
              pillsSlot={
                <>
                  {author.author_tier && (
                    <span
                      style={{
                        backgroundColor: tierStyle.badgeBg,
                        borderColor: tierStyle.badgeBorder,
                        color: tierStyle.badgeText,
                      }}
                      className="px-2.5 py-0.5 rounded-full border text-[10px] font-extrabold uppercase tracking-wider inline-flex items-center gap-1"
                    >
                      <Award className="w-3 h-3" style={{ color: tierStyle.iconColor }} />
                      <span>{formatAuthorTierLabel(author.author_tier, tr)}</span>
                    </span>
                  )}
                  {isAuthorPro && (
                    <span className="px-2.5 py-0.5 rounded-full border border-rose-500/45 bg-rose-500/15 text-rose-300 text-[10px] font-extrabold uppercase tracking-wider inline-flex items-center gap-1">
                      <Sparkles className="w-3 h-3 text-rose-400" />
                      <span>Author Pro</span>
                    </span>
                  )}
                </>
              }
              stats={[
                {
                  value: formatNumber(followersCount),
                  label: t.publicAuthorProfile.followersLabel,
                  href: isSelf && user?.role === "author" ? "/activity?tab=followers" : undefined,
                },
                {
                  value: formatNumber(seriesList.length),
                  label: t.publicAuthorProfile.worksLabel,
                },
                {
                  value: formatNumber(totalViews),
                  label: t.publicAuthorProfile.totalViewsLabel,
                  accent: true,
                },
              ]}
            >
              {/* Action Buttons Row */}
              {isSelf ? (
                <div
                  className={`grid ${
                    user?.role === "author" ? "grid-cols-2" : "grid-cols-1"
                  } sm:flex sm:flex-wrap items-center gap-2`}
                >
                  <Link
                    href="/profile"
                    className="pop-btn-outline px-4 py-2.5 text-xs inline-flex items-center justify-center gap-1.5 whitespace-nowrap"
                  >
                    <span>{tr("Edit Profile", "Edit Profil")}</span>
                  </Link>
                  {user?.role === "author" && (
                    <>
                      <Link
                        href="/author/dashboard"
                        className="pop-btn-primary px-4 py-2.5 text-xs inline-flex items-center justify-center gap-1.5 whitespace-nowrap"
                      >
                        <span>{tr("Author Dashboard", "Dashboard Author")}</span>
                      </Link>
                      <button
                        type="button"
                        onClick={() => router.push("/activity?tab=followers")}
                        className="col-span-2 sm:col-span-1 pop-btn-outline px-4 py-2.5 text-xs inline-flex items-center justify-center gap-1.5 cursor-pointer whitespace-nowrap"
                      >
                        <Users className="w-4 h-4 shrink-0" style={{ color: tokens.accent }} />
                        <span>
                          {t.publicAuthorProfile.manageFollowersPrefix} ({formatNumber(followersCount)})
                        </span>
                      </button>
                    </>
                  )}
                </div>
              ) : (
                <div className="grid grid-cols-2 sm:flex sm:flex-wrap items-center gap-2">
                  {user?.role === "author" ? (
                    <span
                      style={{
                        backgroundColor: tokens.surfaceAlt,
                        borderColor: tokens.border,
                        color: tokens.textSecondary,
                      }}
                      className="px-3 py-2.5 rounded-xl border text-[11px] font-bold text-center flex items-center justify-center"
                    >
                      {t.publicAuthorProfile.authorModeFollowHint}
                    </span>
                  ) : (
                    <button
                      onClick={handleToggleFollow}
                      className="pop-btn-primary px-5 py-2.5 text-xs inline-flex items-center justify-center gap-2 cursor-pointer whitespace-nowrap"
                    >
                      {isFollowing ? (
                        <>
                          <UserCheck className="w-4 h-4 shrink-0" />
                          <span>{t.publicAuthorProfile.followingBtn}</span>
                        </>
                      ) : (
                        <>
                          <UserPlus className="w-4 h-4 shrink-0" />
                          <span>{t.publicAuthorProfile.followCreatorBtn}</span>
                        </>
                      )}
                    </button>
                  )}
                  <button
                    type="button"
                    onClick={() => {
                      if (!user) {
                        toast.info(t.publicAuthorProfile.loginToTipToast);
                        return;
                      }
                      setShowTipModal(true);
                    }}
                    style={{
                      backgroundColor: tokens.surfaceAlt,
                      borderColor: tokens.border,
                    }}
                    className="px-4 py-2.5 rounded-xl border-[1.5px] text-xs font-extrabold inline-flex items-center justify-center gap-1.5 cursor-pointer hover:opacity-90 whitespace-nowrap"
                  >
                    <Coins className="w-4 h-4 text-amber-500 shrink-0" />
                    <span>{t.publicAuthorProfile.tipCoinsBtn}</span>
                  </button>
                </div>
              )}

              {author.bio && (
                <p
                  style={{ color: tokens.textSecondary }}
                  className="text-xs sm:text-sm leading-relaxed"
                >
                  {author.bio}
                </p>
              )}

              {(() => {
                const rawLinks = author.author_social_links ?? author.social_links;
                let parsed: Record<string, any> = {};
                if (typeof rawLinks === "string" && rawLinks.trim()) {
                  try {
                    parsed = JSON.parse(rawLinks);
                  } catch {
                    parsed = {};
                  }
                } else if (rawLinks && typeof rawLinks === "object") {
                  parsed = rawLinks;
                }
                const getVisibleUrl = (key: string): string => {
                  const entry = parsed[key];
                  if (!entry) return "";
                  if (typeof entry === "string") return entry.trim();
                  if (typeof entry === "object") {
                    if (entry.is_visible === false || entry.is_visible === "false") {
                      return "";
                    }
                    return String(entry.url ?? "").trim();
                  }
                  return "";
                };
                const items = [
                  { key: "instagram", label: "IG", icon: Camera, url: getVisibleUrl("instagram") },
                  { key: "tiktok", label: "TikTok", icon: Music2, url: getVisibleUrl("tiktok") },
                  { key: "wattpad", label: "Wattpad", icon: BookOpen, url: getVisibleUrl("wattpad") },
                  { key: "twitter", label: "X", icon: AtSign, url: getVisibleUrl("twitter") },
                  { key: "website", label: "Web", icon: Globe, url: getVisibleUrl("website") },
                ].filter((item) => item.url.length > 0);

                if (items.length === 0) return null;

                return (
                  <div className="flex flex-wrap items-center gap-2">
                    {items.map((item) => {
                      const Icon = item.icon;
                      const href = item.url.startsWith("http") ? item.url : `https://${item.url}`;
                      return (
                        <a
                          key={item.key}
                          href={href}
                          target="_blank"
                          rel="noopener noreferrer"
                          style={{
                            backgroundColor: tokens.surfaceAlt,
                            borderColor: tokens.border,
                          }}
                          className="px-3 py-1.5 rounded-xl border text-xs font-bold inline-flex items-center gap-1.5 hover:opacity-85 transition"
                        >
                          <Icon className="w-3.5 h-3.5" style={{ color: tokens.accent }} />
                          <span>{item.label}</span>
                        </a>
                      );
                    })}
                  </div>
                );
              })()}

              {/* Creator Achievements & Badges */}
              {authorBadges.length > 0 && (
                <div
                  className="space-y-3 pt-4 border-t"
                  style={{ borderColor: tokens.border }}
                >
                  <div className="text-xs font-extrabold flex items-center gap-1.5">
                    <Award style={{ color: tokens.accent }} className="w-4 h-4" />
                    <span>{tr("Achievements & Badges", "Pencapaian & Badge")}</span>
                  </div>
                  <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-2.5">
                    {authorBadges.map((b: any, i: number) => (
                      <ProfileBadgeCard key={b.id ?? i} badge={b} />
                    ))}
                  </div>
                </div>
              )}
            </ProfileBannerHero>

            {/* Top Supporters Podium */}
            {topSupporters.length > 0 && (
              <div className="pop-card p-5 space-y-3">
                <h2 className="font-display font-extrabold text-sm flex items-center gap-2">
                  <Trophy className="w-4 h-4 text-amber-400" />
                  <span>{t.publicAuthorProfile.topSupportersTitle}</span>
                </h2>
                <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
                  {topSupporters.slice(0, 6).map((sup: any, idx: number) => {
                    const u = sup.user ?? sup;
                    return (
                      <div
                        key={u.id ?? idx}
                        style={{
                          backgroundColor: tokens.surfaceAlt,
                          borderColor: tokens.border,
                        }}
                        className="p-3 rounded-xl border flex items-center justify-between text-xs"
                      >
                        <span className="font-bold truncate">
                          #{idx + 1}{" "}
                          {u.display_name || u.name || u.username || tr("Reader", "Pembaca")}
                        </span>
                        <span className="font-extrabold text-amber-400">
                          {formatNumber(
                            sup.total_coins ?? sup.total_spend ?? sup.amount ?? 0
                          )}{" "}
                          {t.common.coins}
                        </span>
                      </div>
                    );
                  })}
                </div>
              </div>
            )}

            {/* Published Series Grid */}
            <div className="space-y-3">
              <h2 className="font-display text-lg font-extrabold">
                {t.publicAuthorProfile.worksByPrefix} {name}
              </h2>
              {seriesList.length === 0 ? (
                <div className="pop-card p-8 text-center text-xs">
                  {t.publicAuthorProfile.emptyWorks}
                </div>
              ) : (
                <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 lg:grid-cols-5 gap-4">
                  {seriesList.map((s: any) => (
                    <SeriesCard key={s.id} series={s} />
                  ))}
                </div>
              )}
            </div>
          </>
        )}
      </div>

      {showTipModal && (
        <div className="fixed inset-0 z-50 bg-black/60 flex items-center justify-center p-4">
          <form
            onSubmit={handleSendTip}
            style={{ backgroundColor: tokens.surface }}
            className="pop-card max-w-sm w-full p-5 space-y-4"
          >
            <h3 className="font-display font-extrabold text-base flex items-center gap-2">
              <Coins className="w-5 h-5 text-amber-400" />
              <span>
                {t.publicAuthorProfile.tipModalTitlePrefix} {name}
              </span>
            </h3>
            {(() => {
              const userCoins = Number(user?.coins ?? user?.coin_balance ?? 0);
              const enough = userCoins >= tipAmount;
              return (
                <>
                  <div
                    style={{
                      backgroundColor: tokens.surfaceAlt,
                      borderColor: tokens.border,
                    }}
                    className="px-3 py-2 rounded-xl border flex items-center justify-between text-xs"
                  >
                    <span style={{ color: tokens.textSecondary }}>
                      {t.publicAuthorProfile.yourCoinBalance}
                    </span>
                    <strong className="text-amber-400">
                      {formatNumber(userCoins)} {t.common.coins}
                    </strong>
                  </div>
                  <div className="flex flex-wrap gap-2">
                    {[5, 10, 25, 50, 100].map((amt) => (
                      <button
                        type="button"
                        key={amt}
                        onClick={() => setTipAmount(amt)}
                        className={`px-3 py-1.5 rounded-xl text-xs font-extrabold border cursor-pointer ${
                          tipAmount === amt ? "bg-amber-500 text-zinc-950 border-amber-500" : ""
                        }`}
                      >
                        {formatNumber(amt)} {t.common.coins}
                      </button>
                    ))}
                  </div>
                  {!enough && (
                    <div className="p-2.5 rounded-xl border border-rose-500/40 bg-rose-500/10 text-[11px] space-y-1.5">
                      <p className="font-bold text-rose-400">
                        {t.publicAuthorProfile.insufficientCoinsPrefix} ({formatNumber(userCoins)} &lt; {formatNumber(tipAmount)} {t.common.coins}).
                      </p>
                      <Link
                        href="/wallet"
                        className="inline-block font-extrabold underline text-amber-400"
                      >
                        {t.publicAuthorProfile.topupInWalletLink}
                      </Link>
                    </div>
                  )}
                </>
              );
            })()}
            <textarea
              value={tipMessage}
              onChange={(e) => setTipMessage(e.target.value)}
              rows={2}
              placeholder={t.publicAuthorProfile.tipMessagePlaceholder}
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
              }}
              className="w-full p-2.5 rounded-xl border text-xs outline-none"
            />
            <div className="flex justify-end gap-2">
              <button
                type="button"
                onClick={() => setShowTipModal(false)}
                className="pop-btn-outline px-4 py-2 text-xs cursor-pointer"
              >
                {t.publicAuthorProfile.cancel}
              </button>
              <button
                type="submit"
                disabled={isSendingTip || Number(user?.coins ?? user?.coin_balance ?? 0) < tipAmount}
                className="pop-btn-primary px-4 py-2 text-xs cursor-pointer disabled:opacity-50"
              >
                {isSendingTip
                  ? t.publicAuthorProfile.sending
                  : `${t.publicAuthorProfile.sendCoinsPrefix} ${formatNumber(tipAmount)} ${t.common.coins}`}
              </button>
            </div>
          </form>
        </div>
      )}
    </AppShell>
  );
}

