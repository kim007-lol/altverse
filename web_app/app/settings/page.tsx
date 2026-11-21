"use client";

import React, { useEffect, useState } from "react";
import Link from "next/link";
import {
  Palette,
  Sun,
  Moon,
  Check,
  Bell,
  HelpCircle,
  RotateCcw,
  Shield,
  ExternalLink,
} from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/layout/app-shell";
import { apiGet, apiPatch } from "@/lib/api-client";
import {
  PRESET_ACCENT_COLORS,
  THEME_PRESETS,
  useThemeStore,
} from "@/lib/theme-store";
import { useAuthStore } from "@/lib/auth-store";

export default function SettingsPage() {
  const { user } = useAuthStore();
  const {
    preset,
    brightness,
    customAccent,
    setPreset,
    setBrightness,
    setCustomAccent,
    tokens,
  } = useThemeStore();

  const [notifPrefs, setNotifPrefs] = useState<Record<string, boolean>>({
    new_episode: true,
    comments: true,
    marketing: false,
  });

  useEffect(() => {
    if (!user) return;
    apiGet("notifications/preferences").then((res) => {
      if (res.success && res.data && typeof res.data === "object") {
        setNotifPrefs((prev) => ({ ...prev, ...res.data }));
      }
    });
  }, [user]);

  const togglePref = async (key: string) => {
    const next = { ...notifPrefs, [key]: !notifPrefs[key] };
    setNotifPrefs(next);
    const res = await apiPatch("notifications/preferences", next);
    if (res.success) {
      toast.success("Preferensi notifikasi disimpan");
    }
  };

  return (
    <AppShell>
      <div className="space-y-8 max-w-4xl mx-auto">
        <div>
          <h1 className="font-display text-2xl font-extrabold flex items-center gap-2">
            <Palette style={{ color: tokens.accent }} className="w-6 h-6" />
            <span>Pengaturan Tema & Preferensi</span>
          </h1>
          <p style={{ color: tokens.textSecondary }} className="text-xs">
            Sesuaikan tampilan antarmuka 100% seperti aplikasi mobile Altverse
          </p>
        </div>

        {/* 1. 3 Theme Presets */}
        <section className="pop-card p-6 space-y-4">
          <div className="flex items-center justify-between flex-wrap gap-2">
            <div>
              <h2 className="font-display font-extrabold text-base">
                Preset Arah Visual (Design Theme)
              </h2>
              <p style={{ color: tokens.textSecondary }} className="text-xs">
                Pilih salah satu dari 3 karakter tema khas Altverse
              </p>
            </div>

            <div className="flex items-center gap-2">
              <button
                onClick={() => setBrightness("light")}
                style={{
                  backgroundColor:
                    brightness === "light" ? tokens.accent : tokens.surfaceAlt,
                  color: brightness === "light" ? "#fff" : tokens.textPrimary,
                  borderColor:
                    brightness === "light" ? tokens.accent : tokens.border,
                }}
                className="px-3.5 py-2 rounded-xl border text-xs font-bold flex items-center gap-1.5 cursor-pointer"
              >
                <Sun className="w-4 h-4" />
                <span>Terang</span>
              </button>
              <button
                onClick={() => setBrightness("dark")}
                style={{
                  backgroundColor:
                    brightness === "dark" ? tokens.accent : tokens.surfaceAlt,
                  color: brightness === "dark" ? "#fff" : tokens.textPrimary,
                  borderColor:
                    brightness === "dark" ? tokens.accent : tokens.border,
                }}
                className="px-3.5 py-2 rounded-xl border text-xs font-bold flex items-center gap-1.5 cursor-pointer"
              >
                <Moon className="w-4 h-4" />
                <span>Gelap</span>
              </button>
            </div>
          </div>

          <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
            {THEME_PRESETS.map((p) => {
              const active = preset === p.id;
              return (
                <button
                  key={p.id}
                  onClick={() => setPreset(p.id)}
                  style={{
                    borderColor: active ? tokens.accent : tokens.border,
                    backgroundColor: active
                      ? tokens.surfaceAlt
                      : tokens.surface,
                  }}
                  className="p-4 rounded-2xl border-2 text-left space-y-1.5 cursor-pointer transition"
                >
                  <div className="flex items-center justify-between font-display font-extrabold text-sm">
                    <span>{p.label}</span>
                    {active && (
                      <Check
                        style={{ color: tokens.accent }}
                        className="w-4 h-4"
                      />
                    )}
                  </div>
                  <div
                    style={{ color: tokens.accent }}
                    className="text-xs font-bold"
                  >
                    {p.tagline}
                  </div>
                  <p
                    style={{ color: tokens.textSecondary }}
                    className="text-xs leading-relaxed"
                  >
                    {p.description}
                  </p>
                </button>
              );
            })}
          </div>
        </section>

        {/* 2. 10 Custom Accent Colors */}
        <section className="pop-card p-6 space-y-4">
          <div className="flex items-center justify-between">
            <div>
              <h2 className="font-display font-extrabold text-base">
                Warna Aksen Kustom
              </h2>
              <p style={{ color: tokens.textSecondary }} className="text-xs">
                Override warna tombol dan aksen utama sesuai seleramu
              </p>
            </div>
            {customAccent && (
              <button
                onClick={() => setCustomAccent(null)}
                style={{
                  backgroundColor: tokens.surfaceAlt,
                  borderColor: tokens.border,
                }}
                className="px-3 py-1.5 rounded-xl border text-xs font-bold flex items-center gap-1.5 cursor-pointer"
              >
                <RotateCcw className="w-3.5 h-3.5" />
                <span>Reset Bawaan</span>
              </button>
            )}
          </div>

          <div className="flex flex-wrap gap-3">
            {PRESET_ACCENT_COLORS.map((c) => {
              const active =
                customAccent?.toLowerCase() === c.hex.toLowerCase();
              return (
                <button
                  key={c.name}
                  onClick={() => setCustomAccent(c.hex)}
                  style={{
                    backgroundColor: tokens.surfaceAlt,
                    borderColor: active ? c.hex : tokens.border,
                  }}
                  className="px-3.5 py-2 rounded-xl border-2 flex items-center gap-2 text-xs font-bold cursor-pointer"
                >
                  <span
                    style={{ backgroundColor: c.hex }}
                    className="w-4 h-4 rounded-full"
                  />
                  <span>{c.name}</span>
                </button>
              );
            })}
          </div>
        </section>

        {/* 3. Notification Preferences */}
        {user && (
          <section className="pop-card p-6 space-y-4">
            <h2 className="font-display font-extrabold text-base flex items-center gap-2">
              <Bell style={{ color: tokens.accent }} className="w-5 h-5" />
              <span>Preferensi Notifikasi</span>
            </h2>
            <div className="space-y-3">
              {[
                {
                  key: "new_episode",
                  label: "Episode Baru dari Karya yang Di-bookmark / Diikuti",
                },
                {
                  key: "comments",
                  label: "Balasan Komentar, Like & Aktivitas Komunitas",
                },
              ].map((item) => (
                <label
                  key={item.key}
                  className="flex items-center justify-between text-xs font-bold cursor-pointer py-1"
                >
                  <span>{item.label}</span>
                  <input
                    type="checkbox"
                    checked={Boolean(notifPrefs[item.key])}
                    onChange={() => togglePref(item.key)}
                    style={{ accentColor: tokens.accent }}
                    className="w-4 h-4 cursor-pointer"
                  />
                </label>
              ))}
            </div>
          </section>
        )}

        {/* 4. Help Center FAQ */}
        <section className="pop-card p-6 space-y-3">
          <h2 className="font-display font-extrabold text-base flex items-center gap-2">
            <HelpCircle style={{ color: tokens.accent }} className="w-5 h-5" />
            <span>Pusat Bantuan (Help Center)</span>
          </h2>
          <div
            style={{ color: tokens.textSecondary }}
            className="space-y-2 text-xs leading-relaxed"
          >
            <p>
              <strong>Bagaimana cara beralih menjadi Kreator / Author?</strong> Gunakan tombol <em>Mode: Reader / Author Studio</em> di bilah navigasi kiri (desktop) atau header atas (mobile) untuk langsung membuka Author Studio.
            </p>
            <p>
              <strong>Apakah data tersinkronisasi dengan aplikasi Android?</strong> Ya, 100% koin, XP, koleksi, karya, dan episode menggunakan database yang sama secara real-time.
            </p>
          </div>
        </section>

        {/* 5. Legal & Privacy Policy */}
        <section className="pop-card p-6 space-y-3">
          <div className="flex items-center justify-between">
            <h2 className="font-display font-extrabold text-base flex items-center gap-2">
              <Shield style={{ color: tokens.accent }} className="w-5 h-5" />
              <span>Privasi & Ketentuan Layanan</span>
            </h2>
            <Link
              href="/privacy"
              className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg text-xs font-bold text-white transition-opacity hover:opacity-90"
              style={{ backgroundColor: tokens.accent }}
            >
              <span>Buka Kebijakan Privasi</span>
              <ExternalLink className="w-3.5 h-3.5" />
            </Link>
          </div>
          <p
            style={{ color: tokens.textSecondary }}
            className="text-xs leading-relaxed"
          >
            AltVerse berkomitmen melindungi privasi data pembaca dan kreator sesuai standar regulasi dan ketentuan Google Play Store. Baca informasi lengkap mengenai pengumpulan data, keamanan, serta hak penghapusan akun di halaman Kebijakan Privasi resmi kami.
          </p>
          <div className="flex flex-wrap items-center gap-4 text-xs font-semibold">
            <Link href="/terms" className="underline">Syarat Layanan</Link>
            <Link href="/eula" className="underline">Perjanjian Pengguna (EULA)</Link>
            <Link href="/delete-account" className="underline text-[var(--danger)]">Hapus Akun &amp; Data</Link>
          </div>
        </section>
      </div>
    </AppShell>
  );
}

