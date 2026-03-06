'use client';

import React, { useEffect, useMemo, useState } from 'react';
import Link from 'next/link';
import { useRouter } from 'next/navigation';
import {
  Award,
  Pin,
  Check,
  Lock,
  Sparkles,
  LogIn,
  Trophy,
  BookOpen,
  Gem,
  Grid2x2,
} from 'lucide-react';
import { toast } from 'sonner';
import { AppShell } from '@/components/layout/app-shell';
import { BadgeGlyph } from '@/components/shared/badge-chip';
import { apiGet, apiPost, getCached } from '@/lib/api-client';
import { useAuthStore } from '@/lib/auth-store';
import {
  formatBadgeCategoryLabel,
  formatBadgeTierLabel,
  getBadgeTierStyle,
  normalizeBadgeCategory,
  normalizeBadgeTier,
  resolveBadgeIconKind,
} from '@/lib/badge-tier-visuals';
import { translateServerMessage } from '@/lib/i18n';
import { useThemeStore } from '@/lib/theme-store';
import { useTranslation } from '@/lib/use-translation';

type CategoryFilter = 'all' | 'reader' | 'author' | 'supporter';
type StatusFilter = 'all' | 'earned' | 'locked';

export default function BadgesPage() {
  const router = useRouter();
  const { user, isInitialized } = useAuthStore();
  const tokens = useThemeStore((s) => s.tokens);
  const { t, tr, locale, formatNumber } = useTranslation();

  const extractBadges = (d: any): any[] => {
    if (!d) return [];
    if (Array.isArray(d)) return d;
    if (Array.isArray(d.badges)) return d.badges;
    if (Array.isArray(d.items)) return d.items;
    return [];
  };

  const cached = getCached('wallet/badges');
  const [badges, setBadges] = useState<any[]>(() =>
    extractBadges(cached?.data),
  );
  const [isLoading, setIsLoading] = useState<boolean>(
    extractBadges(cached?.data).length === 0,
  );
  const [categoryFilter, setCategoryFilter] = useState<CategoryFilter>('all');
  const [statusFilter, setStatusFilter] = useState<StatusFilter>('all');

  const loadBadges = async (force = false) => {
    const res = await apiGet('wallet/badges', undefined, {
      forceRefresh: force,
    });
    if (res.success) {
      setBadges(extractBadges(res.data));
    }
    setIsLoading(false);
  };

  useEffect(() => {
    loadBadges(true);
  }, [user?.id, locale]);

  const handlePinBadge = async (badgeId: number, currentlyPinned: boolean) => {
    if (!user) {
      toast.info(t.badges.loginToPinToast);
      router.push('/login');
      return;
    }
    const res = await apiPost(`users/badges/${badgeId}/pin`, {
      pinned: !currentlyPinned,
    });
    if (res.success) {
      toast.success(
        currentlyPinned ? t.badges.unpinnedToast : t.badges.pinnedToast,
      );
      loadBadges(true);
    } else {
      toast.error(res.message || t.badges.pinFailedToast);
    }
  };

  const normalizedBadges = useMemo(() => {
    return badges
      .map((b: any) => {
        const badgeObj = b.badge ?? b;
        const unlocked = Boolean(
          b.unlocked ?? b.is_earned ?? b.earned_at != null,
        );
        const pinned = Boolean(b.is_pinned ?? b.pinned);
        const category = normalizeBadgeCategory(
          b.category ?? badgeObj.category,
          badgeObj.condition_type ?? b.condition_type,
        );
        const tier = normalizeBadgeTier(b.tier ?? badgeObj.tier);
        const tierOrder = Number(
          b.tier_order ??
            badgeObj.tier_order ??
            (tier === 'legendary'
              ? 4
              : tier === 'gold'
                ? 3
                : tier === 'silver'
                  ? 2
                  : 1),
        );
        const isSeasonal = Boolean(
          b.is_seasonal ??
          badgeObj.is_seasonal ??
          ['tournament_rank', 'author_rank', 'supporter_rank'].includes(
            String(badgeObj.condition_type ?? b.condition_type ?? ''),
          ),
        );
        const conditionValue = Math.max(
          0,
          Number(badgeObj.condition_value ?? b.condition_value ?? 0),
        );
        const currentProgress = Math.max(0, Number(b.current_progress ?? 0));
        const progressPercent = unlocked
          ? 100
          : Math.min(
              99,
              Math.max(
                0,
                Number(
                  b.progress_percent ??
                    (conditionValue > 0
                      ? Math.floor((currentProgress / conditionValue) * 100)
                      : 0),
                ),
              ),
            );
        return {
          raw: b,
          id: badgeObj.id ?? b.id,
          slug: badgeObj.slug ?? b.slug ?? '',
          name:
            translateServerMessage(badgeObj.name, locale) ||
            badgeObj.name ||
            t.badges.defaultBadgeName,
          description:
            translateServerMessage(badgeObj.description, locale) ||
            badgeObj.description ||
            t.badges.defaultBadgeDesc,
          conditionType: badgeObj.condition_type ?? b.condition_type ?? '',
          conditionValue,
          currentProgress,
          progressPercent,
          category,
          tier,
          tierOrder,
          isSeasonal,
          unlocked,
          pinned,
        };
      })
      .sort((a, b) => {
        if (a.pinned !== b.pinned) return a.pinned ? -1 : 1;
        if (a.unlocked !== b.unlocked) return a.unlocked ? -1 : 1;
        if (a.tierOrder !== b.tierOrder) return b.tierOrder - a.tierOrder;
        return a.name.localeCompare(b.name);
      });
  }, [badges, locale, t.badges.defaultBadgeDesc, t.badges.defaultBadgeName]);

  const earnedCount = normalizedBadges.filter((b) => b.unlocked).length;
  const totalCount = normalizedBadges.length;
  const completionPct =
    totalCount > 0 ? Math.round((earnedCount / totalCount) * 100) : 0;

  const filteredBadges = useMemo(() => {
    return normalizedBadges.filter((b) => {
      if (categoryFilter !== 'all' && b.category !== categoryFilter) {
        return false;
      }
      if (statusFilter === 'earned' && !b.unlocked) return false;
      if (statusFilter === 'locked' && b.unlocked) return false;
      return true;
    });
  }, [normalizedBadges, categoryFilter, statusFilter]);

  const categoryTabs: {
    key: CategoryFilter;
    label: string;
    icon: React.ComponentType<{ className?: string }>;
  }[] = [
    { key: 'all', label: tr('All', 'Semua'), icon: Grid2x2 },
    { key: 'reader', label: tr('Reader', 'Pembaca'), icon: BookOpen },
    { key: 'author', label: tr('Creator', 'Kreator'), icon: Sparkles },
    { key: 'supporter', label: tr('Supporter', 'Supporter'), icon: Gem },
  ];

  const statusTabs: { key: StatusFilter; label: string }[] = [
    { key: 'all', label: tr('All', 'Semua') },
    { key: 'earned', label: tr('Earned', 'Dimiliki') },
    { key: 'locked', label: tr('Locked', 'Terkunci') },
  ];

  return (
    <AppShell>
      <div className="space-y-6 max-w-6xl mx-auto">
        <div>
          <h1 className="font-display text-2xl font-extrabold flex items-center gap-2">
            <Award style={{ color: tokens.accent }} className="w-6 h-6" />
            <span>{t.badges.title}</span>
          </h1>
          <p style={{ color: tokens.textSecondary }} className="text-xs">
            {t.badges.subtitle}
          </p>
        </div>

        {isInitialized && !user && (
          <div
            style={{
              backgroundColor: tokens.surfaceAlt,
              borderColor: tokens.border,
            }}
            className="pop-card p-4 sm:p-5 flex flex-col sm:flex-row items-start sm:items-center justify-between gap-4 border-[1.5px]"
          >
            <div className="space-y-1">
              <div className="font-display font-extrabold text-sm flex items-center gap-2">
                <Sparkles
                  style={{ color: tokens.accent }}
                  className="w-4 h-4"
                />
                <span>{t.badges.guestTitle}</span>
              </div>
              <p style={{ color: tokens.textSecondary }} className="text-xs">
                {t.badges.guestSubtitle}
              </p>
            </div>
            <Link
              href="/login"
              className="pop-btn-primary px-4 py-2 text-xs font-bold shrink-0 flex items-center gap-1.5"
            >
              <LogIn className="w-4 h-4" />
              <span>{t.badges.signInNow}</span>
            </Link>
          </div>
        )}

        {/* Collection Progress Summary */}
        {!isLoading && totalCount > 0 && (
          <div className="pop-card p-5 space-y-3.5">
            <div className="flex flex-wrap items-center justify-between gap-3">
              <div className="flex items-center gap-4">
                <div>
                  <div className="font-display text-2xl font-black">
                    {formatNumber(earnedCount)}{' '}
                    <span
                      style={{ color: tokens.textSecondary }}
                      className="text-sm font-bold"
                    >
                      / {formatNumber(totalCount)}
                    </span>
                  </div>
                  <div
                    style={{ color: tokens.textSecondary }}
                    className="text-[11px] font-semibold"
                  >
                    {tr('Badges Unlocked', 'Badge Terbuka')}
                  </div>
                </div>
              </div>

              <div className="flex flex-wrap items-center gap-1.5">
                {(['legendary', 'gold', 'silver', 'bronze'] as const).map(
                  (tierKey) => {
                    const style = getBadgeTierStyle(tierKey);
                    const tierEarned = normalizedBadges.filter(
                      (b) => b.tier === tierKey && b.unlocked,
                    ).length;
                    const tierTotal = normalizedBadges.filter(
                      (b) => b.tier === tierKey,
                    ).length;
                    if (tierTotal === 0) return null;
                    return (
                      <span
                        key={tierKey}
                        style={{
                          backgroundColor: style.badgeBg,
                          borderColor: style.badgeBorder,
                          color: style.badgeText,
                        }}
                        className="px-2.5 py-1 rounded-full border text-[10px] font-extrabold uppercase tracking-wide"
                      >
                        {formatBadgeTierLabel(tierKey, tr)} {tierEarned}/
                        {tierTotal}
                      </span>
                    );
                  },
                )}
              </div>
            </div>

            <div className="space-y-1">
              <div
                style={{ backgroundColor: tokens.surfaceAlt }}
                className="w-full h-2.5 rounded-full overflow-hidden"
              >
                <div
                  style={{
                    width: `${completionPct}%`,
                    backgroundColor: tokens.accent,
                  }}
                  className="h-full rounded-full transition-all duration-300"
                />
              </div>
              <div
                style={{ color: tokens.textSecondary }}
                className="flex items-center justify-between text-[11px] font-bold"
              >
                <span>
                  {tr(
                    `${completionPct}% Collection Complete`,
                    `${completionPct}% Koleksi Selesai`,
                  )}
                </span>
                <span>
                  {tr(
                    `${formatNumber(totalCount - earnedCount)} remaining`,
                    `${formatNumber(totalCount - earnedCount)} tersisa`,
                  )}
                </span>
              </div>
            </div>
          </div>
        )}

        {/* Filters */}
        {!isLoading && totalCount > 0 && (
          <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
            <div className="flex flex-wrap items-center gap-2">
              {categoryTabs.map((tab) => {
                const Icon = tab.icon;
                const active = categoryFilter === tab.key;
                return (
                  <button
                    key={tab.key}
                    type="button"
                    onClick={() => setCategoryFilter(tab.key)}
                    style={{
                      backgroundColor: active
                        ? tokens.accent
                        : tokens.surfaceAlt,
                      borderColor: active ? tokens.accent : tokens.border,
                      color: active ? '#fff' : tokens.textPrimary,
                    }}
                    className="px-3.5 py-2 rounded-xl border text-xs font-extrabold inline-flex items-center gap-1.5 cursor-pointer transition hover:opacity-90"
                  >
                    <Icon className="w-3.5 h-3.5" />
                    <span>{tab.label}</span>
                  </button>
                );
              })}
            </div>

            <div className="flex items-center gap-1.5">
              {statusTabs.map((st) => {
                const active = statusFilter === st.key;
                return (
                  <button
                    key={st.key}
                    type="button"
                    onClick={() => setStatusFilter(st.key)}
                    style={{
                      backgroundColor: active
                        ? `${tokens.accent}22`
                        : tokens.surfaceAlt,
                      borderColor: active ? tokens.accent : tokens.border,
                      color: active ? tokens.accent : tokens.textSecondary,
                    }}
                    className="px-3 py-1.5 rounded-lg border text-[11px] font-extrabold cursor-pointer transition"
                  >
                    {st.label}
                  </button>
                );
              })}
            </div>
          </div>
        )}

        {isLoading ? (
          <div className="grid grid-cols-1 sm:grid-cols-2 md:grid-cols-3 lg:grid-cols-4 gap-4">
            {Array.from({ length: 8 }).map((_, i) => (
              <div
                key={i}
                style={{ backgroundColor: tokens.surface }}
                className="h-44 rounded-2xl animate-pulse"
              />
            ))}
          </div>
        ) : filteredBadges.length === 0 ? (
          <div className="pop-card p-8 text-center text-xs">
            {t.badges.emptyBadges}
          </div>
        ) : (
          <div className="grid grid-cols-1 sm:grid-cols-2 md:grid-cols-3 lg:grid-cols-4 gap-4">
            {filteredBadges.map((b, idx) => {
              const tierStyle = getBadgeTierStyle(b.tier);
              const iconKind = resolveBadgeIconKind(
                b.slug,
                b.category,
                b.conditionType,
              );

              return (
                <div
                  key={b.id ?? idx}
                  style={{
                    borderColor: b.pinned
                      ? tierStyle.badgeBorder
                      : b.unlocked
                        ? tierStyle.cardRing
                        : tokens.border,
                  }}
                  className={`pop-card p-5 flex flex-col justify-between space-y-4 transition ${
                    b.unlocked ? '' : 'opacity-80'
                  }`}
                >
                  <div className="space-y-3">
                    <div className="flex items-start justify-between gap-2">
                      <div
                        style={{
                          backgroundColor: b.unlocked
                            ? tierStyle.badgeBg
                            : tokens.surfaceAlt,
                          borderColor: b.unlocked
                            ? tierStyle.badgeBorder
                            : tokens.border,
                        }}
                        className="w-12 h-12 rounded-2xl border flex items-center justify-center relative shrink-0"
                      >
                        <BadgeGlyph
                          kind={iconKind}
                          className="w-6 h-6"
                          style={{
                            color: b.unlocked
                              ? tierStyle.iconColor
                              : tokens.textSecondary,
                          }}
                        />
                        {!b.unlocked && (
                          <div className="absolute -top-1 -right-1 bg-zinc-700 text-white p-1 rounded-full">
                            <Lock className="w-2.5 h-2.5" />
                          </div>
                        )}
                      </div>

                      <div className="flex flex-col items-end gap-1">
                        <span
                          style={{
                            backgroundColor: tierStyle.badgeBg,
                            borderColor: tierStyle.badgeBorder,
                            color: tierStyle.badgeText,
                          }}
                          className="px-2 py-0.5 rounded-md border text-[9px] font-extrabold uppercase tracking-wider"
                        >
                          {formatBadgeTierLabel(b.tier, tr)}
                        </span>
                        <span
                          style={{
                            backgroundColor: tokens.surfaceAlt,
                            borderColor: tokens.border,
                            color: tokens.textSecondary,
                          }}
                          className="px-2 py-0.5 rounded-md border text-[9px] font-bold"
                        >
                          {formatBadgeCategoryLabel(b.category, tr)}
                        </span>
                      </div>
                    </div>

                    <div className="space-y-1">
                      <div className="font-display font-extrabold text-sm leading-snug">
                        {b.name}
                      </div>
                      <p
                        style={{ color: tokens.textSecondary }}
                        className="text-xs leading-relaxed"
                      >
                        {b.description}
                      </p>
                    </div>

                    {/* Live Progress Bar for Locked Milestone Badges */}
                    {!b.unlocked && !b.isSeasonal && b.conditionValue > 0 && (
                      <div className="space-y-1 pt-0.5">
                        <div
                          style={{ color: tokens.textSecondary }}
                          className="flex items-center justify-between text-[10px] font-bold"
                        >
                          <span>{tr('Progress', 'Progres')}</span>
                          <span>
                            {formatNumber(
                              Math.min(b.currentProgress, b.conditionValue),
                            )}{' '}
                            / {formatNumber(b.conditionValue)}
                          </span>
                        </div>
                        <div
                          style={{ backgroundColor: tokens.surfaceAlt }}
                          className="w-full h-1.5 rounded-full overflow-hidden"
                        >
                          <div
                            style={{
                              width: `${b.progressPercent}%`,
                              backgroundColor: tierStyle.iconColor,
                            }}
                            className="h-full rounded-full transition-all"
                          />
                        </div>
                      </div>
                    )}

                    {b.isSeasonal && (
                      <div
                        style={{
                          backgroundColor: tokens.surfaceAlt,
                          borderColor: tokens.border,
                          color: tokens.textSecondary,
                        }}
                        className="px-2.5 py-1 rounded-lg border text-[10px] font-bold inline-flex items-center gap-1"
                      >
                        <Trophy
                          className="w-3 h-3"
                          style={{ color: tierStyle.iconColor }}
                        />
                        <span>{tr('Season Tournament', 'Turnamen Musim')}</span>
                      </div>
                    )}
                  </div>

                  {b.unlocked && b.id ? (
                    <button
                      onClick={() => handlePinBadge(Number(b.id), b.pinned)}
                      style={{
                        backgroundColor: b.pinned
                          ? tokens.accent
                          : tokens.surfaceAlt,
                        color: b.pinned ? '#fff' : tokens.textPrimary,
                        borderColor: b.pinned ? tokens.accent : tokens.border,
                      }}
                      className="w-full py-2 rounded-xl border text-xs font-bold flex items-center justify-center gap-1.5 cursor-pointer transition hover:opacity-90"
                    >
                      {b.pinned ? (
                        <>
                          <Check className="w-3.5 h-3.5" />
                          <span>{t.badges.pinnedOnProfile}</span>
                        </>
                      ) : (
                        <>
                          <Pin className="w-3.5 h-3.5" />
                          <span>{t.badges.pinToProfile}</span>
                        </>
                      )}
                    </button>
                  ) : (
                    <div
                      style={{
                        backgroundColor: tokens.surfaceAlt,
                        color: tokens.textSecondary,
                        borderColor: tokens.border,
                      }}
                      className="w-full py-1.5 rounded-xl border text-[11px] font-bold flex items-center justify-center gap-1"
                    >
                      <Lock className="w-3 h-3" />
                      <span>{t.badges.locked}</span>
                    </div>
                  )}
                </div>
              );
            })}
          </div>
        )}
      </div>
    </AppShell>
  );
}
