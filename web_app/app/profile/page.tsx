"use client";

import React, { useEffect, useState } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import {
  User,
  Wallet,
  Target,
  Award,
  Bell,
  Settings,
  ArrowLeftRight,
  Camera,
  Save,
  LogOut,
  Activity,
  Music2,
  BookOpen,
  AtSign,
  Globe,
  ShieldCheck,
  CheckCircle2,
  ChevronRight,
  ExternalLink,
  Users,
  ImagePlus,
  Trash2,
  Lock,
  Sparkles,
  Loader2,
} from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/layout/app-shell";
import GoogleSignInButton, {
  type GoogleAuthConfig,
} from "@/components/shared/google-sign-in-button";
import { ProfileBannerHero } from "@/components/shared/profile-banner-hero";
import { apiDelete, apiGet, apiPost, invalidateApiCache, resolveMediaUrl } from "@/lib/api-client";
import { useAuthStore } from "@/lib/auth-store";
import {
  cleanPublicHandle,
  formatAuthorTierLabel,
  getAuthorTierStyle,
  getBadgeTierStyle,
} from "@/lib/badge-tier-visuals";
import { translateServerMessage } from "@/lib/i18n";
import { useThemeStore } from "@/lib/theme-store";
import { useTranslation } from "@/lib/use-translation";

type SocialKey = "instagram" | "tiktok" | "wattpad" | "twitter" | "website";

interface SocialEntryState {
  url: string;
  is_visible: boolean;
}

function parseUserSocialLinks(raw: any): Record<SocialKey, SocialEntryState> {
  let obj: Record<string, any> = {};
  if (typeof raw === "string" && raw.trim()) {
    try {
      obj = JSON.parse(raw);
    } catch {
      obj = {};
    }
  } else if (raw && typeof raw === "object") {
    obj = raw;
  }
  const readKey = (k: SocialKey): SocialEntryState => {
    const val = obj[k];
    if (!val) return { url: "", is_visible: true };
    if (typeof val === "string") {
      return { url: val.trim(), is_visible: true };
    }
    if (typeof val === "object") {
      const url = String(val.url ?? "").trim();
      const vis =
        url.length === 0
          ? true
          : val.is_visible !== false && val.is_visible !== "false";
      return { url, is_visible: vis };
    }
    return { url: "", is_visible: true };
  };
  return {
    instagram: readKey("instagram"),
    tiktok: readKey("tiktok"),
    wattpad: readKey("wattpad"),
    twitter: readKey("twitter"),
    website: readKey("website"),
  };
}

export default function ProfilePage() {
  const router = useRouter();
  const { user, isInitialized, refreshProfile, switchRole, logout } = useAuthStore();
  const tokens = useThemeStore((s) => s.tokens);
  const { t, tr, locale, formatNumber } = useTranslation();

  const isAuthorRole = user?.role === "author";
  const [displayName, setDisplayName] = useState(
    isAuthorRole
      ? user?.pen_name || user?.display_name || user?.name || ""
      : user?.display_name || user?.name || ""
  );
  const [username, setUsername] = useState(user?.username || "");
  const [bio, setBio] = useState(
    isAuthorRole
      ? (user as any)?.author_bio ?? user?.bio ?? ""
      : user?.bio || ""
  );
  const [socialState, setSocialState] = useState<Record<SocialKey, SocialEntryState>>(() =>
    parseUserSocialLinks(
      user?.role === "author"
        ? (user as any)?.author_social_links ?? user?.social_links
        : user?.social_links
    )
  );
  const [avatarFile, setAvatarFile] = useState<File | null>(null);
  const [avatarPreviewUrl, setAvatarPreviewUrl] = useState<string | null>(null);
  const [isSaving, setIsSaving] = useState(false);
  const [isUploadingBanner, setIsUploadingBanner] = useState(false);
  const [bannerOverride, setBannerOverride] = useState<string | null | undefined>(undefined);

  useEffect(() => {
    if (!avatarFile) {
      setAvatarPreviewUrl(null);
      return;
    }
    const url = URL.createObjectURL(avatarFile);
    setAvatarPreviewUrl(url);
    return () => {
      URL.revokeObjectURL(url);
    };
  }, [avatarFile]);
  const [followingCount, setFollowingCount] = useState(0);
  const [followersCount, setFollowersCount] = useState(0);
  const [pinnedBadges, setPinnedBadges] = useState<any[]>([]);
  const [googleConfig, setGoogleConfig] = useState<GoogleAuthConfig | null>(null);
  const [googleLinkStatus, setGoogleLinkStatus] = useState<{
    linked: boolean;
    email?: string;
    loading: boolean;
  }>({ linked: false, loading: true });

  useEffect(() => {
    if (!user) return;
    setBannerOverride(undefined);
    if (user.role === "author") {
      setDisplayName(user.pen_name || user.display_name || user.name || "");
    } else {
      setDisplayName(user.display_name || user.name || "");
    }
    setUsername(user.username || "");
    setBio(
      user.role === "author"
        ? (user as any).author_bio ?? user.bio ?? ""
        : user.bio || ""
    );
    setSocialState(
      parseUserSocialLinks(
        user.role === "author"
          ? (user as any).author_social_links ?? user.social_links
          : user.social_links
      )
    );

    const endpoint = user.role === "author" ? "author/followers" : "reader/following";
    apiGet(endpoint).then((res) => {
      const list = Array.isArray(res.data)
        ? res.data
        : Array.isArray(res.data?.users)
        ? res.data.users
        : [];
      const count = Number(
        (res as any).pagination?.total ??
          (res as any).meta?.total ??
          list.length
      );
      if (user.role === "author") {
        setFollowersCount(count);
        setFollowingCount(0);
      } else {
        setFollowingCount(count);
        setFollowersCount(0);
      }
    });
    apiGet("wallet/badges", undefined, { forceRefresh: true }).then((bRes) => {
      if (!bRes.success) return;
      const list = Array.isArray(bRes.data)
        ? bRes.data
        : Array.isArray(bRes.data?.badges)
        ? bRes.data.badges
        : [];
      setPinnedBadges(
        list.filter((b: any) => Boolean(b.is_pinned ?? b.pinned))
      );
    });
    apiGet<GoogleAuthConfig>("auth/google/config", undefined, {
      forceRefresh: true,
    }).then((cfgRes) => {
      if (cfgRes.success && cfgRes.data) {
        setGoogleConfig(cfgRes.data);
      }
    });
    apiGet<{ linked?: boolean; email?: string }>(
      "auth/google/status",
      undefined,
      { forceRefresh: true }
    ).then((stRes) => {
      if (stRes.success && stRes.data) {
        setGoogleLinkStatus({
          linked: Boolean(stRes.data.linked),
          email:
            typeof stRes.data.email === "string"
              ? stRes.data.email
              : undefined,
          loading: false,
        });
      } else {
        setGoogleLinkStatus((prev) => ({ ...prev, loading: false }));
      }
    });
  }, [user, locale]);

  const handleBannerUpload = async (file: File) => {
    if (!user) return;
    const role = user.role === "author" ? "author" : "reader";
    const previewUrl = URL.createObjectURL(file);
    setBannerOverride(previewUrl);
    setIsUploadingBanner(true);
    try {
      const form = new FormData();
      form.append("profile_role", role);
      form.append("banner", file);
      const res = await apiPost<{ banner_url?: string }>("user/profile/banner", form);
      if (res.success) {
        toast.success(
          role === "author"
            ? tr("Author banner updated!", "Banner Author berhasil diperbarui!")
            : tr("Reader banner updated!", "Banner Reader berhasil diperbarui!")
        );
        if (res.data?.banner_url) {
          setBannerOverride(resolveMediaUrl(res.data.banner_url));
        }
        URL.revokeObjectURL(previewUrl);
        invalidateApiCache(`reader/author/${user.id}/profile`);
        invalidateApiCache(`reader/profile/${user.id}`);
        await refreshProfile();
      } else {
        URL.revokeObjectURL(previewUrl);
        setBannerOverride(undefined);
        toast.error(res.message || tr("Failed to upload banner", "Gagal mengunggah banner"));
      }
    } finally {
      setIsUploadingBanner(false);
    }
  };

  const handleBannerRemove = async () => {
    if (!user) return;
    const role = user.role === "author" ? "author" : "reader";
    setIsUploadingBanner(true);
    try {
      const res = await apiDelete(`user/profile/banner?profile_role=${role}`);
      if (res.success) {
        setBannerOverride(null);
        toast.success(tr("Banner removed", "Banner berhasil dihapus"));
        invalidateApiCache(`reader/author/${user.id}/profile`);
        invalidateApiCache(`reader/profile/${user.id}`);
        await refreshProfile();
      } else {
        toast.error(res.message || tr("Failed to remove banner", "Gagal menghapus banner"));
      }
    } finally {
      setIsUploadingBanner(false);
    }
  };

  const handleSaveProfile = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!user) return;
    setIsSaving(true);
    try {
      const encodedSocial = JSON.stringify({
        instagram: {
          url: socialState.instagram.url.trim(),
          is_visible:
            socialState.instagram.is_visible &&
            socialState.instagram.url.trim().length > 0,
        },
        tiktok: {
          url: socialState.tiktok.url.trim(),
          is_visible:
            socialState.tiktok.is_visible &&
            socialState.tiktok.url.trim().length > 0,
        },
        wattpad: {
          url: socialState.wattpad.url.trim(),
          is_visible:
            socialState.wattpad.is_visible &&
            socialState.wattpad.url.trim().length > 0,
        },
        twitter: {
          url: socialState.twitter.url.trim(),
          is_visible:
            socialState.twitter.is_visible &&
            socialState.twitter.url.trim().length > 0,
        },
        website: {
          url: socialState.website.url.trim(),
          is_visible:
            socialState.website.is_visible &&
            socialState.website.url.trim().length > 0,
        },
      });

      const form = new FormData();
      if (user.role === "author") {
        form.append("profile_role", "author");
        form.append("pen_name", displayName.trim());
        form.append("author_bio", bio.trim());
      } else {
        form.append("profile_role", "reader");
        form.append("name", displayName.trim());
        form.append("display_name", displayName.trim());
        form.append("bio", bio.trim());
      }
      if (username.trim()) {
        form.append("username", username.trim().toLowerCase());
      }
      if (user.role === "author") {
        form.append("author_social_links", encodedSocial);
      } else {
        form.append("social_links", encodedSocial);
      }
      if (avatarFile) {
        form.append("avatar", avatarFile);
      }
      const res = await apiPost("auth/profile", form);
      if (res.success) {
        toast.success(
          user.role === "author"
            ? t.profile.authorProfileUpdatedToast
            : t.profile.readerProfileUpdatedToast
        );
        setAvatarFile(null);
        if (user?.id) {
          invalidateApiCache(`reader/author/${user.id}/profile`);
          invalidateApiCache(`reader/profile/${user.id}`);
        }
        await refreshProfile();
      } else {
        toast.error(res.message || t.profile.updateProfileFailedToast);
      }
    } finally {
      setIsSaving(false);
    }
  };

  if (!isInitialized) {
    return (
      <AppShell>
        <div className="pop-card p-10 text-center space-y-4 max-w-md mx-auto animate-pulse">
          <div className="w-16 h-16 mx-auto rounded-full bg-zinc-800" />
          <div className="h-4 w-40 mx-auto rounded bg-zinc-800" />
          <div className="h-3 w-56 mx-auto rounded bg-zinc-800" />
        </div>
      </AppShell>
    );
  }

  if (!user) {
    return (
      <AppShell>
        <div className="pop-card p-10 text-center space-y-4 max-w-md mx-auto">
          <User style={{ color: tokens.accent }} className="w-12 h-12 mx-auto" />
          <h1 className="font-display text-xl font-extrabold">
            {t.profile.guestTitle}
          </h1>
          <p style={{ color: tokens.textSecondary }} className="text-xs">
            {t.profile.guestSubtitle}
          </p>
          <div className="flex justify-center gap-3">
            <Link href="/login" className="pop-btn-primary px-6 py-2.5 text-xs">
              {t.profile.signIn}
            </Link>
            <Link
              href="/register"
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
              }}
              className="px-6 py-2.5 rounded-xl border text-xs font-bold"
            >
              {t.profile.signUpNew}
            </Link>
          </div>
        </div>
      </AppShell>
    );
  }

  const avatar = avatarPreviewUrl || resolveMediaUrl(user.avatar_url);
  const currentBanner =
    bannerOverride !== undefined
      ? bannerOverride
      : resolveMediaUrl(user.banner_url);
  const publicHandle = cleanPublicHandle(user.username);
  const activeRoleLabel =
    user.role === "author"
      ? tr("Creator", "Kreator")
      : tr("Reader", "Pembaca");
  const authorTierStyle = getAuthorTierStyle(user.author_tier);
  const readerLevel = Number(user.level ?? 1);
  const readerMinLevel = Number(user.reader_banner_min_level ?? 5);
  const isAuthorPro = Boolean(user.is_author_pro);
  const canCustomizeReaderBanner =
    typeof user.can_customize_reader_banner === "boolean"
      ? user.can_customize_reader_banner
      : readerLevel >= readerMinLevel;
  const canCustomizeAuthorBanner =
    typeof user.can_customize_author_banner === "boolean"
      ? user.can_customize_author_banner
      : isAuthorPro || (user.author_tier ? user.author_tier.toLowerCase() !== "bronze" : false);
  const canCustomizeBanner = isAuthorRole
    ? canCustomizeAuthorBanner
    : canCustomizeReaderBanner;
  const activeDisplayName =
    user.role === "author"
      ? user.pen_name || user.display_name || user.name || user.username || "User"
      : user.display_name || user.name || user.username || "User";

  return (
    <AppShell>
      <div className="space-y-6 max-w-4xl mx-auto">
        {/* TikTok-Style Immersive Profile Summary Hero */}
        <ProfileBannerHero
          bannerUrl={currentBanner}
          avatarUrl={avatar}
          displayName={activeDisplayName}
          avatarRingColor={
            isAuthorRole && user.author_tier ? authorTierStyle.badgeBorder : tokens.accent
          }
          onAvatarSelect={(file) => setAvatarFile(file)}
          isSelf
          canCustomizeBanner={canCustomizeBanner}
          bannerLockInfo={{
            role: isAuthorRole ? "author" : "reader",
            currentLevel: readerLevel,
            requiredLevel: readerMinLevel,
            authorTier: user.author_tier,
          }}
          isUploadingBanner={isUploadingBanner}
          onBannerSelect={handleBannerUpload}
          onBannerRemove={handleBannerRemove}
          topLeftSlot={
            <span className="px-2.5 py-1 rounded-full text-[10px] font-extrabold uppercase tracking-wide text-white bg-black/45 backdrop-blur-md border border-white/15">
              {activeRoleLabel}
            </span>
          }
          identitySlot={
            <div className="space-y-0.5 min-w-0">
              <h1 className="font-display text-xl sm:text-2xl font-extrabold leading-tight break-words">
                {activeDisplayName}
              </h1>
              <div
                style={{ color: tokens.textSecondary }}
                className="text-xs flex flex-wrap items-center gap-x-2 gap-y-0.5 min-w-0"
              >
                {publicHandle && (
                  <span className="font-semibold truncate">@{publicHandle}</span>
                )}
                {publicHandle && <span className="opacity-50">•</span>}
                <span className="truncate">{user.email}</span>
              </div>
            </div>
          }
          pillsSlot={
            <>
              {!isAuthorRole && (
                <span
                  style={{
                    backgroundColor: `${tokens.accent}22`,
                    borderColor: `${tokens.accent}66`,
                    color: tokens.accent,
                  }}
                  className="px-2.5 py-0.5 rounded-full border text-[10px] font-extrabold tracking-wide"
                >
                  Lv.{readerLevel}
                </span>
              )}
              {user.role !== "author" && user.has_author_profile && (
                <span className="px-2.5 py-0.5 rounded-full text-[10px] font-extrabold uppercase tracking-wide bg-amber-500/15 text-amber-400 border border-amber-500/35">
                  {tr("Also Creator", "Juga Kreator")}
                </span>
              )}
              {user.role === "author" && user.author_tier && (
                <span
                  style={{
                    backgroundColor: authorTierStyle.badgeBg,
                    borderColor: authorTierStyle.badgeBorder,
                    color: authorTierStyle.badgeText,
                  }}
                  className="px-2.5 py-0.5 rounded-full border text-[10px] font-extrabold uppercase tracking-wide inline-flex items-center gap-1"
                >
                  <Award className="w-3 h-3" style={{ color: authorTierStyle.iconColor }} />
                  <span>{formatAuthorTierLabel(user.author_tier, tr)}</span>
                </span>
              )}
              {isAuthorRole && isAuthorPro && (
                <span className="px-2.5 py-0.5 rounded-full border border-rose-500/45 bg-rose-500/15 text-rose-300 text-[10px] font-extrabold uppercase tracking-wide inline-flex items-center gap-1">
                  <Sparkles className="w-3 h-3 text-rose-400" />
                  <span>Author Pro</span>
                </span>
              )}
            </>
          }
          stats={
            user.role === "author"
              ? [
                  {
                    value: formatNumber(followersCount),
                    label: tr("Followers", "Pengikut"),
                    href: "/activity?tab=followers",
                  },
                  {
                    value: formatNumber(user.coins ?? user.coin_balance ?? 0),
                    label: t.common.coins,
                    href: "/wallet",
                    accent: true,
                  },
                ]
              : [
                  {
                    value: formatNumber(followingCount),
                    label: tr("Following", "Mengikuti"),
                    href: "/activity?tab=following",
                  },
                  {
                    value: formatNumber(user.exp_points ?? user.lifetime_xp ?? user.xp ?? 0),
                    label: t.common.xp,
                    href: "/missions",
                    accent: true,
                  },
                  {
                    value: formatNumber(user.coins ?? user.coin_balance ?? 0),
                    label: t.common.coins,
                    href: "/wallet",
                  },
                ]
          }
        >
          {user.bio && (
            <p
              style={{ color: tokens.textSecondary }}
              className="text-xs sm:text-sm line-clamp-3 leading-relaxed"
            >
              {user.bio}
            </p>
          )}

          {(() => {
            const items = [
              { key: "instagram" as const, label: "IG", icon: Camera },
              { key: "tiktok" as const, label: "TikTok", icon: Music2 },
              { key: "wattpad" as const, label: "Wattpad", icon: BookOpen },
              { key: "twitter" as const, label: "X", icon: AtSign },
              { key: "website" as const, label: "Web", icon: Globe },
            ].filter(
              (item) =>
                socialState[item.key].is_visible &&
                socialState[item.key].url.trim().length > 0
            );
            if (items.length === 0) return null;
            return (
              <div className="flex flex-wrap items-center gap-1.5">
                {items.map((item) => {
                  const Icon = item.icon;
                  const rawUrl = socialState[item.key].url.trim();
                  const href = rawUrl.startsWith("http")
                    ? rawUrl
                    : `https://${rawUrl}`;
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
                      className="px-2.5 py-1 rounded-lg border text-[11px] font-bold inline-flex items-center gap-1 hover:opacity-85 transition"
                    >
                      <Icon className="w-3 h-3" style={{ color: tokens.accent }} />
                      <span>{item.label}</span>
                    </a>
                  );
                })}
              </div>
            );
          })()}

          {pinnedBadges.length > 0 && (
            <div className="flex flex-wrap items-center gap-1.5">
              {pinnedBadges.slice(0, 4).map((pb: any, idx: number) => {
                const meta = pb.badge ?? pb;
                const tierStyle = getBadgeTierStyle(pb.tier ?? meta.tier);
                const badgeName = translateServerMessage(meta.name, locale) || meta.name || "Badge";
                const badgeDesc = translateServerMessage(meta.description, locale) || meta.description || badgeName;
                return (
                  <Link
                    key={meta.id ?? pb.id ?? idx}
                    href="/badges"
                    style={{
                      backgroundColor: tierStyle.badgeBg,
                      borderColor: tierStyle.badgeBorder,
                      color: tierStyle.badgeText,
                    }}
                    className="px-2.5 py-0.5 rounded-full border text-[10px] font-extrabold inline-flex items-center gap-1 hover:opacity-85 transition"
                    title={badgeDesc}
                  >
                    <Award style={{ color: tierStyle.iconColor }} className="w-3 h-3 shrink-0" />
                    <span className="truncate max-w-[160px]">{badgeName}</span>
                  </Link>
                );
              })}
            </div>
          )}

          {/* Clean Action Footer Strip */}
          <div
            style={{ borderColor: tokens.border }}
            className="pt-4 border-t flex flex-col sm:flex-row sm:items-center justify-between gap-3"
          >
            <div className="grid grid-cols-1 xs:grid-cols-2 sm:flex sm:flex-wrap items-center gap-2">
              {user.role === "author" ? (
                <>
                  <Link
                    href="/activity?tab=followers"
                    style={{
                      backgroundColor: tokens.surfaceAlt,
                      borderColor: tokens.border,
                    }}
                    className="px-3 py-2 rounded-xl border text-xs font-bold inline-flex items-center justify-between sm:justify-start gap-2 hover:opacity-85 transition"
                  >
                    <span className="inline-flex items-center gap-1.5 whitespace-nowrap">
                      <Users className="w-3.5 h-3.5 shrink-0" style={{ color: tokens.accent }} />
                      <strong>{formatNumber(followersCount)}</strong>
                      <span>{tr("Followers", "Pengikut")}</span>
                    </span>
                    <ChevronRight className="w-3.5 h-3.5 opacity-60 shrink-0" />
                  </Link>
                  <Link
                    href={`/author-profile/${user.id}`}
                    style={{
                      backgroundColor: tokens.surfaceAlt,
                      borderColor: tokens.border,
                      color: tokens.accent,
                    }}
                    className="px-3 py-2 rounded-xl border text-xs font-bold inline-flex items-center justify-between sm:justify-start gap-2 hover:opacity-85 transition"
                  >
                    <span className="whitespace-nowrap">
                      {tr("Public Creator Profile", "Profil Publik Kreator")}
                    </span>
                    <ExternalLink className="w-3.5 h-3.5 shrink-0" />
                  </Link>
                </>
              ) : (
                <>
                  <Link
                    href="/activity?tab=following"
                    style={{
                      backgroundColor: tokens.surfaceAlt,
                      borderColor: tokens.border,
                    }}
                    className="px-3 py-2 rounded-xl border text-xs font-bold inline-flex items-center justify-between sm:justify-start gap-2 hover:opacity-85 transition"
                  >
                    <span className="inline-flex items-center gap-1.5 whitespace-nowrap">
                      <Users className="w-3.5 h-3.5 shrink-0" style={{ color: tokens.accent }} />
                      <strong>{formatNumber(followingCount)}</strong>
                      <span>{tr("Followed Creators", "Kreator Diikuti")}</span>
                    </span>
                    <ChevronRight className="w-3.5 h-3.5 opacity-60 shrink-0" />
                  </Link>
                  <Link
                    href={`/u/${user.id}`}
                    style={{
                      backgroundColor: tokens.surfaceAlt,
                      borderColor: tokens.border,
                      color: tokens.accent,
                    }}
                    className="px-3 py-2 rounded-xl border text-xs font-bold inline-flex items-center justify-between sm:justify-start gap-2 hover:opacity-85 transition"
                  >
                    <span className="whitespace-nowrap">
                      {tr("Public Reader Profile", "Profil Publik Pembaca")}
                    </span>
                    <ExternalLink className="w-3.5 h-3.5 shrink-0" />
                  </Link>
                </>
              )}
            </div>

            <button
              onClick={async () => {
                const target = user.role === "author" ? "reader" : "author";
                const res = await switchRole(target);
                if (res.success) {
                  toast.success(res.message);
                  router.push(target === "author" ? "/author/dashboard" : "/");
                } else {
                  toast.error(res.message);
                }
              }}
              className="pop-btn-primary w-full sm:w-auto justify-center px-4 py-2.5 text-xs flex items-center gap-2 cursor-pointer shrink-0"
            >
              <ArrowLeftRight className="w-4 h-4 shrink-0" />
              <span className="whitespace-nowrap">
                {user.role === "author"
                  ? t.profile.switchToReaderMode
                  : t.profile.switchToAuthorMode}
              </span>
            </button>
          </div>
        </ProfileBannerHero>

        {/* Quick Feature Grid */}
        <div className="grid grid-cols-2 sm:grid-cols-3 gap-3.5">
          <Link
            href="/wallet"
            className="pop-card p-4 flex items-center gap-3 hover:opacity-90"
          >
            <Wallet className="w-5 h-5 text-amber-400" />
            <div>
              <div className="text-xs font-extrabold">{t.profile.walletCardTitle}</div>
              <div style={{ color: tokens.textSecondary }} className="text-[11px]">
                {formatNumber(user.coins ?? user.coin_balance ?? 0)} {t.common.coins}
              </div>
            </div>
          </Link>

          <Link
            href="/missions"
            className="pop-card p-4 flex items-center gap-3 hover:opacity-90"
          >
            <Target style={{ color: tokens.accent }} className="w-5 h-5" />
            <div>
              <div className="text-xs font-extrabold">{t.profile.missionsCardTitle}</div>
              <div style={{ color: tokens.textSecondary }} className="text-[11px]">
                {formatNumber(user.exp_points ?? user.lifetime_xp ?? user.xp ?? 0)} {t.common.xp}
              </div>
            </div>
          </Link>

          <Link
            href="/badges"
            className="pop-card p-4 flex items-center gap-3 hover:opacity-90"
          >
            <Award className="w-5 h-5 text-emerald-400" />
            <div>
              <div className="text-xs font-extrabold">{t.profile.badgesCardTitle}</div>
              <div style={{ color: tokens.textSecondary }} className="text-[11px]">
                {t.profile.badgesCardSub}
              </div>
            </div>
          </Link>

          <Link
            href="/activity"
            className="pop-card p-4 flex items-center gap-3 hover:opacity-90"
          >
            <Activity className="w-5 h-5 text-sky-400" />
            <div>
              <div className="text-xs font-extrabold">{t.profile.activityCardTitle}</div>
              <div style={{ color: tokens.textSecondary }} className="text-[11px]">
                {t.profile.activityCardSub}
              </div>
            </div>
          </Link>

          <Link
            href="/notifications"
            className="pop-card p-4 flex items-center gap-3 hover:opacity-90"
          >
            <Bell className="w-5 h-5 text-pink-400" />
            <div>
              <div className="text-xs font-extrabold">{t.profile.notificationsCardTitle}</div>
              <div style={{ color: tokens.textSecondary }} className="text-[11px]">
                {t.profile.notificationsCardSub}
              </div>
            </div>
          </Link>

          <Link
            href="/settings"
            className="pop-card p-4 flex items-center gap-3 hover:opacity-90"
          >
            <Settings style={{ color: tokens.accent }} className="w-5 h-5" />
            <div>
              <div className="text-xs font-extrabold">{t.profile.settingsCardTitle}</div>
              <div style={{ color: tokens.textSecondary }} className="text-[11px]">
                {t.profile.settingsCardSub}
              </div>
            </div>
          </Link>

          <Link
            href="/author/pro"
            className="pop-card p-4 flex items-center gap-3 hover:opacity-90 sm:col-span-3"
          >
            <Sparkles className="w-5 h-5 text-amber-400 shrink-0" />
            <div className="min-w-0 flex-1">
              <div className="text-xs font-extrabold">
                {user.is_author_pro
                  ? tr("Author Pro Active", "Author Pro Aktif")
                  : tr("Upgrade to Author Pro", "Upgrade ke Author Pro")}
              </div>
              <div style={{ color: tokens.textSecondary }} className="text-[11px]">
                {tr(
                  "Unlimited scenes, custom call audio, extended analytics, and creator perks",
                  "Adegan tanpa batas, audio panggilan kustom, analitik lengkap, dan benefit kreator",
                )}
              </div>
            </div>
            <ChevronRight className="w-4 h-4 shrink-0 opacity-60" />
          </Link>
        </div>

        {/* Edit Profile Form */}
        <form onSubmit={handleSaveProfile} className="pop-card p-6 space-y-4">
          <div className="space-y-0.5">
            <h2 className="font-display font-extrabold text-base">
              {user.role === "author"
                ? t.profile.editAuthorTitle
                : t.profile.editReaderTitle}
            </h2>
            <p style={{ color: tokens.textSecondary }} className="text-xs">
              {user.role === "author"
                ? t.profile.editAuthorSubtitle
                : t.profile.editReaderSubtitle}
            </p>
          </div>

          {/* Profile Banner Management Panel (Role-Isolated: Author vs Reader) */}
          <div
            style={{
              backgroundColor: tokens.surfaceAlt,
              borderColor: tokens.border,
            }}
            className="p-4 rounded-2xl border space-y-3"
          >
            <div className="flex items-center justify-between gap-2">
              <div>
                <div className="text-xs font-extrabold">
                  {isAuthorRole
                    ? tr("Creator Profile Banner", "Banner Profil Kreator")
                    : tr("Reader Profile Banner", "Banner Profil Pembaca")}
                </div>
                <p style={{ color: tokens.textSecondary }} className="text-[11px]">
                  {isAuthorRole
                    ? tr(
                        "Displayed behind your Author profile header (separate from Reader banner).",
                        "Tampil di belakang header profil Author (terpisah dari banner Reader)."
                      )
                    : tr(
                        "Displayed behind your Reader profile header (separate from Author banner).",
                        "Tampil di belakang header profil Reader (terpisah dari banner Author)."
                      )}
                </p>
              </div>
              {!canCustomizeBanner && (
                <span className="px-2.5 py-1 rounded-full text-[10px] font-extrabold bg-amber-500/15 text-amber-400 border border-amber-500/35 inline-flex items-center gap-1 shrink-0">
                  <Lock className="w-3 h-3" />
                  <span>
                    {isAuthorRole ? "Silver / Pro" : `Lv.${readerMinLevel}+`}
                  </span>
                </span>
              )}
            </div>

            {canCustomizeBanner ? (
              <div className="space-y-3">
                <div
                  style={{
                    borderColor: tokens.border,
                    backgroundColor: tokens.surface,
                  }}
                  className="relative h-28 sm:h-36 w-full rounded-xl border overflow-hidden"
                >
                  {currentBanner ? (
                    <img
                      src={currentBanner}
                      alt={activeDisplayName}
                      className="w-full h-full object-cover object-center"
                    />
                  ) : (
                    <div
                      className="w-full h-full flex flex-col items-center justify-center gap-1.5"
                      style={{
                        background: `linear-gradient(135deg, ${tokens.accent}24 0%, ${tokens.surfaceAlt} 100%)`,
                      }}
                    >
                      <ImagePlus className="w-6 h-6 opacity-50" />
                      <span
                        style={{ color: tokens.textSecondary }}
                        className="text-[11px] font-semibold"
                      >
                        {tr("No custom banner uploaded yet", "Belum ada banner kustom")}
                      </span>
                    </div>
                  )}
                  <div
                    className="pointer-events-none absolute inset-x-0 bottom-0 h-14"
                    style={{
                      background: `linear-gradient(180deg, transparent 0%, ${tokens.surface}dd 100%)`,
                    }}
                  />
                </div>

                <div className="flex flex-wrap items-center justify-between gap-2">
                  <div className="flex flex-wrap items-center gap-2">
                    <label
                      className={`pop-btn-primary px-3.5 py-2 text-xs inline-flex items-center gap-1.5 cursor-pointer ${
                        isUploadingBanner ? "opacity-60 pointer-events-none" : ""
                      }`}
                    >
                      {isUploadingBanner ? (
                        <Loader2 className="w-3.5 h-3.5 animate-spin" />
                      ) : (
                        <ImagePlus className="w-3.5 h-3.5" />
                      )}
                      <span>
                        {currentBanner
                          ? tr("Change Banner", "Ganti Banner")
                          : tr("Upload Banner", "Unggah Banner")}
                      </span>
                      <input
                        type="file"
                        accept="image/*"
                        className="hidden"
                        onChange={(e) => {
                          const f = e.target.files?.[0];
                          e.target.value = "";
                          if (f) void handleBannerUpload(f);
                        }}
                      />
                    </label>
                    {currentBanner && (
                      <button
                        type="button"
                        disabled={isUploadingBanner}
                        onClick={() => void handleBannerRemove()}
                        className="px-3.5 py-2 rounded-xl border border-rose-500/40 bg-rose-500/10 text-rose-400 text-xs font-bold inline-flex items-center gap-1.5 hover:bg-rose-500/20 transition cursor-pointer disabled:opacity-60"
                      >
                        <Trash2 className="w-3.5 h-3.5" />
                        <span>{tr("Remove", "Hapus")}</span>
                      </button>
                    )}
                  </div>
                  <span style={{ color: tokens.textSecondary }} className="text-[11px]">
                    {tr("Recommended: 1200x480px (JPG/PNG/WebP)", "Rekomendasi: 1200x480px (JPG/PNG/WebP)")}
                  </span>
                </div>
              </div>
            ) : (
              <div className="space-y-3">
                {!isAuthorRole ? (
                  <div className="space-y-2">
                    <div className="flex items-center justify-between text-[11px] font-bold">
                      <span>
                        {tr(
                          `Progress to Level ${readerMinLevel}`,
                          `Progres ke Level ${readerMinLevel}`
                        )}
                      </span>
                      <span style={{ color: tokens.accent }}>
                        Lv.{readerLevel} / Lv.{readerMinLevel}
                      </span>
                    </div>
                    <div
                      style={{ backgroundColor: tokens.surface }}
                      className="h-2 w-full rounded-full overflow-hidden"
                    >
                      <div
                        style={{
                          width: `${Math.min(100, Math.max(8, Math.round((readerLevel / readerMinLevel) * 100)))}%`,
                          backgroundColor: tokens.accent,
                        }}
                        className="h-full rounded-full transition-all"
                      />
                    </div>
                    <div className="flex flex-wrap items-center justify-between gap-2 pt-0.5">
                      <span style={{ color: tokens.textSecondary }} className="text-[11px]">
                        {tr(
                          "Read episodes and complete daily missions to reach Level 5.",
                          "Baca episode dan selesaikan misi harian untuk mencapai Level 5."
                        )}
                      </span>
                      <Link
                        href="/missions"
                        style={{ color: tokens.accent }}
                        className="text-xs font-extrabold inline-flex items-center gap-1 hover:underline"
                      >
                        <Sparkles className="w-3.5 h-3.5" />
                        <span>{tr("Open Missions", "Buka Misi")}</span>
                      </Link>
                    </div>
                  </div>
                ) : (
                  <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
                    <p style={{ color: tokens.textSecondary }} className="text-[11px] leading-relaxed">
                      {tr(
                        "Unlock custom Author banners by reaching Silver Tier (100 followers + 5 published episodes) OR subscribing to Author Pro.",
                        "Buka banner kustom Author dengan mencapai Tier Silver (100 pengikut + 5 episode terbit) ATAU berlangganan Author Pro."
                      )}
                    </p>
                    <div className="flex items-center gap-2 shrink-0">
                      <Link
                        href="/author/analytics"
                        style={{
                          backgroundColor: tokens.surface,
                          borderColor: tokens.border,
                        }}
                        className="px-3 py-1.5 rounded-xl border text-[11px] font-bold whitespace-nowrap hover:opacity-85"
                      >
                        {tr("Tier Progress", "Progres Tier")}
                      </Link>
                      <Link
                        href="/author/pro"
                        className="pop-btn-primary px-3 py-1.5 text-[11px] inline-flex items-center gap-1 whitespace-nowrap"
                      >
                        <Sparkles className="w-3 h-3" />
                        <span>Author Pro</span>
                      </Link>
                    </div>
                  </div>
                )}
                {currentBanner && (
                  <button
                    type="button"
                    disabled={isUploadingBanner}
                    onClick={() => void handleBannerRemove()}
                    className="px-3 py-1.5 rounded-xl border border-rose-500/40 bg-rose-500/10 text-rose-400 text-[11px] font-bold inline-flex items-center gap-1.5 cursor-pointer"
                  >
                    <Trash2 className="w-3.5 h-3.5" />
                    <span>{tr("Remove Existing Banner", "Hapus Banner Saat Ini")}</span>
                  </button>
                )}
              </div>
            )}
          </div>

          <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
            <div className="space-y-1.5">
              <label className="block text-xs font-bold">
                {user.role === "author"
                  ? t.profile.penNameLabel
                  : t.profile.displayNameLabel}
              </label>
              <input
                type="text"
                value={displayName}
                onChange={(e) => setDisplayName(e.target.value)}
                className="pop-input w-full text-xs"
              />
            </div>

            <div className="space-y-1.5">
              <label className="block text-xs font-bold">{t.profile.usernameLabel}</label>
              <input
                type="text"
                value={username}
                onChange={(e) => setUsername(e.target.value)}
                placeholder={t.profile.usernamePlaceholder}
                className="pop-input w-full text-xs"
              />
            </div>
          </div>

          <div className="space-y-1.5">
            <label className="block text-xs font-bold">
              {user.role === "author" ? t.profile.authorBioLabel : t.profile.readerBioLabel}
            </label>
            <textarea
              rows={3}
              value={bio}
              onChange={(e) => setBio(e.target.value)}
              placeholder={
                user.role === "author"
                  ? t.profile.authorBioPlaceholder
                  : t.profile.readerBioPlaceholder
              }
              className="pop-input w-full text-xs"
            />
          </div>

          {/* Social Links & Visibility Toggles */}
          <div className="space-y-3 pt-2">
            <div>
              <label className="block text-xs font-extrabold">
                {user.role === "author"
                  ? t.profile.socialLinksAuthorLabel
                  : t.profile.socialLinksReaderLabel}
              </label>
              <p style={{ color: tokens.textSecondary }} className="text-[11px]">
                {t.profile.socialLinksHint}
              </p>
            </div>

            {(
              [
                {
                  key: "instagram" as const,
                  label: tr("Instagram URL", "Tautan Instagram"),
                  placeholder: "https://instagram.com/username",
                },
                {
                  key: "tiktok" as const,
                  label: tr("TikTok URL", "Tautan TikTok"),
                  placeholder: "https://tiktok.com/@username",
                },
                {
                  key: "wattpad" as const,
                  label: tr("Wattpad URL", "Tautan Wattpad"),
                  placeholder: "https://wattpad.com/user/username",
                },
                {
                  key: "twitter" as const,
                  label: tr("X / Twitter URL", "Tautan X / Twitter"),
                  placeholder: "https://x.com/username",
                },
                {
                  key: "website" as const,
                  label: tr("Website URL", "Tautan Website"),
                  placeholder: tr("https://yourdomain.com", "https://domainmu.com"),
                },
              ]
            ).map((field) => (
              <div
                key={field.key}
                className="flex flex-col sm:flex-row sm:items-center gap-2 sm:gap-3"
              >
                <div className="flex-1 space-y-1">
                  <label className="block text-[11px] font-bold">
                    {field.label}
                  </label>
                  <input
                    type="text"
                    value={socialState[field.key].url}
                    onChange={(e) =>
                      setSocialState((prev) => ({
                        ...prev,
                        [field.key]: {
                          ...prev[field.key],
                          url: e.target.value,
                        },
                      }))
                    }
                    placeholder={field.placeholder}
                    className="pop-input w-full text-xs"
                  />
                </div>
                <label className="inline-flex items-center gap-2 text-xs font-bold pt-1 sm:pt-5 cursor-pointer select-none">
                  <input
                    type="checkbox"
                    checked={socialState[field.key].is_visible}
                    onChange={(e) =>
                      setSocialState((prev) => ({
                        ...prev,
                        [field.key]: {
                          ...prev[field.key],
                          is_visible: e.target.checked,
                        },
                      }))
                    }
                    className="w-4 h-4 accent-amber-500 rounded cursor-pointer"
                  />
                  <span>{t.profile.showToggle}</span>
                </label>
              </div>
            ))}
          </div>

          <div className="flex items-center justify-between pt-2">
            <button
              type="button"
              onClick={async () => {
                await logout();
                router.push("/login");
              }}
              style={{ color: tokens.danger }}
              className="text-xs font-bold flex items-center gap-1.5 cursor-pointer hover:underline"
            >
              <LogOut className="w-4 h-4" />
              <span>{t.profile.signOutOfAccount}</span>
            </button>

            <button
              type="submit"
              disabled={isSaving}
              className="pop-btn-primary px-5 py-2.5 text-xs flex items-center gap-1.5 cursor-pointer"
            >
              <Save className="w-4 h-4" />
              <span>{isSaving ? t.profile.saving : t.profile.saveChanges}</span>
            </button>
          </div>
        </form>

        {(googleLinkStatus.linked ||
          googleConfig?.web_enabled ||
          (googleConfig?.enabled && googleConfig?.client_id)) && (
          <div className="pop-card p-6 space-y-3">
            <div className="flex items-start justify-between gap-4">
              <div className="space-y-1">
                <h2 className="font-display font-extrabold text-base flex items-center gap-2">
                  <ShieldCheck
                    style={{ color: tokens.accent }}
                    className="w-4 h-4"
                  />
                  <span>{t.profile.googleLinkTitle}</span>
                </h2>
                <p style={{ color: tokens.textSecondary }} className="text-xs">
                  {googleLinkStatus.linked
                    ? t.profile.googleLinkedDesc
                    : t.profile.googleUnlinkedDesc}
                </p>
              </div>
              {googleLinkStatus.linked && (
                <span className="px-2.5 py-1 rounded-full text-[11px] font-extrabold bg-emerald-500/15 text-emerald-400 border border-emerald-500/30 inline-flex items-center gap-1 shrink-0">
                  <CheckCircle2 className="w-3.5 h-3.5" />
                  <span>{t.profile.linkedBadge}</span>
                </span>
              )}
            </div>

            {googleLinkStatus.linked ? (
              <div
                style={{
                  backgroundColor: tokens.surfaceAlt,
                  borderColor: tokens.border,
                }}
                className="px-4 py-3 rounded-xl border text-xs flex items-center justify-between gap-2"
              >
                <span style={{ color: tokens.textSecondary }}>
                  {t.profile.googleAccountLabel}
                </span>
                <span className="font-bold">
                  {googleLinkStatus.email || user.email}
                </span>
              </div>
            ) : (
              <GoogleSignInButton
                config={googleConfig}
                variant="continue"
                mode="link"
                onLinked={(email) => {
                  setGoogleLinkStatus({ linked: true, email, loading: false });
                  void refreshProfile();
                }}
              />
            )}
          </div>
        )}
      </div>
    </AppShell>
  );
}

