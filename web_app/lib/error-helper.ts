/**
 * error-helper.ts - Helper penanganan error terpusat untuk Altverse Web.
 * 
 * Memastikan pesan validasi 422 (termasuk field errors berbentuk objek atau array)
 * dan pesan kegagalan API diekstrak menjadi kalimat Bahasa Indonesia yang ramah,
 * jelas, dan tidak pernah membalas pesan kosong atau sekadar "Validation failed".
 */

export function formatApiErrorMessage(
  resOrError: any,
  fallbackMessage = "Terjadi kesalahan. Silakan periksa kembali formulir atau coba lagi."
): string {
  if (!resOrError) return fallbackMessage;

  // Jika string langsung
  if (typeof resOrError === "string") {
    const trimmed = resOrError.trim();
    if (trimmed && trimmed !== "Validation failed" && trimmed !== "Bad Request") {
      return trimmed;
    }
    return fallbackMessage;
  }

  // Jika error instance JavaScript standar
  if (resOrError instanceof Error && resOrError.message) {
    const msg = resOrError.message.trim();
    if (msg && msg !== "Validation failed") return msg;
  }

  // Ekstraksi dari struktur ApiResponse atau envelope server
  const raw = resOrError.raw ?? resOrError;
  const data = resOrError.data ?? raw?.data;
  const message = resOrError.message || raw?.message || raw?.error;

  // 1. Periksa apakah 'data' memuat rincian field validation errors
  // Contoh: { "image_path": "Path gambar tidak valid." }
  // Contoh: { "title": ["Judul wajib diisi"], "status": ["Status tidak valid"] }
  if (data && typeof data === "object" && !Array.isArray(data)) {
    const collected: string[] = [];
    for (const [key, val] of Object.entries(data)) {
      if (typeof val === "string" && val.trim()) {
        collected.push(val.trim());
      } else if (Array.isArray(val)) {
        const textArr = val
          .filter((item) => typeof item === "string" && item.trim().length > 0)
          .map((item) => String(item).trim());
        if (textArr.length > 0) {
          collected.push(textArr.join(", "));
        }
      }
    }
    if (collected.length > 0) {
      return collected.join(". ");
    }
  }

  // 2. Jika pesan server sudah spesifik dan bukan sekadar generic fallback
  if (
    message &&
    typeof message === "string" &&
    message.trim().length > 0 &&
    message !== "Validation failed" &&
    message !== "Bad Request" &&
    !message.startsWith("HTTP 4") &&
    !message.startsWith("HTTP 5")
  ) {
    return message.trim();
  }

  // 3. Fallback jika status code mengindikasikan jenis error tertentu
  const status = resOrError.statusCode || resOrError.status || raw?.statusCode || raw?.status;
  if (status === 401) {
    return "Sesi kamu telah berakhir. Silakan masuk kembali.";
  }
  if (status === 403) {
    return "Kamu tidak memiliki izin untuk melakukan tindakan ini.";
  }
  if (status === 404) {
    return "Data atau halaman yang kamu cari tidak ditemukan.";
  }
  if (status === 429) {
    return "Terlalu banyak permintaan. Silakan tunggu beberapa saat.";
  }

  return fallbackMessage;
}

