'use client';

import React, { useEffect, useState } from 'react';
import Link from 'next/link';
import { useParams, useRouter } from 'next/navigation';
import {
  ArrowLeft,
  AtSign,
  Award,
  Bookmark,
  BookOpen,
  Camera,
  Globe,
  Music2,
  Sparkles,
  Unlock,
  Users,
} from 'lucide-react';
import { AppShell } from '@/components/layout/app-shell';
import { UserNameplate } from '@/components/shared/user-nameplate';
import { apiGet, getCached, resolveMediaUrl } from '@/lib/api-client';
import { useThemeStore } from '@/lib/theme-store';

function readerRankTitle(level: number): string {
  if (level >= 20) return 'Legenda Arsip';
  if (level >= 10) return 'Kolektor Cerita';
  if (level >= 5) return 'Pembaca Aktif';
  if (level >= 2) return 'Penjelajah AU';
  return 'Pembaca Baru';
}

export default function PublicReaderProfilePage() {
  const params = useParams();
  const router = useRouter();
  const userId = Number(params?.userId);
  const tokens = useThemeStore((s) => s.tokens);

  const cached = getCached(`reader/profile/${userId}`);
  const [profile, setProfile] = useState<any>(() => cached?.data ?? null);
  const [isLoading, setIsLoading] = useState<boolean>(!cached?.data);

  useEffect(() => {
    if (!userId) return;
    apiGet(`reader/profile/${userId}`).then((res) => {
      if (res.success && res.data) {
        setProfile(res.data);
      }
      setIsLoading(false);
    });
  }, [userId]);

  const u = profile?.user ?? profile ?? {};
  const badges: any[] = Array.isArray(profile?.badges) ? profile.badges : [];
  const followingAuthors: any[] = Array.isArray(profile?.following_authors)
    ? profile.following_authors
    : [];
  const name = u.display_name || u.name || u.username || 'Reader Altverse';
  const level = Number(u.level ?? 1);
  const hasAuthorProfile = Boolean(
    profile?.has_author_profile ?? u.has_author_profile
  );

  return (
    <AppShell>
      <div className="space-y-6 max-w-3xl mx-auto">
        <button
          onClick={() => router.back()}
          style={{ color: tokens.textSecondary }}
          className="inline-flex items-center gap-2 text-xs font-bold hover:underline cursor-pointer"
        >
          <ArrowLeft className="w-4 h-4" />
          <span>Kembali</span>
        </button>

        {isLoading && !profile ? (
          <div
            style={{ backgroundColor: tokens.surface }}
            className="h-48 rounded-2xl animate-pulse"
          />
        ) : (
          <div className="pop-card overflow-hidden">
            {/* Editorial Banner Strip */}
            <div
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
              }}
              className="h-28 w-full border-b relative overflow-hidden"
            >
              {u.banner_url ? (
                <img
                  src={resolveMediaUrl(u.banner_url)}
                  alt="Banner Reader"
                  className="w-full h-full object-cover"
                />
              ) : (
                <div
                  className="w-full h-full"
                  style={{
                    background: `linear-gradient(135deg, ${tokens.accent}26, ${tokens.surfaceAlt})`,
                  }}
                />
              )}
            </div>

            <div className="p-6 sm:p-8 space-y-6 -mt-12 relative">
              <div className="flex flex-col sm:flex-row sm:items-end justify-between gap-4">
                <div className="flex items-end gap-4">
                  {u.avatar_url ? (
                    <img
                      src={resolveMediaUrl(u.avatar_url)}
                      alt={name}
                      style={{
                        borderColor: tokens.accent,
                        backgroundColor: tokens.surface,
                      }}
                      className="w-22 h-22 rounded-full object-cover border-[3px] shrink-0"
                    />
                  ) : (
                    <div
                      style={{
                        backgroundColor: tokens.accent,
                        borderColor: tokens.surface,
                      }}
                      className="w-22 h-22 rounded-full border-[3px] flex items-center justify-center text-white font-display font-black text-2xl shrink-0"
                    >
                      {name.charAt(0).toUpperCase()}
                    </div>
                  )}
                  <div className="space-y-1.5 pb-1">
                    <UserNameplate
                      name={name}
                      username={u.username || 'reader'}
                      nameplateId={u.nameplate_id}
                      specialBadge={u.special_badge}
                      authorTier={u.author_tier}
                      isAuthorPro={u.is_author_pro}
                      role={hasAuthorProfile ? 'author' : u.role}
                      size="md"
                    />
                    <div className="flex flex-wrap items-center gap-2 pt-0.5">
                      <span
                        style={{
                          backgroundColor: `${tokens.accent}1f`,
                          borderColor: tokens.accent,
                          color: tokens.accent,
                        }}
                        className="px-2.5 py-0.5 rounded-lg border text-[11px] font-extrabold"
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
                          className="px-2.5 py-0.5 rounded-lg border text-[11px] font-bold inline-flex items-center gap-1"
                        >
                          <BookOpen className="w-3 h-3" />
                          <span>Juga Kreator</span>
                        </span>
                      )}
                    </div>
                  </div>
                </div>

                {hasAuthorProfile && (
                  <Link
                    href={`/author-profile/${u.id ?? userId}`}
                    className="pop-btn-primary px-4 py-2 text-xs inline-flex items-center gap-1.5 self-start sm:self-end"
                  >
                    <BookOpen className="w-3.5 h-3.5" />
                    <span>Lihat Profil Kreator</span>
                  </Link>
                )}
              </div>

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
                  Pembaca aktif di Altverse.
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
                    if (entry.is_visible === false || entry.is_visible === 'false') {
                      return '';
                    }
                    return String(entry.url ?? '').trim();
                  }
                  return '';
                };
                const items = [
                  { key: 'instagram', label: 'IG', icon: Camera, url: getVisibleUrl('instagram') },
                  { key: 'tiktok', label: 'TikTok', icon: Music2, url: getVisibleUrl('tiktok') },
                  { key: 'wattpad', label: 'Wattpad', icon: BookOpen, url: getVisibleUrl('wattpad') },
                  { key: 'twitter', label: 'X', icon: AtSign, url: getVisibleUrl('twitter') },
                  { key: 'website', label: 'Web', icon: Globe, url: getVisibleUrl('website') },
                ].filter((item) => item.url.length > 0);

                if (items.length === 0) return null;

                return (
                  <div className="flex flex-wrap items-center gap-2">
                    {items.map((item) => {
                      const Icon = item.icon;
                      const href = item.url.startsWith('http') ? item.url : `https://${item.url}`;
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

              {/* Reader Stats Grid */}
              <div
                style={{
                  backgroundColor: tokens.surfaceAlt,
                  borderColor: tokens.border,
                }}
                className="grid grid-cols-2 sm:grid-cols-4 gap-3 p-4 rounded-2xl border"
              >
                <div className="text-center">
                  <div className="text-lg font-display font-extrabold">
                    {Number(profile?.following_count ?? 0)}
                  </div>
                  <div
                    style={{ color: tokens.textSecondary }}
                    className="text-[11px] font-semibold inline-flex items-center gap-1"
                  >
                    <Users className="w-3 h-3" />
                    <span>Mengikuti</span>
                  </div>
                </div>
                <div className="text-center">
                  <div className="text-lg font-display font-extrabold">
                    {Number(profile?.bookmarks_count ?? 0)}
                  </div>
                  <div
                    style={{ color: tokens.textSecondary }}
                    className="text-[11px] font-semibold inline-flex items-center gap-1"
                  >
                    <Bookmark className="w-3 h-3" />
                    <span>Bookmarks</span>
                  </div>
                </div>
                <div className="text-center">
                  <div className="text-lg font-display font-extrabold">
                    {Number(profile?.unlocked_count ?? 0)}
                  </div>
                  <div
                    style={{ color: tokens.textSecondary }}
                    className="text-[11px] font-semibold inline-flex items-center gap-1"
                  >
                    <Unlock className="w-3 h-3" />
                    <span>Unlocked</span>
                  </div>
                </div>
                <div className="text-center">
                  <div
                    style={{ color: tokens.accent }}
                    className="text-lg font-display font-extrabold"
                  >
                    {Number(u.exp_points ?? u.lifetime_xp ?? u.xp ?? 0).toLocaleString('id-ID')}
                  </div>
                  <div
                    style={{ color: tokens.textSecondary }}
                    className="text-[11px] font-semibold inline-flex items-center gap-1"
                  >
                    <Sparkles className="w-3 h-3" />
                    <span>XP</span>
                  </div>
                </div>
              </div>

              {/* Kreator yang Diikuti Showcase */}
              <div
                className="space-y-3 pt-4 border-t"
                style={{ borderColor: tokens.border }}
              >
                <div className="text-xs font-extrabold flex items-center gap-1.5">
                  <Users style={{ color: tokens.accent }} className="w-4 h-4" />
                  <span>Kreator yang Diikuti</span>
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
                    Pembaca ini belum mengikuti author mana pun.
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
                              {Number(a.series_count ?? 0)} series
                            </div>
                          </div>
                        </Link>
                      );
                    })}
                  </div>
                )}
              </div>

              {/* Achievements & Badges (always rendered) */}
              <div
                className="space-y-3 pt-4 border-t"
                style={{ borderColor: tokens.border }}
              >
                <div className="text-xs font-extrabold flex items-center gap-1.5">
                  <Award style={{ color: tokens.accent }} className="w-4 h-4" />
                  <span>Achievements & Badges</span>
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
                    Belum ada badge yang tersemat di profil ini.
                  </div>
                ) : (
                  <div className="flex flex-wrap gap-2">
                    {badges.map((b: any, i: number) => (
                      <span
                        key={b.id ?? i}
                        style={{
                          backgroundColor: tokens.surfaceAlt,
                          borderColor: tokens.border,
                        }}
                        className="px-3 py-1.5 rounded-xl border text-xs font-bold"
                      >
                        {b.name || b.badge?.name || 'Badge'}
                      </span>
                    ))}
                  </div>
                )}
              </div>
            </div>
          </div>
        )}
      </div>
    </AppShell>
  );
}
