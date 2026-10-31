import { create } from "zustand";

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
    // Refresh token dipakai interceptor untuk memperpanjang sesi 15 menit.
    if (refreshToken) {
      localStorage.setItem("admin_refresh_token", refreshToken);
    }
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
      useAuthStore.setState({ user, token });
    } catch {
      // stale data — ignore
    }
  }
  useAuthStore.setState({ hydrated: true });
}
