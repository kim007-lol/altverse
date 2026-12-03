/**
 * Generator QRIS Dinamis Standar EMVCo Indonesia (Tag 54 + CRC16-CCITT Tag 63).
 * Konfirmasi pembayaran dilakukan lewat unggah bukti transfer di aplikasi,
 * bukan lewat nomor kontak pribadi.
 *
 * Paritas 1:1 dengan frontend/lib/core/utils/qris_helper.dart
 */

/**
 * Identitas merchant sama dengan payload dan kartu QRIS di Flutter.
 */
export const QRIS_MERCHANT_NAME = "himstore";
export const QRIS_NMID = "ID1026562324149";

export function paymentRemainingSeconds(expiresAt: string | null | undefined, now: number): number | null {
  if (!expiresAt) return null;
  const deadline = Date.parse(expiresAt);
  if (!Number.isFinite(deadline) || deadline <= 0) return null;
  return Math.max(0, Math.ceil((deadline - now) / 1000));
}

export function formatPaymentCountdown(seconds: number): string {
  return [Math.floor(seconds / 3600), Math.floor(seconds / 60) % 60, seconds % 60]
    .map((part) => String(part).padStart(2, "0")).join(":");
}
export const STATIC_QRIS_PAYLOAD =
  "00020101021126570011ID.DANA.WWW011893600915303371141402090337114140303UMI" +
  "51440014ID.CO.QRIS.WWW0215ID10265623241490303UMI" +
  "5204594553033605802ID5908himstore6013Kota Surabaya6105602456304ECD0";

/**
 * Menghitung checksum CRC16-CCITT (polinomial 0x1021, initial value 0xFFFF)
 * sesuai spesifikasi EMVCo Tag 63.
 */
export function crc16Ccitt(input: string): string {
  let crc = 0xffff;
  for (let i = 0; i < input.length; i++) {
    crc ^= (input.charCodeAt(i) & 0xff) << 8;
    for (let bit = 0; bit < 8; bit++) {
      if ((crc & 0x8000) !== 0) {
        crc = ((crc << 1) ^ 0x1021) & 0xffff;
      } else {
        crc = (crc << 1) & 0xffff;
      }
    }
  }
  return crc.toString(16).toUpperCase().padStart(4, "0");
}

/**
 * Menghasilkan string QRIS Dinamis dengan menyisipkan Tag 54 (Transaction Amount)
 * dan memperbarui Tag 01 menjadi `12` (Dynamic) serta menghitung ulang CRC16 Tag 63.
 * Saat di-scan oleh m-Banking atau e-Wallet, nominal amountIdr otomatis terisi.
 */
export function generateDynamicQris(amountIdr: number): string {
  if (amountIdr <= 0) {
    return STATIC_QRIS_PAYLOAD;
  }

  const amountStr = Math.round(amountIdr).toString();
  const lenStr = amountStr.length.toString().padStart(2, "0");
  const tag54 = `54${lenStr}${amountStr}`;

  // Ubah Point of Initiation Method dari 11 (Statis) ke 12 (Dinamis)
  let base = STATIC_QRIS_PAYLOAD.replace("010211", "010212");

  // Buang 8 karakter terakhir (6304XXXX)
  const crcIndex = base.lastIndexOf("6304");
  if (crcIndex !== -1) {
    base = base.substring(0, crcIndex);
  }

  // Sisipkan Tag 54 tepat sebelum Tag 58 (5802ID)
  const countryIndex = base.indexOf("5802ID");
  let withoutCrc: string;
  if (countryIndex !== -1) {
    withoutCrc = `${base.substring(0, countryIndex)}${tag54}${base.substring(
      countryIndex
    )}6304`;
  } else {
    withoutCrc = `${base}${tag54}6304`;
  }

  const crc = crc16Ccitt(withoutCrc);
  return `${withoutCrc}${crc}`;
}

export function formatRupiah(value: number): string {
  return Math.round(value)
    .toString()
    .replace(/\B(?=(\d{3})+(?!\d))/g, ".");
}

/** A stored receipt belongs to proofs/, never to a legacy checkout URL. */
export function isUploadedProofUrl(value: unknown): boolean {
  if (typeof value !== "string" || !value.trim()) return false;
  const raw = value.trim();
  try {
    const path = /^https?:\/\//i.test(raw) ? new URL(raw).pathname : raw;
    return !path.includes("..") && /^\/?proofs\//.test(path);
  } catch {
    return false;
  }
}

