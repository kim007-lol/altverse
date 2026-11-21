"use client";

import { create } from "zustand";
import { clearAllApiCaches, apiGet } from "./api-client";

export interface AltverseUser {
  id: number;
  name?: string;
  username?: string;
  display_name?: string;
  email: string;
  role: "reader" | "author" | "admin";
  avatar_url?: string;
  banner_url?: string;
  bio?: string;
  coins?: number;
  coin_balance?: number;
  xp?: number;
  lifetime_xp?: number;
  author_tier?: string;
  is_author_pro?: boolean;
  theme_color?: string;
  social_links?: any;
  [key: string]: any;
}

interface AuthState {
  user: AltverseUser | null;
  activeMode: "reader" | "author";
  isLoading: boolean;
  isInitialized: boolean;
  hydrateSession: () => Promise<void>;
  refreshProfile: () => Promise<AltverseUser | null>;
  setUser: (user: AltverseUser | null) => void;
  setActiveMode: (mode: "reader" | "author") => void;
  switchRole: (targetRole: "reader" | "author") => Promise<{
    success: boolean;
    message: string;
  }>;
  logout: () => Promise<void>;
}

let authGeneration = 0;
export const useAuthStore = create<AuthState>((set, get) => ({
  user: null,
  activeMode: "reader",
  isLoading: true,
  isInitialized: false,

  setUser: (user) => {
    authGeneration++;
    const prevId = get().user?.id ?? null;
    const nextId = user?.id ?? null;
    if (prevId !== nextId || get().user?.role !== user?.role) {
      clearAllApiCaches();
    }
    const mode =
      user?.role === "author"
        ? "author"
        : get().activeMode === "author" && user?.role === "reader"
        ? "reader"
        : get().activeMode;
    set({ user, activeMode: mode, isInitialized: true, isLoading: false });
  },

  setActiveMode: (mode) => {
    if (typeof window !== "undefined") {
      localStorage.setItem("altverse_active_mode", mode);
    }
    set({ activeMode: mode });
  },

  hydrateSession: async () => {
    const generation = authGeneration;
    try {
      const resp = await fetch("/api/auth/session", {
        method: "GET",
        credentials: "same-origin",
        cache: "no-store",
      });
      const json = await resp.json().catch(() => null);
      if (generation !== authGeneration) return;
      const user = json?.data?.user ?? null;
      const savedMode =
        typeof window !== "undefined"
          ? (localStorage.getItem("altverse_active_mode") as
              | "reader"
              | "author"
              | null)
          : null;
      const activeMode =
        savedMode && (savedMode === "reader" || savedMode === "author")
          ? savedMode
          : user?.role === "author"
          ? "author"
          : "reader";

      const prevId = get().user?.id ?? null;
      const nextId = user?.id ?? null;
      if (prevId !== nextId) {
        authGeneration++;
        clearAllApiCaches();
      }
      set({
        user,
        activeMode,
        isLoading: false,
        isInitialized: true,
      });
    } catch {
      if (generation !== authGeneration) return;
      if (get().user) {
        authGeneration++;
        clearAllApiCaches();
      }
      set({
        user: null,
        isLoading: false,
        isInitialized: true,
      });
    }
  },

  refreshProfile: async () => {
    const generation = authGeneration;
    const res = await apiGet("auth/me", undefined, { forceRefresh: true });
    if (generation !== authGeneration) return get().user;
    if (res.success && res.data) {
      const u = (res.data.user ?? res.data) as AltverseUser;
      get().setUser(u);
      return u;
    }
    return get().user;
  },

  switchRole: async (targetRole) => {
    const generation = authGeneration;
    try {
      const resp = await fetch("/api/auth/switch-role", {
        method: "POST",
        credentials: "same-origin",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ role: targetRole }),
      });
      const json = await resp.json().catch(() => ({
        success: false,
        message: "Gagal mengubah peran",
      }));
      if (generation !== authGeneration) {
        return { success: false, message: "Sesi berubah. Muat ulang sebelum beralih peran." };
      }
      if (!resp.ok || json?.success === false) {
        return {
          success: false,
          message: json?.message || "Gagal mengubah peran",
        };
      }
      authGeneration++;
      clearAllApiCaches();
      const updatedUser = json?.data?.user ?? {
        ...get().user,
        role: targetRole,
      };
      if (typeof window !== "undefined") {
        localStorage.setItem("altverse_active_mode", targetRole);
      }
      set({ user: updatedUser, activeMode: targetRole });
      await get().refreshProfile();
      return {
        success: true,
        message:
          targetRole === "author"
            ? "Berhasil beralih ke Mode Author Studio"
            : "Berhasil beralih ke Mode Reader",
      };
    } catch {
      return {
        success: false,
        message: "Gagal menghubungi server saat beralih peran",
      };
    }
  },

  logout: async () => {
    const generation = ++authGeneration;
    try {
      await fetch("/api/auth/logout", {
        method: "POST",
        credentials: "same-origin",
      });
    } catch {
      // ignore
    }
    if (generation !== authGeneration) return;
    authGeneration++;
    clearAllApiCaches();
    if (typeof window !== "undefined") {
      localStorage.removeItem("altverse_active_mode");
    }
    set({ user: null, activeMode: "reader" });
  },
}));

