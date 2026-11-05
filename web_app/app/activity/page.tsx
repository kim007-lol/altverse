"use client";

import React, { useEffect, useState } from "react";
import Link from "next/link";
import { MessageSquare, Users, Flag, Trash2 } from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/layout/app-shell";
import { apiDelete, apiGet } from "@/lib/api-client";
import { useAuthStore } from "@/lib/auth-store";
import { useThemeStore } from "@/lib/theme-store";

type ActTab = "comments" | "following" | "followers" | "reports";

export default function ActivityPage() {
  const { user } = useAuthStore();
  const tokens = useThemeStore((s) => s.getTokens());

  const [tab, setTab] = useState<ActTab>("comments");
  const [comments, setComments] = useState<any[]>([]);
  const [following, setFollowing] = useState<any[]>([]);
  const [followers, setFollowers] = useState<any[]>([]);
  const [reports, setReports] = useState<any[]>([]);

  useEffect(() => {
    if (!user) return;
    if (tab === "comments") {
      apiGet("reader/my-comments").then((res) => {
        if (res.success) {
          setComments(
            Array.isArray(res.data)
              ? res.data
              : Array.isArray(res.data?.comments)
              ? res.data.comments
              : []
          );
        }
      });
    } else if (tab === "following") {
      apiGet("reader/following").then((res) => {
        if (res.success) {
          setFollowing(
            Array.isArray(res.data)
              ? res.data
              : Array.isArray(res.data?.users)
              ? res.data.users
              : []
          );
        }
      });
    } else if (tab === "followers") {
      apiGet("reader/followers").then((res) => {
        if (res.success) {
          setFollowers(
            Array.isArray(res.data)
              ? res.data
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
              : Array.isArray(res.data?.reports)
              ? res.data.reports
              : []
          );
        }
      });
    }
  }, [tab, user]);

  return (
    <AppShell>
      <div className="space-y-6">
        <div>
          <h1 className="font-display text-2xl font-extrabold">
            Aktivitas, Jejaring & Laporan Saya
          </h1>
          <p style={{ color: tokens.textSecondary }} className="text-xs">
            Kelola jejak komentar, daftar kreator yang diikuti, serta status laporan moderasi
          </p>
        </div>

        <div className="flex flex-wrap gap-2">
          {[
            { id: "comments", label: "Komentar Saya", icon: MessageSquare },
            { id: "following", label: "Mengikuti", icon: Users },
            { id: "followers", label: "Pengikut", icon: Users },
            { id: "reports", label: "Laporan Saya", icon: Flag },
          ].map((t) => {
            const Icon = t.icon;
            const active = tab === t.id;
            return (
              <button
                key={t.id}
                onClick={() => setTab(t.id as ActTab)}
                style={{
                  backgroundColor: active ? tokens.accent : tokens.surface,
                  color: active ? "#fff" : tokens.textPrimary,
                  borderColor: active ? tokens.accent : tokens.border,
                }}
                className="px-4 py-2 rounded-xl border text-xs font-extrabold flex items-center gap-1.5 cursor-pointer"
              >
                <Icon className="w-3.5 h-3.5" />
                <span>{t.label}</span>
              </button>
            );
          })}
        </div>

        {tab === "comments" && (
          <div className="space-y-3">
            {comments.length === 0 ? (
              <div className="pop-card p-8 text-center text-xs">
                Belum ada riwayat komentar.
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
                      Episode #{c.episode_id}
                    </div>
                  </div>
                  <button
                    onClick={async () => {
                      const res = await apiDelete(`comments/${c.id}`);
                      if (res.success) {
                        setComments((prev) => prev.filter((x) => x.id !== c.id));
                        toast.success("Komentar dihapus");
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
                Belum ada daftar pengguna pada tab ini.
              </div>
            ) : (
              (tab === "following" ? following : followers).map(
                (u: any, idx: number) => {
                  const person = u.following ?? u.follower ?? u.user ?? u;
                  const pid = person.id ?? u.id;
                  return (
                    <Link
                      key={pid ?? idx}
                      href={
                        person.role === "author"
                          ? `/author-profile/${pid}`
                          : `/u/${pid}`
                      }
                      className="pop-card p-4 flex items-center justify-between text-xs hover:opacity-90"
                    >
                      <span className="font-extrabold">
                        {person.display_name || person.name || person.username}
                      </span>
                      <span style={{ color: tokens.accent }}>Lihat Profil</span>
                    </Link>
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
                Belum ada laporan yang dikirimkan.
              </div>
            ) : (
              reports.map((r: any) => (
                <div
                  key={r.id}
                  className="pop-card p-4 flex items-center justify-between text-xs"
                >
                  <div>
                    <div className="font-bold">{r.reason}</div>
                    <div style={{ color: tokens.textSecondary }}>
                      Status: {r.status || "pending"}
                    </div>
                  </div>
                  <button
                    onClick={async () => {
                      const res = await apiDelete(`reports/${r.id}`);
                      if (res.success) {
                        setReports((prev) => prev.filter((x) => x.id !== r.id));
                        toast.success("Laporan dibatalkan");
                      }
                    }}
                    style={{ color: tokens.danger }}
                    className="p-1.5 cursor-pointer"
                  >
                    <Trash2 className="w-4 h-4" />
                  </button>
                </div>
              ))
            )}
          </div>
        )}
      </div>
    </AppShell>
  );
}

