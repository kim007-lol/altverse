"use client";

import React, { useEffect, useState } from "react";
import { Award, Pin, Check } from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/layout/app-shell";
import { apiGet, apiPost, getCached } from "@/lib/api-client";
import { useAuthStore } from "@/lib/auth-store";
import { useThemeStore } from "@/lib/theme-store";

export default function BadgesPage() {
  const { user } = useAuthStore();
  const tokens = useThemeStore((s) => s.getTokens());

  const extractBadges = (d: any): any[] => {
    if (!d) return [];
    if (Array.isArray(d)) return d;
    if (Array.isArray(d.badges)) return d.badges;
    if (Array.isArray(d.items)) return d.items;
    return [];
  };

  const cached = getCached("wallet/badges");
  const [badges, setBadges] = useState<any[]>(() =>
    extractBadges(cached?.data)
  );
  const [isLoading, setIsLoading] = useState<boolean>(
    extractBadges(cached?.data).length === 0
  );

  const loadBadges = async (force = false) => {
    const res = await apiGet("wallet/badges", undefined, {
      forceRefresh: force,
    });
    if (res.success) {
      setBadges(extractBadges(res.data));
    }
    setIsLoading(false);
  };

  useEffect(() => {
    if (!user) {
      setIsLoading(false);
      return;
    }
    loadBadges();
  }, [user]);

  const handlePinBadge = async (badgeId: number) => {
    const res = await apiPost(`users/badges/${badgeId}/pin`, {});
    if (res.success) {
      toast.success("Status pin badge berhasil diperbarui!");
      loadBadges(true);
    } else {
      toast.error(res.message || "Gagal menyematkan badge");
    }
  };

  return (
    <AppShell>
      <div className="space-y-6">
        <div>
          <h1 className="font-display text-2xl font-extrabold flex items-center gap-2">
            <Award style={{ color: tokens.accent }} className="w-6 h-6" />
            <span>Koleksi Badge & Lencana</span>
          </h1>
          <p style={{ color: tokens.textSecondary }} className="text-xs">
            Sematkan badge terbaikmu agar tampil di profil publik dan komentar
          </p>
        </div>

        {isLoading ? (
          <div className="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-4 gap-4">
            {Array.from({ length: 8 }).map((_, i) => (
              <div
                key={i}
                style={{ backgroundColor: tokens.surface }}
                className="h-36 rounded-2xl animate-pulse"
              />
            ))}
          </div>
        ) : badges.length === 0 ? (
          <div className="pop-card p-8 text-center text-xs">
            Belum ada badge yang tersedia.
          </div>
        ) : (
          <div className="grid grid-cols-1 sm:grid-cols-2 md:grid-cols-3 lg:grid-cols-4 gap-4">
            {badges.map((b: any, idx: number) => {
              const badgeObj = b.badge ?? b;
              const id = badgeObj.id ?? b.id;
              const unlocked = Boolean(b.unlocked ?? b.is_earned ?? true);
              const pinned = Boolean(b.is_pinned ?? b.pinned);

              return (
                <div
                  key={id ?? idx}
                  className={`pop-card p-5 flex flex-col justify-between space-y-3 ${
                    unlocked ? "" : "opacity-55"
                  }`}
                >
                  <div className="space-y-2">
                    <div
                      style={{ backgroundColor: tokens.surfaceAlt }}
                      className="w-12 h-12 rounded-2xl flex items-center justify-center"
                    >
                      <Award
                        style={{ color: tokens.accent }}
                        className="w-6 h-6"
                      />
                    </div>
                    <div className="font-display font-extrabold text-sm">
                      {badgeObj.name || "Badge Altverse"}
                    </div>
                    <p
                      style={{ color: tokens.textSecondary }}
                      className="text-xs leading-relaxed"
                    >
                      {badgeObj.description || "Lencana pencapaian komunitas."}
                    </p>
                  </div>

                  {unlocked && id && (
                    <button
                      onClick={() => handlePinBadge(Number(id))}
                      style={{
                        backgroundColor: pinned
                          ? tokens.accent
                          : tokens.surfaceAlt,
                        color: pinned ? "#fff" : tokens.textPrimary,
                        borderColor: pinned ? tokens.accent : tokens.border,
                      }}
                      className="w-full py-2 rounded-xl border text-xs font-bold flex items-center justify-center gap-1.5 cursor-pointer"
                    >
                      {pinned ? (
                        <>
                          <Check className="w-3.5 h-3.5" />
                          <span>Tersemat di Profil</span>
                        </>
                      ) : (
                        <>
                          <Pin className="w-3.5 h-3.5" />
                          <span>Sematkan ke Profil</span>
                        </>
                      )}
                    </button>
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

