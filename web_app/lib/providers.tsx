"use client";

import React, { useEffect, useState } from "react";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { Toaster } from "sonner";
import { useThemeStore } from "./theme-store";
import { useAuthStore } from "./auth-store";
import { useLanguageStore } from "./language-store";

export function AppProviders({ children }: { children: React.ReactNode }) {
  const [queryClient] = useState(
    () =>
      new QueryClient({
        defaultOptions: {
          queries: {
            staleTime: 45_000,
            gcTime: 1_800_000,
            refetchOnWindowFocus: false,
            retry: 1,
          },
        },
      })
  );

  const hydrateTheme = useThemeStore((s) => s.hydrate);
  const preset = useThemeStore((s) => s.preset);
  const brightness = useThemeStore((s) => s.brightness);
  const customAccent = useThemeStore((s) => s.customAccent);
  const tokens = useThemeStore((s) => s.tokens);
  const hydrateSession = useAuthStore((s) => s.hydrateSession);
  const hydrateLanguage = useLanguageStore((s) => s.hydrate);
  const locale = useLanguageStore((s) => s.locale);

  useEffect(() => {
    hydrateLanguage();
    hydrateTheme();
    hydrateSession();
  }, [hydrateLanguage, hydrateTheme, hydrateSession]);

  useEffect(() => {
    if (typeof document === "undefined") return;
    document.documentElement.lang = locale;
  }, [locale]);

  useEffect(() => {
    if (typeof document === "undefined") return;
    const root = document.documentElement;
    root.style.setProperty("--bg-primary", tokens.background);
    root.style.setProperty("--bg-surface", tokens.surface);
    root.style.setProperty("--bg-surface-alt", tokens.surfaceAlt);
    root.style.setProperty("--text-primary", tokens.textPrimary);
    root.style.setProperty("--text-secondary", tokens.textSecondary);
    root.style.setProperty("--border-color", tokens.border);
    root.style.setProperty("--accent", tokens.accent);
    root.style.setProperty("--accent-secondary", tokens.accentSecondary);
    root.style.setProperty("--danger", tokens.danger);
    root.style.setProperty("--reader-bg", tokens.readerBackground);
    root.style.setProperty("--card-radius", tokens.cardRadius);
    root.style.setProperty("--control-radius", tokens.controlRadius);
    root.style.setProperty("--border-width", tokens.borderWidth);
    root.style.setProperty("--font-display", tokens.fontDisplay);
    root.setAttribute("data-theme-preset", preset);
    root.setAttribute("data-brightness", brightness);
  }, [tokens, preset, brightness, customAccent]);

  return (
    <QueryClientProvider client={queryClient}>
      <div
        style={{
          backgroundColor: tokens.background,
          color: tokens.textPrimary,
          minHeight: "100dvh",
        }}
        className="transition-colors duration-200"
      >
        {children}
        <Toaster
          position="top-right"
          richColors
          closeButton
          duration={4500}
          theme={tokens.isDark ? "dark" : "light"}
        />
      </div>
    </QueryClientProvider>
  );
}
