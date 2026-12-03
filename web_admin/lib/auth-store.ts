import { create } from "zustand";
import { adminSessionUsable } from "./session-policy";

interface AdminUser {
  id: number;
  name: string;
  email: string;
  role: string;
}

interface AuthState {
  user: AdminUser | null;
  token: string | null;
  // hydrated flips to true once localStorage has been read, so route guards can
  // wait instead of redirecting during the first client paint.
  hydrated: boolean;
  setAuth: (user: AdminUser, token: string, refreshToken?: string) => void;
  clearAuth: () => void;
  setHydrated: () => void;
  isAdmin: () => boolean;
}

export const useAuthStore = create<AuthState>((set, get) => ({
  user: null,
  token: null,
  hydrated: false,

  setAuth: (user, token, refreshToken) => {
    localStorage.setItem("admin_token", token);
    localStorage.setItem("admin_user", JSON.stringify(user));
    // Server refreshes access within an absolute eight-hour Admin session.
    if (refreshToken) {
      localStorage.setItem("admin_refresh_token", refreshToken);
    } else localStorage.removeItem("admin_refresh_token");
    set({ user, token });
  },

  clearAuth: () => {
    localStorage.removeItem("admin_token");
    localStorage.removeItem("admin_refresh_token");
    localStorage.removeItem("admin_user");
    set({ user: null, token: null });
  },

  setHydrated: () => set({ hydrated: true }),

  isAdmin: () => get().user?.role === "admin",
}));

// Rehydrate from localStorage on first load (client only).
export function rehydrateAuth() {
  if (typeof window === "undefined") return;
  const token = localStorage.getItem("admin_token");
  const raw = localStorage.getItem("admin_user");
  if (token && raw) {
    try {
      const user = JSON.parse(raw) as AdminUser;
      const refreshToken = localStorage.getItem("admin_refresh_token") || "";
      if (user.role !== "admin" || (!adminSessionUsable(token) && !adminSessionUsable(refreshToken))) {
        useAuthStore.getState().clearAuth();
        useAuthStore.setState({ hydrated: true });
        return;
      }
      useAuthStore.setState({ user, token });
    } catch {
      useAuthStore.getState().clearAuth();
    }
  }
  useAuthStore.setState({ hydrated: true });
}
