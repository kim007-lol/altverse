"use client";

import React, { useEffect, useState } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { Award, Pin, Check, Lock, Sparkles, LogIn } from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/layout/app-shell";
import { apiGet, apiPost, getCached } from "@/lib/api-client";
import { useAuthStore } from "@/lib/auth-store";
import { useThemeStore } from "@/lib/theme-store";

export default function BadgesPage() {
  const router = useRouter();
  const { user } = useAuthStore();
  const tokens = useThemeStore((s) => s.tokens);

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
    loadBadges(Boolean(user));
  }, [user?.id]);

  const handlePinBadge = async (badgeId: number, currentlyPinned: boolean) => {
    if (!user) {
      toast.info("Silakan masuk untuk menyematkan badge ke profil");
      router.push("/login");
      return;
    }
    const res = await apiPost(`users/badges/${badgeId}/pin`, {
      pinned: !currentlyPinned,
    });
    if (res.success) {
      toast.success(
        currentlyPinned
          ? "Sematkan badge dari profil dilepas."
          : "Badge berhasil disematkan ke profil!"
      );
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

        {!user && (
          <div
            style={{
              backgroundColor: tokens.surfaceAlt,
              borderColor: tokens.border,
            }}
            className="pop-card p-4 sm:p-5 flex flex-col sm:flex-row items-start sm:items-center justify-between gap-4 border-[1.5px]"
          >
            <div className="space-y-1">
              <div className="font-display font-extrabold text-sm flex items-center gap-2">
                <Sparkles style={{ color: tokens.accent }} className="w-4 h-4" />
                <span>Masuk untuk Mulai Mengoleksi Badge</span>
              </div>
              <p style={{ color: tokens.textSecondary }} className="text-xs">
                Selesaikan aktivitas membaca, dukung kreator favorit, dan pamerkan lencana prestisius di profilmu!
              </p>
            </div>
            <Link
              href="/login"
              className="pop-btn-primary px-4 py-2 text-xs font-bold shrink-0 flex items-center gap-1.5"
            >
              <LogIn className="w-4 h-4" />
              <span>Masuk Sekarang</span>
            </Link>
          </div>
        )}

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
              const unlocked = Boolean(b.unlocked ?? b.is_earned ?? (b.earned_at != null));
              const pinned = Boolean(b.is_pinned ?? b.pinned);

              return (
                <div
                  key={id ?? idx}
                  className={`pop-card p-5 flex flex-col justify-between space-y-3 ${
                    unlocked ? "" : "opacity-60"
                  }`}
                >
                  <div className="space-y-2">
                    <div
                      style={{ backgroundColor: tokens.surfaceAlt }}
                      className="w-12 h-12 rounded-2xl flex items-center justify-center relative"
                    >
                      <Award
                        style={{ color: unlocked ? tokens.accent : tokens.textSecondary }}
                        className="w-6 h-6"
                      />
                      {!unlocked && (
                        <div className="absolute -top-1 -right-1 bg-zinc-700 text-white p-1 rounded-full">
                          <Lock className="w-2.5 h-2.5" />
                        </div>
                      )}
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

                  {unlocked && id ? (
                    <button
                      onClick={() => handlePinBadge(Number(id), pinned)}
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
                      <span>Belum Terbuka</span>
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

