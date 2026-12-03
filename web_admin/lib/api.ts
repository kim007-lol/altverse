import axios, { AxiosError, InternalAxiosRequestConfig } from "axios";
import { useAuthStore } from "./auth-store";

const BASE_URL = process.env.NEXT_PUBLIC_API_URL ?? "http://127.0.0.1:8080/api/v1";
const REFRESH_KEY = "admin_refresh_token";

export const api = axios.create({ baseURL: BASE_URL, timeout: 20000 });

api.interceptors.request.use((config) => {
  if (typeof window !== "undefined") {
    const token = localStorage.getItem("admin_token");
    if (token) config.headers.Authorization = `Bearer ${token}`;
  }
  return config;
});

function isAuthEndpoint(url?: string) {
  return (
    !!url &&
    (url.includes("/auth/login") ||
      url.includes("/auth/refresh") ||
      url.includes("/auth/logout"))
  );
}

function clearSession() {
  localStorage.removeItem("admin_token");
  localStorage.removeItem(REFRESH_KEY);
  localStorage.removeItem("admin_user");
  useAuthStore.setState({ user: null, token: null });
}

function redirectToLogin() {
  if (typeof window !== "undefined" && window.location.pathname !== "/login") {
    window.location.href = "/login";
  }
}

let refreshPromise: Promise<string | null> | null = null;

/// Menukar refresh token sekali untuk semua request yang kena 401 bersamaan.
async function refreshAccessToken(): Promise<string | null> {
  const refreshToken = localStorage.getItem(REFRESH_KEY);
  if (!refreshToken) return null;

  try {
    // Pakai axios polos supaya request refresh tidak masuk interceptor ini.
    const { data } = await axios.post(`${BASE_URL}/auth/refresh`, {
      refresh_token: refreshToken,
    });
    const payload = data?.data;
    const accessToken: string | undefined = payload?.access_token;
    const nextRefresh: string | undefined = payload?.refresh_token;
    if (!accessToken) return null;

    localStorage.setItem("admin_token", accessToken);
    if (nextRefresh) localStorage.setItem(REFRESH_KEY, nextRefresh);
    useAuthStore.setState({ token: accessToken });
    return accessToken;
  } catch {
    return null;
  }
}

type RetriableConfig = InternalAxiosRequestConfig & { _retry?: boolean };

api.interceptors.response.use(
  (response) => response,
  async (error: AxiosError) => {
    const status = error.response?.status;
    const original = error.config as RetriableConfig | undefined;

    if (status !== 401 || typeof window === "undefined" || !original) {
      return Promise.reject(error);
    }

    // Gagal login/refresh bukan sesi kedaluwarsa: biarkan halaman login
    // menampilkan pesan error tanpa reload atau menghapus sesi.
    if (isAuthEndpoint(original.url)) {
      return Promise.reject(error);
    }
    // Sudah refresh lalu tetap 401 (token dicabut/role berubah): sesi lokal
    // tidak lagi sah, jadi bersihkan dan kembali ke login.
    if (original._retry) {
      clearSession();
      redirectToLogin();
      return Promise.reject(error);
    }

    if (localStorage.getItem(REFRESH_KEY)) {
      original._retry = true;
      refreshPromise ??= refreshAccessToken().finally(() => {
        refreshPromise = null;
      });
      const token = await refreshPromise;
      if (token) {
        original.headers.Authorization = `Bearer ${token}`;
        return api(original);
      }
    }

    clearSession();
    redirectToLogin();
    return Promise.reject(error);
  }
);
