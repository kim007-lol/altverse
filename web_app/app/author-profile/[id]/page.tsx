"use client";

import React, { useEffect, useState } from "react";
import { useParams, useRouter } from "next/navigation";
import {
  ArrowLeft,
  UserPlus,
  UserCheck,
  Award,
  Trophy,
  Eye,
  Layers,
  Users,
} from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/layout/app-shell";
import { SeriesCard } from "@/components/shared/series-card";
import {
  apiGet,
  apiPost,
  getCached,
  resolveMediaUrl,
} from "@/lib/api-client";
import { useAuthStore } from "@/lib/auth-store";
import { useThemeStore } from "@/lib/theme-store";

export default function AuthorPublicProfilePage() {
  const params = useParams();
  const router = useRouter();
  const authorId = Number(params?.id);
  const { user } = useAuthStore();
  const tokens = useThemeStore((s) => s.getTokens());

  const cached = getCached(`reader/author/${authorId}/profile`);
  const [profile, setProfile] = useState<any>(() => cached?.data ?? null);
  const [isFollowing, setIsFollowing] = useState<boolean>(
    Boolean(cached?.data?.is_following)
  );
  const [followersCount, setFollowersCount] = useState<number>(
    Number(cached?.data?.followers_count ?? 0)
  );
  const [isLoading, setIsLoading] = useState<boolean>(!cached?.data);

  useEffect(() => {
    if (!authorId) return;
    let mounted = true;
    apiGet(`reader/author/${authorId}/profile`).then((res) => {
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
  }, [authorId]);

  const handleToggleFollow = async () => {
    if (!user) {
      toast.info("Silakan login untuk mengikuti kreator ini");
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

  const author = profile?.author ?? profile?.user ?? profile ?? {};
  const seriesList: any[] = Array.isArray(profile?.series)
    ? profile.series
    : [];
  const topSupporters: any[] = Array.isArray(profile?.top_supporters)
    ? profile.top_supporters
    : [];
  const banner = resolveMediaUrl(author.banner_url || profile?.banner_url);
  const avatar = resolveMediaUrl(author.avatar_url || profile?.avatar_url);
  const name =
    author.display_name || author.name || author.username || "Author Altverse";

  return (
    <AppShell>
      <div className="space-y-6">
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
            className="h-64 rounded-2xl animate-pulse"
          />
        ) : (
          <>
            {/* Banner & Profile Header */}
            <div className="pop-card overflow-hidden">
              <div
                style={{ backgroundColor: tokens.surfaceAlt }}
                className="h-36 sm:h-48 w-full relative overflow-hidden"
              >
                {banner && (
                  <img
                    src={banner}
                    alt={name}
                    className="w-full h-full object-cover"
                  />
                )}
              </div>

              <div className="p-5 sm:p-6 -mt-12 relative flex flex-col sm:flex-row sm:items-end justify-between gap-4">
                <div className="flex items-end gap-4">
                  <div
                    style={{
                      backgroundColor: tokens.surface,
                      borderColor: tokens.border,
                    }}
                    className="w-20 h-20 sm:w-24 sm:h-24 rounded-2xl border-4 overflow-hidden shrink-0 flex items-center justify-center shadow-md"
                  >
                    {avatar ? (
                      <img
                        src={avatar}
                        alt={name}
                        className="w-full h-full object-cover"
                      />
                    ) : (
                      <span className="font-display font-black text-2xl">
                        {name.charAt(0).toUpperCase()}
                      </span>
                    )}
                  </div>
                  <div className="space-y-1">
                    <div className="flex items-center gap-2 flex-wrap">
                      <h1 className="font-display text-xl sm:text-2xl font-extrabold">
                        {name}
                      </h1>
                      {author.author_tier && (
                        <span
                          style={{
                            backgroundColor: tokens.accent,
                            color: "#fff",
                          }}
                          className="px-2.5 py-0.5 rounded-full text-[10px] font-extrabold uppercase inline-flex items-center gap-1"
                        >
                          <Award className="w-3 h-3" />
                          <span>Tier {author.author_tier}</span>
                        </span>
                      )}
                    </div>
                    <p
                      style={{ color: tokens.textSecondary }}
                      className="text-xs"
                    >
                      @{author.username || "creator"}
                    </p>
                  </div>
                </div>

                {user?.id !== authorId && (
                  <button
                    onClick={handleToggleFollow}
                    className="pop-btn-primary px-5 py-2.5 text-xs inline-flex items-center gap-2 self-start sm:self-auto cursor-pointer"
                  >
                    {isFollowing ? (
                      <>
                        <UserCheck className="w-4 h-4" />
                        <span>Mengikuti</span>
                      </>
                    ) : (
                      <>
                        <UserPlus className="w-4 h-4" />
                        <span>Ikuti Kreator</span>
                      </>
                    )}
                  </button>
                )}
              </div>

              <div className="px-5 sm:px-6 pb-6 space-y-4">
                {author.bio && (
                  <p
                    style={{ color: tokens.textSecondary }}
                    className="text-xs sm:text-sm leading-relaxed"
                  >
                    {author.bio}
                  </p>
                )}

                <div className="flex flex-wrap gap-6 text-xs font-bold pt-2">
                  <span className="flex items-center gap-1.5">
                    <Users
                      style={{ color: tokens.accent }}
                      className="w-4 h-4"
                    />
                    <span>{followersCount.toLocaleString("id-ID")} Pengikut</span>
                  </span>
                  <span className="flex items-center gap-1.5">
                    <Layers
                      style={{ color: tokens.accent }}
                      className="w-4 h-4"
                    />
                    <span>{seriesList.length} Karya</span>
                  </span>
                  <span className="flex items-center gap-1.5">
                    <Eye style={{ color: tokens.accent }} className="w-4 h-4" />
                    <span>
                      {Number(
                        profile?.total_views ?? author.total_views ?? 0
                      ).toLocaleString("id-ID")}{" "}
                      Total Views
                    </span>
                  </span>
                </div>
              </div>
            </div>

            {/* Top Supporters Podium */}
            {topSupporters.length > 0 && (
              <div className="pop-card p-5 space-y-3">
                <h2 className="font-display font-extrabold text-sm flex items-center gap-2">
                  <Trophy className="w-4 h-4 text-amber-400" />
                  <span>Top Supporter Kreator Ini</span>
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
                          {u.display_name || u.name || u.username || "Reader"}
                        </span>
                        <span className="font-extrabold text-amber-400">
                          {Number(
                            sup.total_coins ?? sup.amount ?? 0
                          ).toLocaleString("id-ID")}{" "}
                          Koin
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
                Karya oleh {name}
              </h2>
              {seriesList.length === 0 ? (
                <div className="pop-card p-8 text-center text-xs">
                  Belum ada karya yang dipublikasikan.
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
    </AppShell>
  );
}

