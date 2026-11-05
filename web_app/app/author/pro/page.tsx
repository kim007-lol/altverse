"use client";

import React, { useEffect, useState } from "react";
import { Sparkles, CheckCircle2, Smartphone, Coins, Award } from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/layout/app-shell";
import { apiGet, apiPost } from "@/lib/api-client";
import { useAuthStore } from "@/lib/auth-store";
import { useThemeStore } from "@/lib/theme-store";

export default function AuthorProPage() {
  const { user, refreshProfile } = useAuthStore();
  const tokens = useThemeStore((s) => s.getTokens());

  const [status, setStatus] = useState<any>(null);
  const [isSubscribing, setIsSubscribing] = useState(false);

  useEffect(() => {
    apiGet("author/pro/status").then((res) => {
      if (res.success && res.data) setStatus(res.data);
    });
  }, []);

  const handleSubscribe = async () => {
    setIsSubscribing(true);
    try {
      const res = await apiPost("author/pro/subscribe", {});
      if (res.success) {
        toast.success(
          res.message || "Selamat! Langganan Author Pro kamu telah aktif."
        );
        const st = await apiGet("author/pro/status", undefined, {
          forceRefresh: true,
        });
        if (st.success) setStatus(st.data);
        await refreshProfile();
      } else {
        toast.error(res.message || "Gagal mengaktifkan Author Pro");
      }
    } finally {
      setIsSubscribing(false);
    }
  };

  const isPro = Boolean(status?.is_author_pro ?? user?.is_author_pro);

  return (
    <AppShell>
      <div className="max-w-3xl mx-auto space-y-6">
        <div className="pop-card p-6 sm:p-8 space-y-6">
          <div className="flex items-center gap-3">
            <div className="w-12 h-12 rounded-2xl bg-amber-400 text-zinc-950 flex items-center justify-center shadow">
              <Sparkles className="w-6 h-6" />
            </div>
            <div>
              <h1 className="font-display text-2xl font-extrabold">
                Altverse Author Pro
              </h1>
              <p style={{ color: tokens.textSecondary }} className="text-xs">
                Buka seluruh fitur interaktif tingkat lanjut dan maksimalkan monetisasi karyamu
              </p>
            </div>
          </div>

          <div className="grid grid-cols-1 sm:grid-cols-3 gap-4">
            <div
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
              }}
              className="p-4 rounded-2xl border space-y-1.5"
            >
              <Smartphone className="w-5 h-5 text-purple-400" />
              <div className="font-display font-extrabold text-sm">
                Modern Phone Studio
              </div>
              <p style={{ color: tokens.textSecondary }} className="text-xs">
                Akses penuh simulator HP interaktif 4-tab (Lockscreen PIN, InstaFeed, Notes, Call).
              </p>
            </div>

            <div
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
              }}
              className="p-4 rounded-2xl border space-y-1.5"
            >
              <Coins className="w-5 h-5 text-amber-400" />
              <div className="font-display font-extrabold text-sm">
                Bagi Hasil Koin Lebih Tinggi
              </div>
              <p style={{ color: tokens.textSecondary }} className="text-xs">
                Nikmati persentase royalti koin episode berbayar & tip yang lebih besar.
              </p>
            </div>

            <div
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
              }}
              className="p-4 rounded-2xl border space-y-1.5"
            >
              <Award className="w-5 h-5 text-emerald-400" />
              <div className="font-display font-extrabold text-sm">
                Lencana Pro & Prioritas FYP
              </div>
              <p style={{ color: tokens.textSecondary }} className="text-xs">
                Badge eksklusif Author Pro di profil dan dorongan visibilitas di halaman FYP Reader.
              </p>
            </div>
          </div>

          <div className="pt-2">
            {isPro ? (
              <div className="p-4 rounded-2xl bg-emerald-500/15 border border-emerald-500/30 text-emerald-400 text-xs font-extrabold flex items-center justify-center gap-2">
                <CheckCircle2 className="w-5 h-5" />
                <span>Status Author Pro Kamu Sedang Aktif!</span>
              </div>
            ) : (
              <button
                onClick={handleSubscribe}
                disabled={isSubscribing}
                className="pop-btn-primary w-full py-3 text-sm flex items-center justify-center gap-2 cursor-pointer"
              >
                <Sparkles className="w-4 h-4" />
                <span>
                  {isSubscribing
                    ? "Memproses..."
                    : "Aktifkan Langganan Author Pro Sekarang"}
                </span>
              </button>
            )}
          </div>
        </div>
      </div>
    </AppShell>
  );
}

