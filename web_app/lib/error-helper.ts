/** User-facing API feedback. Preserve useful field messages and hide transport internals. */
import { translateServerMessage } from "./i18n/index.ts";

const genericMessages = new Set([
  "Validation failed",
  "Bad Request",
  "Internal Server Error",
  "Network Error",
  "Failed to fetch",
  "fetch failed",
  "Simpan belum berhasil.",
  "Save failed.",
]);

function resolveCurrentLocale(explicit?: "en" | "id" | string | null): "en" | "id" {
  if (explicit === "id" || (typeof explicit === "string" && explicit.trim().toLowerCase().startsWith("id"))) {
    return "id";
  }
  if (explicit === "en" || (typeof explicit === "string" && explicit.trim().toLowerCase().startsWith("en"))) {
    return "en";
  }
  const g = globalThis as Record<string, unknown>;
  if (g.__altverse_locale === "id") return "id";
  return "en";
}

function usableMessage(value: unknown): string | null {
  if (typeof value !== "string") return null;
  const message = value.trim();
  if (!message || genericMessages.has(message) || /^HTTP \d{3}/i.test(message)) return null;
  if (
    message.length > 800 ||
    /(?:SQLSTATE|gorm\.|pq:|ECONN|ENOTFOUND|ETIMEDOUT|TypeError:|SyntaxError:|Unexpected token|<!doctype|<html|<script|stack trace|\bat [\w$.]+ \()/i.test(
      message
    )
  ) {
    return null;
  }
  return message;
}

function validationMessages(value: unknown, depth = 0): string[] {
  if (depth > 3 || value == null) return [];
  const direct = usableMessage(value);
  if (direct) return [direct];
  if (Array.isArray(value)) return value.flatMap((item) => validationMessages(item, depth + 1));
  if (typeof value === "object") {
    return Object.entries(value)
      .filter(
        ([key]) =>
          !["code", "field", "path", "type", "status", "statusCode", "retry_after_seconds"].includes(key)
      )
      .flatMap(([, item]) => validationMessages(item, depth + 1));
  }
  return [];
}

export function formatApiErrorMessage(
  resOrError: any,
  fallbackMessage?: string,
  locale?: "en" | "id"
): string {
  const activeLocale = resolveCurrentLocale(locale);
  const isId = activeLocale === "id";
  const hasActiveRuntimeLocale =
    locale !== undefined ||
    typeof window !== "undefined" ||
    (globalThis as Record<string, unknown>).__altverse_locale !== undefined;
  const maybeTranslate = (msg: string) =>
    hasActiveRuntimeLocale ? translateServerMessage(msg, activeLocale) : msg;
  const resolvedFallback =
    (fallbackMessage ? maybeTranslate(fallbackMessage) : "") ||
    fallbackMessage ||
    (isId
      ? "Perubahan belum berhasil. Periksa isian yang ditandai, lalu coba lagi."
      : "Changes could not be saved. Please check the highlighted fields and try again.");

  if (!resOrError) return resolvedFallback;
  if (typeof resOrError === "string") {
    const msg = usableMessage(resOrError);
    return msg ? maybeTranslate(msg) : resolvedFallback;
  }

  const raw = resOrError.raw ?? resOrError;
  const status = Number(resOrError.statusCode ?? resOrError.status ?? raw?.statusCode ?? raw?.status ?? 0);
  const data = resOrError.data ?? raw?.data;

  if (status === 422 || raw?.errors || data?.errors) {
    const fieldErrors = validationMessages(raw?.errors ?? data?.errors ?? data?.details ?? data).map((m) =>
      maybeTranslate(m)
    );
    if (fieldErrors.length) return [...new Set(fieldErrors)].slice(0, 4).join(" ");
  }

  const candidate = usableMessage(resOrError.message || raw?.message || raw?.error);
  // Specific server messages explain limits and failed fields better than a generic status label.
  if (candidate) return maybeTranslate(candidate);

  if (status === 400 || status === 422) {
    return isId
      ? "Ada isian yang belum sesuai. Periksa bagian yang ditandai, lalu coba lagi."
      : "Some fields are invalid. Please check the highlighted sections and try again.";
  }
  if (status === 401) {
    return isId
      ? "Sesi kamu berakhir. Masuk kembali, lalu lanjutkan pekerjaanmu."
      : "Your session has expired. Please sign in again to continue.";
  }
  if (status === 403) {
    return isId
      ? "Tindakan ini belum tersedia untuk akunmu. Periksa peran akun atau batas paket yang digunakan."
      : "This action is not available for your account. Please check your account role or plan limits.";
  }
  if (status === 404) {
    return isId
      ? "Karya atau halaman ini tidak ditemukan. Kembali ke daftar karya dan buka lagi."
      : "This series or page could not be found. Return to the series list and try again.";
  }
  if (status === 409) {
    return isId
      ? "Versi yang lebih baru ditemukan. Bandingkan perubahanmu sebelum memilih versi yang akan disimpan."
      : "A newer version was found. Compare your changes before choosing which version to save.";
  }
  if (status === 413) {
    return isId
      ? "Berkas atau isi yang dikirim terlalu besar. Pilih berkas yang lebih kecil, lalu coba lagi."
      : "The file or content is too large. Please choose a smaller file and try again.";
  }
  if (status === 429) {
    const seconds = Number(raw?.retry_after_seconds ?? data?.retry_after_seconds);
    if (Number.isFinite(seconds) && seconds > 0) {
      return isId
        ? "Permintaan terlalu cepat. Tunggu " + Math.ceil(seconds) + " detik, lalu coba lagi."
        : "Too many requests. Please wait " + Math.ceil(seconds) + " seconds and try again.";
    }
    return isId
      ? "Permintaan terlalu cepat. Tunggu sebentar, lalu coba lagi."
      : "Too many requests. Please wait a moment and try again.";
  }
  if (status >= 500) {
    return isId
      ? "Layanan sedang mengalami gangguan. Tunggu sebentar, lalu coba lagi."
      : "The service is temporarily unavailable. Please wait a moment and try again.";
  }
  if (resOrError instanceof Error || status === 0) {
    return isId
      ? "Koneksi terputus atau server belum dapat dijangkau. Periksa internetmu, lalu coba lagi."
      : "Connection lost or the server could not be reached. Please check your internet connection and try again.";
  }
  return resolvedFallback;
}
