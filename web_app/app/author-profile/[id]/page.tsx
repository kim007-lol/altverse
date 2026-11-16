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
  Eye,
  Layers,
  Users,
  Coins,
  Camera,
  Music2,
  BookOpen,
  AtSign,
  Globe,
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
  const { user, refreshProfile } = useAuthStore();
  const tokens = useThemeStore((s) => s.tokens);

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
    if (user.role === "author") {
      toast.error(
        "Hanya akun mode Reader yang dapat mengikuti kreator. Beralih ke mode Reader terlebih dahulu."
      );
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
      toast.info("Silakan login untuk mengirim tip koin");
      return;
    }
    const currentCoins = Number(user?.coins ?? user?.coin_balance ?? 0);
    if (tipAmount > currentCoins) {
      toast.error(
        `Saldo koinmu (${currentCoins}) tidak mencukupi untuk kirim tip ${tipAmount} Koin.`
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
        toast.success(`Berhasil mengirim ${tipAmount} Koin ke kreator!`);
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
        toast.error(res.message || "Gagal mengirim tip");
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
  const banner = resolveMediaUrl(author.banner_url || profile?.banner_url);
  const avatar = resolveMediaUrl(author.avatar_url || profile?.avatar_url);
  const name =
    author.pen_name || author.display_name || author.name || author.username || "Author Altverse";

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

                {user?.id === authorId ? (
                  user?.role === "author" && (
                    <button
                      type="button"
                      onClick={() => router.push("/activity?tab=followers")}
                      style={{
                        backgroundColor: tokens.surfaceAlt,
                        borderColor: tokens.border,
                      }}
                      className="px-4 py-2.5 rounded-xl border-[1.5px] text-xs font-extrabold inline-flex items-center gap-1.5 cursor-pointer hover:opacity-90 self-start sm:self-auto"
                    >
                      <Users className="w-4 h-4" style={{ color: tokens.accent }} />
                      <span>Kelola Pengikut ({followersCount})</span>
                    </button>
                  )
                ) : (
                  <div className="flex flex-wrap items-center gap-2 self-start sm:self-auto">
                    <button
                      type="button"
                      onClick={() => {
                        if (!user) {
                          toast.info("Silakan login untuk memberi tip kreator ini");
                          return;
                        }
                        setShowTipModal(true);
                      }}
                      style={{
                        backgroundColor: tokens.surfaceAlt,
                        borderColor: tokens.border,
                      }}
                      className="px-4 py-2.5 rounded-xl border-[1.5px] text-xs font-extrabold inline-flex items-center gap-1.5 cursor-pointer hover:opacity-90"
                    >
                      <Coins className="w-4 h-4 text-amber-500" />
                      <span>Tip Koin</span>
                    </button>
                    {user?.role === "author" ? (
                      <span
                        style={{
                          backgroundColor: tokens.surfaceAlt,
                          borderColor: tokens.border,
                          color: tokens.textSecondary,
                        }}
                        className="px-3.5 py-2 rounded-xl border text-[11px] font-bold"
                      >
                        Mode Author • Beralih ke Reader untuk Follow
                      </span>
                    ) : (
                      <button
                        onClick={handleToggleFollow}
                        className="pop-btn-primary px-5 py-2.5 text-xs inline-flex items-center gap-2 cursor-pointer"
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
                    <div className="flex flex-wrap items-center gap-2 pt-1">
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
                            sup.total_coins ?? sup.total_spend ?? sup.amount ?? 0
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

      {showTipModal && (
        <div className="fixed inset-0 z-50 bg-black/60 flex items-center justify-center p-4">
          <form
            onSubmit={handleSendTip}
            style={{ backgroundColor: tokens.surface }}
            className="pop-card max-w-sm w-full p-5 space-y-4"
          >
            <h3 className="font-display font-extrabold text-base flex items-center gap-2">
              <Coins className="w-5 h-5 text-amber-400" />
              <span>Beri Tip Koin ke {name}</span>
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
                    <span style={{ color: tokens.textSecondary }}>Saldo Koinmu</span>
                    <strong className="text-amber-400">
                      {userCoins.toLocaleString("id-ID")} Koin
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
                        {amt} Koin
                      </button>
                    ))}
                  </div>
                  {!enough && (
                    <div className="p-2.5 rounded-xl border border-rose-500/40 bg-rose-500/10 text-[11px] space-y-1.5">
                      <p className="font-bold text-rose-400">
                        Saldo koin tidak mencukupi ({userCoins} &lt; {tipAmount} Koin).
                      </p>
                      <Link
                        href="/wallet"
                        className="inline-block font-extrabold underline text-amber-400"
                      >
                        Top-Up Koin di Dompet →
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
              placeholder="Pesan semangat untuk author..."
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
                Batal
              </button>
              <button
                type="submit"
                disabled={isSendingTip || Number(user?.coins ?? user?.coin_balance ?? 0) < tipAmount}
                className="pop-btn-primary px-4 py-2 text-xs cursor-pointer disabled:opacity-50"
              >
                {isSendingTip ? "Mengirim..." : `Kirim ${tipAmount} Koin`}
              </button>
            </div>
          </form>
        </div>
      )}
    </AppShell>
  );
}

