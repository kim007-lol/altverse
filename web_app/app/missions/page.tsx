"use client";

import React, { useEffect, useState } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { Target, Sparkles, CheckCircle2, Gift, LogIn } from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/layout/app-shell";
import { apiGet, apiPost, getCached } from "@/lib/api-client";
import { useAuthStore } from "@/lib/auth-store";
import { useThemeStore } from "@/lib/theme-store";

export default function MissionsPage() {
  const router = useRouter();
  const { user, isInitialized, refreshProfile } = useAuthStore();
  const tokens = useThemeStore((s) => s.tokens);

  const extractMissions = (d: any): any[] => {
    if (!d) return [];
    if (Array.isArray(d)) return d;
    if (Array.isArray(d.missions)) return d.missions;
    if (Array.isArray(d.items)) return d.items;
    if (Array.isArray(d.data)) return d.data;
    return [];
  };

  const cached = getCached("missions");
  const [missions, setMissions] = useState<any[]>(() =>
    extractMissions(cached?.data)
  );
  const [isLoading, setIsLoading] = useState<boolean>(
    extractMissions(cached?.data).length === 0
  );
  const [isClaimingAll, setIsClaimingAll] = useState(false);

  const loadMissions = async (force = false) => {
    const res = await apiGet("missions", undefined, { forceRefresh: force });
    if (res.success) {
      setMissions(extractMissions(res.data));
    }
    setIsLoading(false);
  };

  useEffect(() => {
    loadMissions(Boolean(user));
  }, [user?.id]);

  const handleClaim = async (m: any) => {
    if (!user) {
      toast.info("Masuk terlebih dahulu untuk mengklaim hadiah misi");
      router.push("/login");
      return;
    }
    const idOrCode = m.code || m.id;
    const res = await apiPost(`missions/${idOrCode}/claim`, {});
    if (res.success) {
      toast.success(res.message || "Hadiah misi berhasil diklaim!");
      await loadMissions(true);
      await refreshProfile();
    } else {
      toast.error(res.message || "Belum memenuhi syarat klaim");
    }
  };

  const handleClaimAll = async () => {
    if (!user) {
      toast.info("Masuk terlebih dahulu untuk mengklaim hadiah misi");
      router.push("/login");
      return;
    }
    setIsClaimingAll(true);
    try {
      const res = await apiPost("missions/claim-all", {});
      if (res.success) {
        toast.success(res.message || "Semua misi selesai berhasil diklaim!");
        await loadMissions(true);
        await refreshProfile();
      } else {
        toast.info(res.message || "Tidak ada misi yang siap diklaim");
      }
    } finally {
      setIsClaimingAll(false);
    }
  };

  return (
    <AppShell>
      <div className="space-y-6">
        <div className="flex items-center justify-between gap-4 flex-wrap">
          <div>
            <h1 className="font-display text-2xl font-extrabold flex items-center gap-2">
              <Target style={{ color: tokens.accent }} className="w-6 h-6" />
              <span>Misi Harian & Pencapaian XP</span>
            </h1>
            <p style={{ color: tokens.textSecondary }} className="text-xs">
              Selesaikan misi baca dan interaksi untuk mengumpulkan XP, menaikkan level, dan memuncaki Leaderboard
            </p>
          </div>

          <button
            onClick={handleClaimAll}
            disabled={isClaimingAll}
            className="pop-btn-primary px-4 py-2.5 text-xs flex items-center gap-1.5 cursor-pointer"
          >
            <Gift className="w-4 h-4" />
            <span>
              {isClaimingAll ? "Mengklaim..." : "Klaim Semua Hadiah"}
            </span>
          </button>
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
                <Sparkles style={{ color: tokens.accent }} className="w-4 h-4" />
                <span>Masuk untuk Mulai Menyelesaikan Misi</span>
              </div>
              <p style={{ color: tokens.textSecondary }} className="text-xs">
                Kumpulkan XP harian, naikkan peringkat level profil, dan raih badge pencapaian eksklusif!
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
          <div className="space-y-3">
            {Array.from({ length: 4 }).map((_, i) => (
              <div
                key={i}
                style={{ backgroundColor: tokens.surface }}
                className="h-20 rounded-2xl animate-pulse"
              />
            ))}
          </div>
        ) : missions.length === 0 ? (
          <div className="pop-card p-8 text-center text-xs">
            Belum ada misi aktif saat ini.
          </div>
        ) : (
          <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
            {missions.map((m: any, idx: number) => {
              const progress = Number(m.progress ?? m.current ?? 0);
              const target = Math.max(1, Number(m.target ?? m.goal ?? 1));
              const pct = Math.min(100, Math.round((progress / target) * 100));
              const isClaimed = Boolean(m.is_claimed ?? m.claimed);
              const canClaim =
                !isClaimed && (Boolean(m.is_completed) || progress >= target);

              return (
                <div
                  key={m.id ?? m.code ?? idx}
                  className="pop-card p-5 flex flex-col justify-between space-y-4"
                >
                  <div className="space-y-1.5">
                    <div className="flex items-center justify-between gap-2">
                      <span className="font-display font-extrabold text-sm">
                        {m.title || m.name || "Misi Altverse"}
                      </span>
                      <span
                        style={{ color: tokens.accent }}
                        className="text-xs font-extrabold flex items-center gap-1 shrink-0"
                      >
                        <Sparkles className="w-3.5 h-3.5" />
                        <span>+{m.xp_reward ?? m.reward_xp ?? 20} XP</span>
                      </span>
                    </div>
                    <p
                      style={{ color: tokens.textSecondary }}
                      className="text-xs"
                    >
                      {m.description || "Selesaikan aktivitas ini untuk klaim hadiah."}
                    </p>
                  </div>

                  <div className="space-y-2">
                    <div className="flex items-center justify-between text-[11px] font-bold">
                      <span>
                        Progress: {progress} / {target}
                      </span>
                      <span>{pct}%</span>
                    </div>
                    <div
                      style={{ backgroundColor: tokens.surfaceAlt }}
                      className="w-full h-2 rounded-full overflow-hidden"
                    >
                      <div
                        style={{
                          width: `${pct}%`,
                          backgroundColor: tokens.accent,
                        }}
                        className="h-full transition-all"
                      />
                    </div>

                    <div className="pt-1 flex justify-end">
                      {isClaimed ? (
                        <span className="text-xs font-bold text-emerald-400 flex items-center gap-1">
                          <CheckCircle2 className="w-4 h-4" />
                          <span>Sudah Diklaim</span>
                        </span>
                      ) : !user ? (
                        <button
                          onClick={() => handleClaim(m)}
                          className="pop-btn-primary px-4 py-1.5 text-xs cursor-pointer"
                        >
                          Masuk untuk Klaim
                        </button>
                      ) : (
                        <button
                          onClick={() => handleClaim(m)}
                          disabled={!canClaim}
                          className="pop-btn-primary px-4 py-1.5 text-xs cursor-pointer"
                        >
                          {canClaim ? "Klaim Hadiah" : "Belum Selesai"}
                        </button>
                      )}
                    </div>
                  </div>
                </div>
              );
            })}
          </div>
        )}
      </div>
    </AppShell>
  );
}

