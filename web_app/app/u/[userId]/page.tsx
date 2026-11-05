"use client";

import React, { useEffect, useState } from "react";
import { useParams, useRouter } from "next/navigation";
import { ArrowLeft, Award, Sparkles, Users } from "lucide-react";
import { AppShell } from "@/components/layout/app-shell";
import { apiGet, getCached, resolveMediaUrl } from "@/lib/api-client";
import { useThemeStore } from "@/lib/theme-store";

export default function PublicReaderProfilePage() {
  const params = useParams();
  const router = useRouter();
  const userId = Number(params?.userId);
  const tokens = useThemeStore((s) => s.getTokens());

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
  const name = u.display_name || u.name || u.username || "Reader Altverse";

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
          <div className="pop-card p-6 sm:p-8 space-y-6">
            <div className="flex items-center gap-4">
              {u.avatar_url ? (
                <img
                  src={resolveMediaUrl(u.avatar_url)}
                  alt={name}
                  className="w-20 h-20 rounded-2xl object-cover"
                />
              ) : (
                <div
                  style={{ backgroundColor: tokens.accent }}
                  className="w-20 h-20 rounded-2xl flex items-center justify-center text-white font-display font-black text-2xl"
                >
                  {name.charAt(0).toUpperCase()}
                </div>
              )}
              <div className="space-y-1">
                <h1 className="font-display text-xl font-extrabold">{name}</h1>
                <div
                  style={{ color: tokens.textSecondary }}
                  className="text-xs"
                >
                  @{u.username || "reader"}
                </div>
                <div className="flex items-center gap-3 text-xs font-bold pt-1">
                  <span
                    style={{ color: tokens.accent }}
                    className="flex items-center gap-1"
                  >
                    <Sparkles className="w-3.5 h-3.5" />
                    <span>
                      {Number(u.lifetime_xp ?? u.xp ?? 0).toLocaleString(
                        "id-ID"
                      )}{" "}
                      XP
                    </span>
                  </span>
                  <span className="flex items-center gap-1">
                    <Users className="w-3.5 h-3.5" />
                    <span>
                      {Number(profile?.followers_count ?? 0)} Pengikut
                    </span>
                  </span>
                </div>
              </div>
            </div>

            {u.bio && (
              <p
                style={{ color: tokens.textSecondary }}
                className="text-xs leading-relaxed"
              >
                {u.bio}
              </p>
            )}

            {badges.length > 0 && (
              <div className="space-y-2 pt-3 border-t" style={{ borderColor: tokens.border }}>
                <div className="text-xs font-extrabold flex items-center gap-1.5">
                  <Award style={{ color: tokens.accent }} className="w-4 h-4" />
                  <span>Badge Tersemat</span>
                </div>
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
                      {b.name || b.badge?.name || "Badge"}
                    </span>
                  ))}
                </div>
              </div>
            )}
          </div>
        )}
      </div>
    </AppShell>
  );
}

