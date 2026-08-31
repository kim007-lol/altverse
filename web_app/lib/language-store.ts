"use client";

import { create } from "zustand";
import {
  DEFAULT_LOCALE,
  normalizeLocale,
  setActiveLocale,
  type Locale,
} from "./i18n";

export const LANGUAGE_STORAGE_KEY = "altverse_lang";
export const LANGUAGE_USER_SELECTED_KEY = "altverse_lang_user_selected";

function readCookieLocale(): Locale | null {
  if (typeof document === "undefined" || typeof document.cookie !== "string") {
    return null;
  }
  const match = /(?:^|;\s*)altverse_lang=([^;]+)/.exec(document.cookie);
  if (!match) return null;
  const raw = decodeURIComponent(match[1]).trim().toLowerCase();
  if (raw === "en" || raw === "id") return raw;
  return null;
}

function readStoredLocale(): Locale | null {
  if (typeof window === "undefined") return null;
  try {
    const raw = window.localStorage?.getItem(LANGUAGE_STORAGE_KEY);
    if (raw === "en" || raw === "id") return raw;
  } catch {
    // ignore storage errors
  }
  return null;
}

function persistBrowserLocale(next: Locale, markUserSelected = false): void {
  setActiveLocale(next);
  if (typeof window !== "undefined") {
    try {
      window.localStorage?.setItem(LANGUAGE_STORAGE_KEY, next);
      if (markUserSelected) {
        window.localStorage?.setItem(LANGUAGE_USER_SELECTED_KEY, "1");
      }
    } catch {
      // ignore storage errors
    }
  }
  if (typeof document !== "undefined") {
    try {
      document.cookie = `${LANGUAGE_STORAGE_KEY}=${next}; path=/; max-age=31536000; samesite=lax`;
      if (document.documentElement) {
        document.documentElement.lang = next;
      }
    } catch {
      // ignore document errors
    }
  }
}

export interface LanguageState {
  locale: Locale;
  hydrated: boolean;
  hasUserOverride: boolean;
  isAuthenticated: boolean;
  setAuthenticated: (authed: boolean) => void;
  hydrate: (cookieLocale?: string | null) => Locale;
  setLocale: (
    next: Locale | string,
    options?: { syncServer?: boolean; markUserSelected?: boolean }
  ) => void;
  toggleLocale: () => void;
  syncFromUserPreference: (pref?: string | null) => void;
}

setActiveLocale(DEFAULT_LOCALE);

export const useLanguageStore = create<LanguageState>((set, get) => ({
  locale: DEFAULT_LOCALE,
  hydrated: false,
  hasUserOverride: false,
  isAuthenticated: false,

  setAuthenticated: (authed) => {
    set({ isAuthenticated: Boolean(authed) });
  },

  hydrate: (cookieLocale) => {
    const stored = readStoredLocale();
    const fromCookie =
      cookieLocale === "en" || cookieLocale === "id"
        ? cookieLocale
        : readCookieLocale();
    const resolved: Locale = stored ?? fromCookie ?? DEFAULT_LOCALE;
    let userOverride = Boolean(stored || fromCookie);
    if (typeof window !== "undefined") {
      try {
        if (window.localStorage?.getItem(LANGUAGE_USER_SELECTED_KEY) === "1") {
          userOverride = true;
        }
      } catch {
        // ignore
      }
    }
    persistBrowserLocale(resolved, false);
    set({
      locale: resolved,
      hydrated: true,
      hasUserOverride: userOverride,
    });
    return resolved;
  },

  setLocale: (nextRaw, options) => {
    const next = normalizeLocale(nextRaw);
    const markUserSelected = options?.markUserSelected !== false;
    persistBrowserLocale(next, markUserSelected);
    set({
      locale: next,
      hydrated: true,
      hasUserOverride: markUserSelected ? true : get().hasUserOverride,
    });

    const shouldSyncServer =
      options?.syncServer === true ||
      (options?.syncServer !== false && get().isAuthenticated);
    if (shouldSyncServer && typeof fetch === "function") {
      try {
        void fetch("/api/proxy/auth/profile", {
          method: "PUT",
          credentials: "same-origin",
          headers: {
            "Content-Type": "application/json",
            "Accept-Language": next,
          },
          body: JSON.stringify({ language_preference: next }),
        }).catch(() => {});
      } catch {
        // ignore network errors in non-browser test environments
      }
    }
  },

  toggleLocale: () => {
    const next: Locale = get().locale === "en" ? "id" : "en";
    get().setLocale(next);
  },

  syncFromUserPreference: (pref) => {
    if (pref !== "en" && pref !== "id") return;
    if (get().hasUserOverride) return;
    get().setLocale(pref, { syncServer: false, markUserSelected: false });
  },
}));
