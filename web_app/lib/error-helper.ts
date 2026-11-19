/** User-facing API feedback. Preserve useful field messages and hide transport internals. */
const genericMessages = new Set(["Validation failed", "Bad Request", "Internal Server Error", "Network Error", "Failed to fetch", "fetch failed", "Simpan belum berhasil."]);
function usableMessage(value: unknown): string | null {
  if (typeof value !== "string") return null;
  const message = value.trim();
  if (!message || genericMessages.has(message) || /^HTTP \d{3}/i.test(message)) return null;
  if (message.length > 800 || /(?:SQLSTATE|gorm\.|pq:|ECONN|ENOTFOUND|ETIMEDOUT|TypeError:|SyntaxError:|Unexpected token|<!doctype|<html|<script|stack trace|\bat [\w$.]+ \()/i.test(message)) return null;
  return message;
}
function validationMessages(value: unknown, depth = 0): string[] {
  if (depth > 3 || value == null) return [];
  const direct = usableMessage(value);
  if (direct) return [direct];
  if (Array.isArray(value)) return value.flatMap(item => validationMessages(item, depth + 1));
  if (typeof value === "object") return Object.entries(value).filter(([key]) => !["code", "field", "path", "type", "status", "statusCode", "retry_after_seconds"].includes(key)).flatMap(([, item]) => validationMessages(item, depth + 1));
  return [];
}
export function formatApiErrorMessage(
  resOrError: any,
  fallbackMessage = "Perubahan belum berhasil. Periksa isian yang ditandai, lalu coba lagi.",
): string {
  if (!resOrError) return fallbackMessage;
  if (typeof resOrError === "string") return usableMessage(resOrError) || fallbackMessage;
  const raw = resOrError.raw ?? resOrError;
  const status = Number(resOrError.statusCode ?? resOrError.status ?? raw?.statusCode ?? raw?.status ?? 0);
  const data = resOrError.data ?? raw?.data;
  if (status === 422 || raw?.errors || data?.errors) {
    const fieldErrors = validationMessages(raw?.errors ?? data?.errors ?? data?.details ?? data);
    if (fieldErrors.length) return [...new Set(fieldErrors)].slice(0, 4).join(" ");
  }
  const candidate = usableMessage(resOrError.message || raw?.message || raw?.error);
  // Specific server messages explain limits and failed fields better than a generic status label.
  if (candidate) return candidate;
  if (status === 400 || status === 422) return "Ada isian yang belum sesuai. Periksa bagian yang ditandai, lalu coba lagi.";
  if (status === 401) return "Sesi kamu berakhir. Masuk kembali, lalu lanjutkan pekerjaanmu.";
  if (status === 403) return "Tindakan ini belum tersedia untuk akunmu. Periksa peran akun atau batas paket yang digunakan.";
  if (status === 404) return "Karya atau halaman ini tidak ditemukan. Kembali ke daftar karya dan buka lagi.";
  if (status === 409) return "Versi yang lebih baru ditemukan. Bandingkan perubahanmu sebelum memilih versi yang akan disimpan.";
  if (status === 413) return "Berkas atau isi yang dikirim terlalu besar. Pilih berkas yang lebih kecil, lalu coba lagi.";
  if (status === 429) {
    const seconds = Number(raw?.retry_after_seconds ?? data?.retry_after_seconds);
    return Number.isFinite(seconds) && seconds > 0
      ? "Permintaan terlalu cepat. Tunggu " + Math.ceil(seconds) + " detik, lalu coba lagi."
      : "Permintaan terlalu cepat. Tunggu sebentar, lalu coba lagi.";
  }
  if (status >= 500) return "Layanan sedang mengalami gangguan. Tunggu sebentar, lalu coba lagi.";
  if (resOrError instanceof Error || status === 0) return "Koneksi terputus atau server belum dapat dijangkau. Periksa internetmu, lalu coba lagi.";
  return fallbackMessage;
}
