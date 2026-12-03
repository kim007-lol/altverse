"use client";

import React from "react";
import { Check, Globe } from "lucide-react";
import { useThemeStore } from "@/lib/theme-store";
import { useTranslation } from "@/lib/use-translation";

export interface LanguageSwitcherProps {
  variant?: "compact" | "card";
  className?: string;
}

export function LanguageSwitcher({
  variant = "compact",
  className = "",
}: LanguageSwitcherProps) {
  const tokens = useThemeStore((s) => s.tokens);
  const { locale, setLocale, t } = useTranslation();

  if (variant === "card") {
    const options = [
      {
        code: "en" as const,
        label: t.common.english,
        sub: `${t.common.defaultBadge} (EN)`,
      },
      {
        code: "id" as const,
        label: t.common.indonesian,
        sub: "ID",
      },
    ];

    return (
      <div className={`grid grid-cols-1 sm:grid-cols-2 gap-3 ${className}`}>
        {options.map((opt) => {
          const active = locale === opt.code;
          return (
            <button
              key={opt.code}
              type="button"
              onClick={() => setLocale(opt.code)}
              aria-pressed={active}
              style={{
                borderColor: active ? tokens.accent : tokens.border,
                backgroundColor: active ? tokens.surfaceAlt : tokens.surface,
              }}
              className="p-4 rounded-2xl border-2 text-left flex items-center justify-between gap-3 cursor-pointer transition hover:opacity-95"
            >
              <div className="flex items-center gap-3">
                <div
                  style={{
                    backgroundColor: active ? tokens.accent : tokens.surfaceAlt,
                    color: active ? "#ffffff" : tokens.textPrimary,
                  }}
                  className="w-9 h-9 rounded-xl flex items-center justify-center font-display font-black text-xs uppercase shrink-0"
                >
                  {opt.code.toUpperCase()}
                </div>
                <div>
                  <div className="font-display font-extrabold text-sm">
                    {opt.label}
                  </div>
                  <div
                    style={{ color: tokens.textSecondary }}
                    className="text-xs font-semibold"
                  >
                    {opt.sub}
                  </div>
                </div>
              </div>
              {active && (
                <Check
                  style={{ color: tokens.accent }}
                  className="w-4 h-4 shrink-0"
                />
              )}
            </button>
          );
        })}
      </div>
    );
  }

  return (
    <div
      role="group"
      aria-label={t.common.systemLanguage}
      style={{
        backgroundColor: tokens.surfaceAlt,
        borderColor: tokens.border,
      }}
      className={`inline-flex items-center rounded-lg border p-0.5 text-[11px] font-extrabold select-none ${className}`}
    >
      <Globe
        style={{ color: tokens.textSecondary }}
        className="w-3.5 h-3.5 ml-1.5 mr-1 hidden sm:inline-block shrink-0"
      />
      {(["en", "id"] as const).map((code) => {
        const active = locale === code;
        return (
          <button
            key={code}
            type="button"
            onClick={() => setLocale(code)}
            aria-pressed={active}
            aria-label={code === "en" ? "Switch to English" : "Ganti ke Bahasa Indonesia"}
            style={{
              backgroundColor: active ? tokens.accent : "transparent",
              color: active ? "#ffffff" : tokens.textSecondary,
            }}
            className="px-2 py-1 rounded-md uppercase tracking-wider transition cursor-pointer"
          >
            {code.toUpperCase()}
          </button>
        );
      })}
    </div>
  );
}

export default LanguageSwitcher;
