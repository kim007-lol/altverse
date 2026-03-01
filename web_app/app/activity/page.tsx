"use client";

import React, { useEffect, useState } from "react";
import Link from "next/link";
import { MessageSquare, Users, Flag, Trash2, UserMinus } from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/layout/app-shell";
import { apiDelete, apiGet, apiPost, resolveMediaUrl } from "@/lib/api-client";
import { useAuthStore } from "@/lib/auth-store";
import { useThemeStore } from "@/lib/theme-store";
import { useTranslation } from "@/lib/use-translation";

type ActTab = "comments" | "following" | "followers" | "reports";

export default function ActivityPage() {
  const { user } = useAuthStore();
  const tokens = useThemeStore((s) => s.tokens);
  const { t, tr, formatNumber } = useTranslation();
  const isAuthorMode = user?.role === "author";

  const [tab, setTab] = useState<ActTab>("comments");
  const [comments, setComments] = useState<any[]>([]);
  const [following, setFollowing] = useState<any[]>([]);
  const [followers, setFollowers] = useState<any[]>([]);
  const [reports, setReports] = useState<any[]>([]);
  const [busyId, setBusyId] = useState<number | null>(null);

  useEffect(() => {
    if (typeof window === "undefined") return;
    const requested = new URLSearchParams(window.location.search).get("tab");
    if (requested === "following" && !isAuthorMode) {
      setTab("following");
    } else if (requested === "followers" && isAuthorMode) {
      setTab("followers");
    } else if (requested === "reports") {
      setTab("reports");
    } else if (requested === "comments") {
      setTab("comments");
    }
  }, [isAuthorMode]);

  useEffect(() => {
    if (isAuthorMode && tab === "following") {
      setTab("followers");
    } else if (!isAuthorMode && tab === "followers") {
      setTab("following");
    }
  }, [isAuthorMode, tab]);

  useEffect(() => {
    if (!user) return;
    if (tab === "comments") {
      apiGet("reader/my-comments").then((res) => {
        if (res.success) {
          setComments(
            Array.isArray(res.data)
              ? res.data
              : Array.isArray(res.data?.data)
              ? res.data.data
              : Array.isArray(res.data?.comments)
              ? res.data.comments
              : []
          );
        }
      });
    } else if (tab === "following" && !isAuthorMode) {
      apiGet("reader/following").then((res) => {
        if (res.success) {
          setFollowing(
            Array.isArray(res.data)
              ? res.data
              : Array.isArray(res.data?.data)
              ? res.data.data
              : Array.isArray(res.data?.users)
              ? res.data.users
              : []
          );
        }
      });
    } else if (tab === "followers" && isAuthorMode) {
      apiGet("author/followers").then((res) => {
        if (res.success) {
          setFollowers(
            Array.isArray(res.data)
              ? res.data
              : Array.isArray(res.data?.data)
              ? res.data.data
              : Array.isArray(res.data?.users)
              ? res.data.users
              : []
          );
        }
      });
    } else if (tab === "reports") {
      apiGet("reports").then((res) => {
        if (res.success) {
          setReports(
            Array.isArray(res.data)
              ? res.data
              : Array.isArray(res.data?.data)
              ? res.data.data
              : Array.isArray(res.data?.reports)
              ? res.data.reports
              : []
          );
        }
      });
    }
  }, [tab, user, isAuthorMode]);

  const handleUnfollowAuthor = async (authorId: number) => {
    if (!authorId || busyId === authorId || isAuthorMode) return;
    setBusyId(authorId);
    try {
      const res = await apiPost(`reader/follow/${authorId}/toggle`, {});
      if (res.success) {
        setFollowing((prev) =>
          prev.filter((item) => {
            const p = item.following ?? item.followed ?? item.user ?? item;
            return Number(p.id ?? item.followed_id ?? item.id) !== authorId;
          })
        );
        toast.success(t.activity.unfollowedToast);
      } else {
        toast.error(res.message || t.activity.unfollowFailedToast);
      }
    } finally {
      setBusyId(null);
    }
  };

  const handleRemoveFollower = async (followerId: number, label: string) => {
    if (!followerId || busyId === followerId || !isAuthorMode) return;
    if (
      typeof window !== "undefined" &&
      !window.confirm(t.activity.confirmRemoveFollower(label))
    ) {
      return;
    }
    setBusyId(followerId);
    try {
      const res = await apiDelete(`author/followers/${followerId}`);
      if (res.success) {
        setFollowers((prev) =>
          prev.filter((item) => {
            const p = item.follower ?? item.user ?? item;
            return Number(p.id ?? item.follower_id ?? item.id) !== followerId;
          })
        );
        toast.success(t.activity.followerRemovedToast);
      } else {
        toast.error(res.message || t.activity.removeFollowerFailedToast);
      }
    } finally {
      setBusyId(null);
    }
  };

  const visibleTabs = [
    { id: "comments", label: t.activity.tabMyComments, icon: MessageSquare },
    isAuthorMode
      ? { id: "followers", label: t.activity.tabMyFollowers, icon: Users }
      : { id: "following", label: t.activity.tabFollowedCreators, icon: Users },
    { id: "reports", label: t.activity.tabMyReports, icon: Flag },
  ];

  return (
    <AppShell>
      <div className="space-y-6">
        <div>
          <h1 className="font-display text-2xl font-extrabold">
            {t.activity.title}
          </h1>
          <p style={{ color: tokens.textSecondary }} className="text-xs">
            {isAuthorMode
              ? t.activity.subtitleAuthor
              : t.activity.subtitleReader}
          </p>
        </div>

        <div className="flex flex-wrap gap-2">
          {visibleTabs.map((tabItem) => {
            const Icon = tabItem.icon;
            const active = tab === tabItem.id;
            return (
              <button
                key={tabItem.id}
                onClick={() => setTab(tabItem.id as ActTab)}
                style={{
                  backgroundColor: active ? tokens.accent : tokens.surface,
                  color: active ? "#fff" : tokens.textPrimary,
                  borderColor: active ? tokens.accent : tokens.border,
                }}
                className="px-4 py-2 rounded-xl border text-xs font-extrabold flex items-center gap-1.5 cursor-pointer"
              >
                <Icon className="w-3.5 h-3.5" />
                <span>{tabItem.label}</span>
              </button>
            );
          })}
        </div>

        {tab === "comments" && (
          <div className="space-y-3">
            {comments.length === 0 ? (
              <div className="pop-card p-8 text-center text-xs">
                {t.activity.emptyComments}
              </div>
            ) : (
              comments.map((c: any) => (
                <div
                  key={c.id}
                  className="pop-card p-4 flex items-center justify-between gap-4 text-xs"
                >
                  <div className="space-y-1">
                    <div className="font-bold">{c.content || c.text}</div>
                    <div style={{ color: tokens.textSecondary }}>
                      {c.series_title ? `${c.series_title} · ` : ""}
                      {c.episode_title || `${t.common.episode} #${c.episode_number || c.episode_id}`}
                    </div>
                  </div>
                  <button
                    onClick={async () => {
                      const res = await apiDelete(`comments/${c.id}`);
                      if (res.success) {
                        setComments((prev) => prev.filter((x) => x.id !== c.id));
                        toast.success(t.activity.commentDeletedToast);
                      }
                    }}
                    style={{ color: tokens.danger }}
                    className="p-2 cursor-pointer"
                  >
                    <Trash2 className="w-4 h-4" />
                  </button>
                </div>
              ))
            )}
          </div>
        )}

        {(tab === "following" || tab === "followers") && (
          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-3">
            {(tab === "following" ? following : followers).length === 0 ? (
              <div className="col-span-full pop-card p-8 text-center text-xs">
                {tab === "followers"
                  ? t.activity.emptyFollowersAuthor
                  : t.activity.emptyFollowingReader}
              </div>
            ) : (
              (tab === "following" ? following : followers).map(
                (u: any, idx: number) => {
                  const person =
                    tab === "followers"
                      ? u.follower ?? u.user ?? u
                      : u.following ?? u.followed ?? u.user ?? u;
                  const pid = Number(
                    person.id ??
                      (tab === "followers" ? u.follower_id : u.followed_id) ??
                      u.id ??
                      0
                  );
                  const label =
                    tab === "following"
                      ? person.pen_name ||
                        person.display_name ||
                        person.name ||
                        person.username ||
                        "Author"
                      : person.display_name ||
                        person.name ||
                        person.username ||
                        t.activity.readerFallback;
                  const profileHref =
                    tab === "following" ? `/author-profile/${pid}` : `/u/${pid}`;
                  const isBusy = busyId === pid;
                  return (
                    <div
                      key={pid || idx}
                      className="pop-card p-4 flex items-center justify-between gap-3 text-xs"
                    >
                      <Link
                        href={profileHref}
                        className="flex items-center gap-3 min-w-0 flex-1 hover:opacity-85"
                      >
                        {person.avatar_url ? (
                          <img
                            src={resolveMediaUrl(person.avatar_url)}
                            alt={label}
                            className="w-10 h-10 rounded-full object-cover shrink-0 border"
                            style={{ borderColor: tokens.border }}
                          />
                        ) : (
                          <div
                            style={{ backgroundColor: tokens.accent }}
                            className="w-10 h-10 rounded-full flex items-center justify-center text-white font-display font-black text-sm shrink-0"
                          >
                            {String(label).charAt(0).toUpperCase()}
                          </div>
                        )}
                        <div className="min-w-0">
                          <div className="font-extrabold truncate">{label}</div>
                          <div
                            style={{ color: tokens.textSecondary }}
                            className="text-[11px] truncate"
                          >
                            {tab === "following"
                              ? `${formatNumber(u.followers_count ?? person.followers_count ?? 0)} ${tr("followers", "pengikut")} • ${formatNumber(u.series_count ?? person.series_count ?? 0)} ${tr("series", "karya")}`
                              : `${person.username ? `@${person.username} • ` : ""}Lv.${person.level ?? 1}`}
                          </div>
                        </div>
                      </Link>
                      {pid > 0 && (
                        <button
                          type="button"
                          disabled={isBusy}
                          onClick={() =>
                            tab === "following"
                              ? handleUnfollowAuthor(pid)
                              : handleRemoveFollower(pid, String(label))
                          }
                          style={{
                            backgroundColor: tokens.surfaceAlt,
                            borderColor: tokens.border,
                            color:
                              tab === "followers"
                                ? tokens.danger
                                : tokens.textPrimary,
                          }}
                          className="px-2.5 py-1.5 rounded-lg border text-[11px] font-bold inline-flex items-center gap-1 shrink-0 cursor-pointer hover:opacity-85 disabled:opacity-50"
                        >
                          <UserMinus className="w-3.5 h-3.5" />
                          <span>{tab === "followers" ? t.activity.removeBtn : t.activity.unfollowBtn}</span>
                        </button>
                      )}
                    </div>
                  );
                }
              )
            )}
          </div>
        )}

        {tab === "reports" && (
          <div className="space-y-3">
            {reports.length === 0 ? (
              <div className="pop-card p-8 text-center text-xs">
                {t.activity.emptyReports}
              </div>
            ) : (
              reports.map((r: any) => {
                const localizeTarget = (raw?: string) => {
                  switch (String(raw ?? "").toLowerCase()) {
                    case "series":
                      return tr("Series", "Seri");
                    case "episode":
                      return tr("Episode", "Episode");
                    case "comment":
                      return tr("Comment", "Komentar");
                    case "panel_comment":
                      return tr("Panel Comment", "Komentar Panel");
                    case "user":
                      return tr("User", "Pengguna");
                    default:
                      return raw || "";
                  }
                };
                const localizeStatus = (raw?: string) => {
                  switch (String(raw ?? "pending").toLowerCase()) {
                    case "pending":
                      return tr("Pending Review", "Menunggu Tinjauan");
                    case "resolved":
                      return tr("Resolved", "Ditindaklanjuti");
                    case "dismissed":
                    case "rejected":
                      return tr("Dismissed", "Ditutup");
                    default:
                      return raw || tr("Pending Review", "Menunggu Tinjauan");
                  }
                };
                const localizeReason = (raw?: string) => {
                  const val = String(raw ?? "");
                  const lower = val.toLowerCase();
                  if (lower === "spam") return tr("Spam", "Spam");
                  if (lower === "harassment") return tr("Harassment", "Pelecehan");
                  if (lower === "inappropriate") return tr("Inappropriate Content", "Konten Tidak Pantas");
                  if (lower === "copyright") return tr("Copyright Infringement", "Pelanggaran Hak Cipta");
                  if (lower === "hate_speech") return tr("Hate Speech", "Ujaran Kebencian");
                  if (lower === "nsfw") return tr("NSFW / Explicit Content", "Konten Dewasa / NSFW");
                  if (lower === "other") return tr("Other", "Lainnya");
                  return val;
                };
                return (
                  <div
                    key={r.id}
                    className="pop-card p-4 flex items-center justify-between text-xs"
                  >
                    <div>
                      <div className="font-bold">
                        {localizeReason(r.reason)}
                        {r.target_type ? ` (${localizeTarget(r.target_type)} #${r.target_id})` : ""}
                      </div>
                      {r.description ? (
                        <div className="text-[11px] opacity-85 mt-0.5">{r.description}</div>
                      ) : null}
                      <div style={{ color: tokens.textSecondary }}>
                        {t.activity.statusLabel} {localizeStatus(r.status)}
                      </div>
                    </div>
                    <button
                      onClick={async () => {
                        const res = await apiDelete(`reports/${r.id}`);
                        if (res.success) {
                          setReports((prev) => prev.filter((x) => x.id !== r.id));
                          toast.success(t.activity.reportCancelledToast);
                        }
                      }}
                      style={{ color: tokens.danger }}
                      className="p-1.5 cursor-pointer"
                    >
                      <Trash2 className="w-4 h-4" />
                    </button>
                  </div>
                );
              })
            )}
          </div>
        )}
      </div>
    </AppShell>
  );
}

