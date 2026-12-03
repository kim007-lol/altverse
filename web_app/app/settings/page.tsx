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
  Globe,
} from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/layout/app-shell";
import { LanguageSwitcher } from "@/components/shared/language-switcher";
import { apiGet, apiPatch } from "@/lib/api-client";
import {
  PRESET_ACCENT_COLORS,
  getThemePresets,
  useThemeStore,
} from "@/lib/theme-store";
import { useAuthStore } from "@/lib/auth-store";
import { useTranslation } from "@/lib/use-translation";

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
  const { locale, t } = useTranslation();
  const themePresets = getThemePresets(locale);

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
      toast.success(t.settings.notifSavedToast);
    }
  };

  return (
    <AppShell>
      <div className="space-y-8 max-w-4xl mx-auto">
        <div>
          <h1 className="font-display text-2xl font-extrabold flex items-center gap-2">
            <Palette style={{ color: tokens.accent }} className="w-6 h-6" />
            <span>{t.settings.title}</span>
          </h1>
          <p style={{ color: tokens.textSecondary }} className="text-xs">
            {t.settings.subtitle}
          </p>
        </div>

        {/* 0. System Language / Bahasa Sistem */}
        <section className="pop-card p-6 space-y-4">
          <div>
            <h2 className="font-display font-extrabold text-base flex items-center gap-2">
              <Globe style={{ color: tokens.accent }} className="w-5 h-5" />
              <span>{t.common.systemLanguage}</span>
            </h2>
            <p style={{ color: tokens.textSecondary }} className="text-xs mt-0.5">
              {t.common.systemLanguageDesc}
            </p>
          </div>
          <LanguageSwitcher variant="card" />
        </section>

        {/* 1. 3 Theme Presets */}
        <section className="pop-card p-6 space-y-4">
          <div className="flex items-center justify-between flex-wrap gap-2">
            <div>
              <h2 className="font-display font-extrabold text-base">
                {t.settings.designThemeTitle}
              </h2>
              <p style={{ color: tokens.textSecondary }} className="text-xs">
                {t.settings.designThemeSubtitle}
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
                <span>{t.settings.lightBtn}</span>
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
                <span>{t.settings.darkBtn}</span>
              </button>
            </div>
          </div>

          <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
            {themePresets.map((p) => {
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
                {t.settings.customAccentTitle}
              </h2>
              <p style={{ color: tokens.textSecondary }} className="text-xs">
                {t.settings.customAccentSubtitle}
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
                <span>{t.settings.resetDefaultBtn}</span>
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
              <span>{t.settings.notifPrefsTitle}</span>
            </h2>
            <div className="space-y-3">
              {[
                {
                  key: "new_episode",
                  label: t.settings.notifNewEpisodeLabel,
                },
                {
                  key: "comments",
                  label: t.settings.notifCommentsLabel,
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
            <span>{t.settings.helpCenterTitle}</span>
          </h2>
          <div
            style={{ color: tokens.textSecondary }}
            className="space-y-2 text-xs leading-relaxed"
          >
            <p>
              <strong>{t.settings.faqSwitchRoleQ}</strong>{" "}
              {t.settings.faqSwitchRoleA}
            </p>
            <p>
              <strong>{t.settings.faqSyncQ}</strong> {t.settings.faqSyncA}
            </p>
          </div>
        </section>

        {/* 5. Legal & Privacy Policy */}
        <section className="pop-card p-6 space-y-3">
          <div className="flex items-center justify-between">
            <h2 className="font-display font-extrabold text-base flex items-center gap-2">
              <Shield style={{ color: tokens.accent }} className="w-5 h-5" />
              <span>{t.settings.privacyAndTermsTitle}</span>
            </h2>
            <Link
              href="/privacy"
              className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg text-xs font-bold text-white transition-opacity hover:opacity-90"
              style={{ backgroundColor: tokens.accent }}
            >
              <span>{t.settings.openPrivacyPolicyBtn}</span>
              <ExternalLink className="w-3.5 h-3.5" />
            </Link>
          </div>
          <p
            style={{ color: tokens.textSecondary }}
            className="text-xs leading-relaxed"
          >
            {t.settings.privacyAndTermsBody}
          </p>
          <div className="flex flex-wrap items-center gap-4 text-xs font-semibold">
            <Link href="/terms" className="underline">
              {t.settings.termsLink}
            </Link>
            <Link href="/eula" className="underline">
              {t.settings.eulaLink}
            </Link>
            <Link
              href="/delete-account"
              className="underline text-[var(--danger)]"
            >
              {t.settings.deleteAccountLink}
            </Link>
          </div>
        </section>
      </div>
    </AppShell>
  );
}
