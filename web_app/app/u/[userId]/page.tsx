'use client';

import React, { useEffect, useState } from 'react';
import Link from 'next/link';
import { useParams, useRouter } from 'next/navigation';
import {
  ArrowLeft,
  AtSign,
  Award,
  BookOpen,
  Camera,
  Globe,
  Music2,
  Users,
} from 'lucide-react';
import { toast } from 'sonner';
import { AppShell } from '@/components/layout/app-shell';
import { ProfileBadgeCard } from '@/components/shared/badge-chip';
import {
  ProfileBannerHero,
  type ProfileHeroStat,
} from '@/components/shared/profile-banner-hero';
import { UserNameplate } from '@/components/shared/user-nameplate';
import {
  apiDelete,
  apiGet,
  apiPost,
  getCached,
  invalidateApiCache,
  resolveMediaUrl,
} from '@/lib/api-client';
import { useAuthStore } from '@/lib/auth-store';
import { cleanPublicHandle } from '@/lib/badge-tier-visuals';
import { useThemeStore } from '@/lib/theme-store';
import { useTranslation } from '@/lib/use-translation';

export default function PublicReaderProfilePage() {
  const params = useParams();
  const router = useRouter();
  const userId = Number(params?.userId);
  const { user, refreshProfile } = useAuthStore();
  const tokens = useThemeStore((s) => s.tokens);
  const { t, tr, locale, formatNumber } = useTranslation();

  const readerRankTitle = (lvl: number): string => {
    if (lvl >= 20) return t.publicReaderProfile.rankLegend;
    if (lvl >= 10) return t.publicReaderProfile.rankCollector;
    if (lvl >= 5) return t.publicReaderProfile.rankActive;
    if (lvl >= 2) return t.publicReaderProfile.rankExplorer;
    return t.publicReaderProfile.rankNew;
  };

  const cached = getCached(`reader/profile/${userId}`);
  const [profile, setProfile] = useState<any>(() => cached?.data ?? null);
  const [isLoading, setIsLoading] = useState<boolean>(!cached?.data);
  const [isUploadingBanner, setIsUploadingBanner] = useState(false);

  const reloadReaderProfile = async () => {
    if (!userId) return;
    const res = await apiGet(`reader/profile/${userId}`, undefined, {
      forceRefresh: true,
    });
    if (res.success && res.data) {
      setProfile(res.data);
    }
  };

  useEffect(() => {
    if (!userId) return;
    let mounted = true;
    apiGet(`reader/profile/${userId}`, undefined, { forceRefresh: true }).then(
      (res) => {
        if (!mounted) return;
        if (res.success && res.data) {
          setProfile(res.data);
        }
        setIsLoading(false);
      },
    );
    return () => {
      mounted = false;
    };
  }, [userId, locale, user?.id]);

  const handleReaderBannerSelect = async (file: File) => {
    setIsUploadingBanner(true);
    try {
      const form = new FormData();
      form.append('profile_role', 'reader');
      form.append('banner', file);
      const res = await apiPost('user/profile/banner', form);
      if (res.success) {
        toast.success(
          tr('Reader banner updated!', 'Banner Reader berhasil diperbarui!'),
        );
        invalidateApiCache(`reader/profile/${userId}`);
        await reloadReaderProfile();
        await refreshProfile();
      } else {
        toast.error(
          res.message ||
            tr('Failed to upload banner', 'Gagal mengunggah banner'),
        );
      }
    } finally {
      setIsUploadingBanner(false);
    }
  };

  const handleReaderBannerRemove = async () => {
    setIsUploadingBanner(true);
    try {
      const res = await apiDelete('user/profile/banner?profile_role=reader');
      if (res.success) {
        toast.success(
          tr('Reader banner removed', 'Banner Reader berhasil dihapus'),
        );
        invalidateApiCache(`reader/profile/${userId}`);
        await reloadReaderProfile();
        await refreshProfile();
      } else {
        toast.error(
          res.message ||
            tr('Failed to remove banner', 'Gagal menghapus banner'),
        );
      }
    } finally {
      setIsUploadingBanner(false);
    }
  };

  const u = profile?.user ?? profile ?? {};
  const badges: any[] = Array.isArray(profile?.badges) ? profile.badges : [];
  const followingAuthors: any[] = Array.isArray(profile?.following_authors)
    ? profile.following_authors
    : [];
  const name =
    u.display_name ||
    u.name ||
    u.username ||
    tr('AltVerse Reader', 'Pembaca AltVerse');
  const readerHandle = cleanPublicHandle(u.username);
  const isSelf =
    Boolean(profile?.is_self) ||
    (Boolean(user?.id) && Number(user?.id) === userId);
  const profileXp = Number(u.exp_points ?? u.lifetime_xp ?? u.xp ?? 0) || 0;
  const selfXp = isSelf
    ? Number(user?.exp_points ?? user?.lifetime_xp ?? user?.xp ?? 0) || 0
    : 0;
  const effectiveXp = Math.max(profileXp, selfXp);
  const level = Math.max(
    Number(u.level ?? 1) || 1,
    isSelf ? Number(user?.level ?? 1) || 1 : 1,
  );
  const readerMinLevel =
    Number(
      u.reader_banner_min_level ?? profile?.reader_banner_min_level ?? 5,
    ) || 5;
  const hasAuthorProfile = Boolean(
    profile?.has_author_profile ?? u.has_author_profile,
  );
  const canCustomizeBanner =
    typeof profile?.can_customize_banner === 'boolean'
      ? profile.can_customize_banner
      : typeof u.can_customize_banner === 'boolean'
        ? u.can_customize_banner
        : level >= readerMinLevel;

  const readerStats: ProfileHeroStat[] = [
    {
      value: formatNumber(Number(profile?.following_count ?? 0) || 0),
      label: t.publicReaderProfile.followingLabel,
      href: isSelf ? '/activity?tab=following' : undefined,
    },
    ...(isSelf || profile?.bookmarks_count !== undefined
      ? [
          {
            value: formatNumber(Number(profile?.bookmarks_count ?? 0) || 0),
            label: t.publicReaderProfile.bookmarksLabel,
            href: isSelf ? '/library' : undefined,
          },
        ]
      : []),
    ...(isSelf || profile?.unlocked_count !== undefined
      ? [
          {
            value: formatNumber(Number(profile?.unlocked_count ?? 0) || 0),
            label: t.publicReaderProfile.unlockedLabel,
          },
        ]
      : []),
    {
      value: formatNumber(effectiveXp),
      label: t.common.xp,
      accent: true,
    },
  ];

  return (
    <AppShell>
      <div className="space-y-6 max-w-3xl mx-auto">
        {isLoading && !profile ? (
          <div
            style={{ backgroundColor: tokens.surface }}
            className="h-64 rounded-2xl animate-pulse"
          />
        ) : (
          <ProfileBannerHero
            bannerUrl={resolveMediaUrl(u.banner_url)}
            avatarUrl={resolveMediaUrl(u.avatar_url)}
            displayName={name}
            avatarRingColor={tokens.accent}
            isSelf={isSelf}
            canCustomizeBanner={canCustomizeBanner}
            bannerLockInfo={{
              role: 'reader',
              currentLevel: level,
              requiredLevel: readerMinLevel,
            }}
            isUploadingBanner={isUploadingBanner}
            onBannerSelect={handleReaderBannerSelect}
            onBannerRemove={handleReaderBannerRemove}
            topLeftSlot={
              <button
                type="button"
                onClick={() => router.back()}
                className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-full text-xs font-bold text-white bg-black/45 hover:bg-black/65 backdrop-blur-md border border-white/15 transition cursor-pointer"
              >
                <ArrowLeft className="w-3.5 h-3.5" />
                <span>{t.publicReaderProfile.back}</span>
              </button>
            }
            identitySlot={
              <div className="min-w-0">
                <UserNameplate
                  name={name}
                  username={readerHandle}
                  nameplateId={u.nameplate_id}
                  specialBadge={u.special_badge}
                  authorTier={u.author_tier}
                  isAuthorPro={u.is_author_pro}
                  role={hasAuthorProfile ? 'author' : u.role}
                  size="md"
                />
              </div>
            }
            pillsSlot={
              <>
                <span
                  style={{
                    backgroundColor: `${tokens.accent}1f`,
                    borderColor: tokens.accent,
                    color: tokens.accent,
                  }}
                  className="px-2.5 py-0.5 rounded-full border text-[11px] font-extrabold"
                >
                  Lv.{level} • {readerRankTitle(level)}
                </span>
                {hasAuthorProfile && (
                  <span
                    style={{
                      backgroundColor: tokens.surfaceAlt,
                      borderColor: tokens.border,
                      color: tokens.textPrimary,
                    }}
                    className="px-2.5 py-0.5 rounded-full border text-[11px] font-bold inline-flex items-center gap-1"
                  >
                    <BookOpen
                      className="w-3 h-3"
                      style={{ color: tokens.accent }}
                    />
                    <span>{t.publicReaderProfile.alsoCreator}</span>
                  </span>
                )}
              </>
            }
            stats={readerStats}
          >
            {/* Primary Actions */}
            {(hasAuthorProfile || isSelf) && (
              <div className="flex flex-wrap items-center gap-2">
                {isSelf && (
                  <Link
                    href="/profile"
                    className="pop-btn-outline flex-1 sm:flex-initial justify-center px-4 py-2.5 text-xs inline-flex items-center gap-1.5 whitespace-nowrap"
                  >
                    <span>{tr('Edit Profile', 'Edit Profil')}</span>
                  </Link>
                )}
                {hasAuthorProfile && (
                  <Link
                    href={`/author-profile/${u.id ?? userId}`}
                    className="pop-btn-primary flex-1 sm:flex-initial justify-center px-4 py-2.5 text-xs inline-flex items-center gap-1.5 whitespace-nowrap"
                  >
                    <BookOpen className="w-3.5 h-3.5 shrink-0" />
                    <span>{t.publicReaderProfile.viewCreatorProfile}</span>
                  </Link>
                )}
              </div>
            )}

            {u.bio ? (
              <p
                style={{ color: tokens.textSecondary }}
                className="text-xs sm:text-sm leading-relaxed"
              >
                {u.bio}
              </p>
            ) : (
              <p
                style={{ color: tokens.textSecondary }}
                className="text-xs italic"
              >
                {t.publicReaderProfile.defaultBio}
              </p>
            )}

            {(() => {
              const rawLinks = u.social_links ?? profile?.social_links;
              let parsed: Record<string, any> = {};
              if (typeof rawLinks === 'string' && rawLinks.trim()) {
                try {
                  parsed = JSON.parse(rawLinks);
                } catch {
                  parsed = {};
                }
              } else if (rawLinks && typeof rawLinks === 'object') {
                parsed = rawLinks;
              }
              const getVisibleUrl = (key: string): string => {
                const entry = parsed[key];
                if (!entry) return '';
                if (typeof entry === 'string') return entry.trim();
                if (typeof entry === 'object') {
                  if (
                    entry.is_visible === false ||
                    entry.is_visible === 'false'
                  ) {
                    return '';
                  }
                  return String(entry.url ?? '').trim();
                }
                return '';
              };
              const items = [
                {
                  key: 'instagram',
                  label: 'IG',
                  icon: Camera,
                  url: getVisibleUrl('instagram'),
                },
                {
                  key: 'tiktok',
                  label: 'TikTok',
                  icon: Music2,
                  url: getVisibleUrl('tiktok'),
                },
                {
                  key: 'wattpad',
                  label: 'Wattpad',
                  icon: BookOpen,
                  url: getVisibleUrl('wattpad'),
                },
                {
                  key: 'twitter',
                  label: 'X',
                  icon: AtSign,
                  url: getVisibleUrl('twitter'),
                },
                {
                  key: 'website',
                  label: 'Web',
                  icon: Globe,
                  url: getVisibleUrl('website'),
                },
              ].filter((item) => item.url.length > 0);

              if (items.length === 0) return null;

              return (
                <div className="flex flex-wrap items-center gap-2">
                  {items.map((item) => {
                    const Icon = item.icon;
                    const href = item.url.startsWith('http')
                      ? item.url
                      : `https://${item.url}`;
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
                        <Icon
                          className="w-3.5 h-3.5"
                          style={{ color: tokens.accent }}
                        />
                        <span>{item.label}</span>
                      </a>
                    );
                  })}
                </div>
              );
            })()}

            {/* Followed Creators Showcase */}
            {(isSelf || followingAuthors.length > 0) && (
              <div
                className="space-y-3 pt-4 border-t"
                style={{ borderColor: tokens.border }}
              >
                <div className="text-xs font-extrabold flex items-center gap-1.5">
                  <Users style={{ color: tokens.accent }} className="w-4 h-4" />
                  <span>{t.publicReaderProfile.followedCreatorsTitle}</span>
                </div>
                {followingAuthors.length === 0 ? (
                  <div
                    style={{
                      backgroundColor: tokens.surfaceAlt,
                      borderColor: tokens.border,
                      color: tokens.textSecondary,
                    }}
                    className="p-4 rounded-xl border text-xs"
                  >
                    {t.publicReaderProfile.emptyFollowedCreators}
                  </div>
                ) : (
                  <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5">
                    {followingAuthors.map((a: any) => {
                      const aName = a.pen_name || a.name || 'Author';
                      return (
                        <Link
                          key={a.id}
                          href={`/author-profile/${a.id}`}
                          style={{
                            backgroundColor: tokens.surfaceAlt,
                            borderColor: tokens.border,
                          }}
                          className="p-3 rounded-xl border flex items-center gap-3 hover:opacity-85"
                        >
                          {a.avatar_url ? (
                            <img
                              src={resolveMediaUrl(a.avatar_url)}
                              alt={aName}
                              className="w-9 h-9 rounded-full object-cover shrink-0"
                            />
                          ) : (
                            <div
                              style={{ backgroundColor: tokens.accent }}
                              className="w-9 h-9 rounded-full flex items-center justify-center text-white font-bold text-xs shrink-0"
                            >
                              {aName.charAt(0).toUpperCase()}
                            </div>
                          )}
                          <div className="min-w-0">
                            <div className="text-xs font-extrabold truncate">
                              {aName}
                            </div>
                            <div
                              style={{ color: tokens.textSecondary }}
                              className="text-[11px]"
                            >
                              {formatNumber(a.series_count ?? 0)}{' '}
                              {tr('series', 'karya')}
                            </div>
                          </div>
                        </Link>
                      );
                    })}
                  </div>
                )}
              </div>
            )}

            {/* Achievements & Badges (always rendered) */}
            <div
              className="space-y-3 pt-4 border-t"
              style={{ borderColor: tokens.border }}
            >
              <div className="text-xs font-extrabold flex items-center gap-1.5">
                <Award style={{ color: tokens.accent }} className="w-4 h-4" />
                <span>{t.publicReaderProfile.achievementsTitle}</span>
              </div>
              {badges.length === 0 ? (
                <div
                  style={{
                    backgroundColor: tokens.surfaceAlt,
                    borderColor: tokens.border,
                    color: tokens.textSecondary,
                  }}
                  className="p-4 rounded-xl border text-xs"
                >
                  {t.publicReaderProfile.emptyBadges}
                </div>
              ) : (
                <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5">
                  {badges.map((b: any, i: number) => (
                    <ProfileBadgeCard key={b.id ?? i} badge={b} />
                  ))}
                </div>
              )}
            </div>
          </ProfileBannerHero>
        )}
      </div>
    </AppShell>
  );
}
