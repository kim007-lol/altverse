import { en } from "./en.ts";
import { id } from "./id.ts";
import { legalEn, type LegalDictionary } from "./legal-en.ts";
import { legalId } from "./legal-id.ts";
import type { Locale, TranslationSchema } from "./types.ts";

export type { Locale, TranslationSchema, LegalDictionary };
export { en, id, legalEn, legalId };

export const DEFAULT_LOCALE: Locale = "en";

export function normalizeLocale(raw?: string | null): Locale {
  if (!raw || typeof raw !== "string") return DEFAULT_LOCALE;
  const trimmed = raw.trim().toLowerCase();
  if (trimmed === "id" || trimmed.startsWith("id-") || trimmed.startsWith("id_")) {
    return "id";
  }
  return "en";
}

export function getActiveLocale(): Locale {
  const g = globalThis as Record<string, unknown>;
  if (g.__altverse_locale === "id" || g.__altverse_locale === "en") {
    return g.__altverse_locale;
  }
  return DEFAULT_LOCALE;
}

export function setActiveLocale(locale: Locale): void {
  (globalThis as Record<string, unknown>).__altverse_locale = normalizeLocale(locale);
}

export function getDictionary(locale?: Locale | string | null): TranslationSchema {
  const resolved = locale ? normalizeLocale(locale) : getActiveLocale();
  return resolved === "id" ? id : en;
}

export function getLegalDictionary(locale?: Locale | string | null): LegalDictionary {
  const resolved = locale ? normalizeLocale(locale) : getActiveLocale();
  return resolved === "id" ? legalId : legalEn;
}

function intlTag(locale?: Locale | string | null): string {
  const resolved = locale ? normalizeLocale(locale) : getActiveLocale();
  return resolved === "id" ? "id-ID" : "en-US";
}

export function formatNumber(
  n: number | string | null | undefined,
  locale?: Locale | string | null
): string {
  const num = Number(n ?? 0);
  if (!Number.isFinite(num)) return "0";
  return num.toLocaleString(intlTag(locale));
}

export function formatCompactNumber(
  n: number | string | null | undefined,
  locale?: Locale | string | null
): string {
  const num = Number(n ?? 0);
  if (!Number.isFinite(num)) return "0";
  return new Intl.NumberFormat(intlTag(locale), {
    notation: "compact",
    maximumFractionDigits: 1,
  }).format(num);
}

export function formatCurrencyIDR(
  n: number | string | null | undefined,
  locale?: Locale | string | null
): string {
  const num = Math.max(0, Math.round(Number(n ?? 0) || 0));
  return `Rp ${num.toLocaleString(intlTag(locale))}`;
}

export function formatDate(
  d: string | number | Date | null | undefined,
  locale?: Locale | string | null,
  options?: Intl.DateTimeFormatOptions
): string {
  if (d === null || d === undefined || d === "") return "";
  const dt = d instanceof Date ? d : new Date(d);
  if (Number.isNaN(dt.getTime())) return String(d);
  return dt.toLocaleDateString(intlTag(locale), options);
}

export function formatDateTime(
  d: string | number | Date | null | undefined,
  locale?: Locale | string | null,
  options?: Intl.DateTimeFormatOptions
): string {
  if (d === null || d === undefined || d === "") return "";
  const dt = d instanceof Date ? d : new Date(d);
  if (Number.isNaN(dt.getTime())) return String(d);
  return dt.toLocaleString(intlTag(locale), options);
}

const ID_TO_EN_MESSAGES: Record<string, string> = {
  "Gagal memuat data dari jaringan": "Failed to load data from the network",
  "Koneksi gagal saat mengirim perubahan": "Connection failed while sending changes",
  "Sesi telah berubah. Muat ulang dengan akun yang sedang aktif.": "Session has changed. Please reload with the active account.",
  "Path tidak valid": "Invalid request path",
  "Gagal terhubung ke server backend": "Could not connect to backend server",
  "Permintaan ditolak oleh filter anti-bot": "Request rejected by anti-bot filter",
  "Konfirmasi usia minimal 13 tahun dan setujui Syarat Layanan serta EULA untuk mendaftar.": "Confirm you are at least 13 years old and agree to the Terms of Service and EULA to sign up.",
  "Respons server tidak valid": "Invalid server response",
  "Akun administrator hanya dapat masuk melalui portal Web Admin.": "Administrator accounts can only sign in through the Web Admin portal.",
  "Token sesi tidak ditemukan dari server": "Session token was not returned by the server",
  "Login berhasil": "Signed in successfully",
  "Gagal menghubungi server autentikasi": "Could not reach the authentication server",
  "Registrasi berhasil": "Registration successful",
  "Gagal menghubungi server registrasi": "Could not reach the registration server",
  "Sesi tidak ditemukan, silakan login kembali": "Session not found, please sign in again",
  "Gagal mengubah peran": "Failed to switch role",
  "Peran berhasil diubah": "Role switched successfully",
  "Gagal menghubungi server saat ganti peran": "Could not reach the server while switching roles",
  "Akses ditolak oleh sistem keamanan": "Access denied by security system",
  "Scanner terdeteksi dan diblokir": "Scanner detected and blocked",
  "Cross-site request ditolak (CSRF Guard)": "Cross-site request rejected (CSRF Guard)",
  "Origin tidak cocok (CSRF Guard)": "Origin mismatch (CSRF Guard)",
  "Header Origin tidak valid": "Invalid Origin header",
  "Email atau password salah": "Invalid email or password",
  "Email sudah terdaftar": "Email is already registered",
  "Username sudah dipakai": "Username is already taken",
  "Profil berhasil diperbarui": "Profile updated",
  "Kata sandi salah": "Incorrect password",
  "Saldo koin tidak mencukupi": "Insufficient coin balance",
  "Banner berhasil diunggah": "Banner uploaded",
  "Banner berhasil dihapus": "Banner deleted",
  "Banner profil Reader terbuka mulai Level 5. Kumpulkan XP dengan membaca dan menyelesaikan misi.": "Reader profile banner unlocks at Level 5. Earn XP by reading and completing missions.",
  "Banner profil Author tersedia mulai tier Silver atau dengan langganan Author Pro.": "Author profile banner unlocks at Silver tier or with an active Author Pro subscription.",
  "Profil Author belum aktif pada akun ini.": "Author profile is not active on this account.",

  // System Notifications & Preferences
  "Selamat, pencapaian baru!": "Congratulations, new milestone!",
  "Pengikut baru!": "New follower!",
  "Seseorang mulai mengikuti kamu. Episode baru akan dinotifikasi ke pengikut.": "Someone started following you. Followers will be notified of new episodes.",
  "Serial kamu disukai": "Your series was liked",
  "Episode kamu disukai": "Your episode was liked",
  "Komentar baru": "New comment",
  "Komentar kamu dibalas": "Your comment received a reply",
  "Komentarmu baru saja dibalas.": "Someone just replied to your comment.",
  "Komentar kamu disukai": "Your comment was liked",
  "Hadiah harian tersedia!": "Daily reward available!",
  "Klaim hadiah harian kamu hari ini sebelum tengah malam WIB.": "Claim your daily reward today before midnight WIB.",
  "Kamu menerima tip!": "You received a tip!",
  "Episode baru terbit!": "New episode published!",
  "Series baru terbit!": "New series published!",
  "Episode di-unlock": "Episode unlocked",
  "Author Pro Aktif!": "Author Pro Active!",
  "Top-Up Koin Berhasil!": "Coin Top-Up Successful!",
  "Pembayaran QRIS Belum Dapat Diverifikasi": "QRIS Payment Could Not Be Verified",
  "Series Diturunkan oleh Moderator": "Series Taken Down by Moderator",
  "Series Dipulihkan!": "Series Restored!",
  "Laporan Kamu Telah Ditindaklanjuti": "Your Report Has Been Reviewed",
  "Pemberitahuan Moderasi Konten": "Content Moderation Notice",
  "Author Pro Diaktifkan!": "Author Pro Activated!",
  "Status Author Pro Berakhir": "Author Pro Status Ended",
  "Masa aktif Author Pro akunmu telah dinonaktifkan oleh admin.": "Your account's Author Pro subscription has been deactivated by an admin.",
  "Penarikan Dana Berhasil Ditransfer!": "Withdrawal Transferred Successfully!",
  "Pengajuan Penarikan Ditolak": "Withdrawal Request Rejected",
  "Saldo Koin Ditambahkan": "Coin Balance Added",
  "Penyesuaian Saldo Koin": "Coin Balance Adjustment",
  "Saldo Koin Dikurangi": "Coin Balance Deducted",
  "Selamat! Hadiah Turnamen Musim": "Congratulations! Season Tournament Reward",
  "Selamat! Penghargaan Kreator Musim": "Congratulations! Season Creator Award",
  "Gelar Top Supporter Musim": "Season Top Supporter Title",

  // Studio & Validation Messages (Modern & Classic)
  "Memuat draf...": "Loading draft...",
  "Perubahan disimpan di perangkat": "Changes saved on device",
  "Draf di perangkat menunggu dipilih": "Local device draft waiting for selection",
  "Tersimpan di akun": "Saved to account",
  "Lengkapi cerita sebelum menerbitkan": "Complete story fields before publishing",
  "Draf lokal tersimpan; lengkapi isian untuk sinkron": "Local draft saved; complete required fields to sync",
  "Menyimpan ke akun...": "Saving to account...",
  "Simpan belum terkonfirmasi.": "Save could not be confirmed.",
  "Menyimpan perubahan berikutnya...": "Saving next changes...",
  "Draf aman di perangkat; sinkron belum selesai": "Draft is safe on device; sync not finished yet",
  "Versi draf di akun telah berubah": "Account draft version has changed",
  "Draf perangkat dipulihkan": "Device draft restored",
  "Versi akun dipilih": "Account version selected",
  "Versi perangkat dipilih; siap disimpan": "Device version selected; ready to save",
  "Versi akun dimuat": "Account version loaded",
  "Draf AI terkonfirmasi di akun; pembatalan tersedia melalui Teman AI": "AI draft confirmed in account; undo is available via AI Partner",
  "Penyimpanan lokal penuh. Simpan ke akun atau unduh cadangan sebelum menutup.": "Local storage is full. Save to your account or download a backup before closing.",
  "Draf belum dapat dibuka. Muat ulang halaman; draf di perangkat tetap tersedia.": "Unable to open draft. Reload the page; your device draft remains available.",
  "Draf lokal berubah saat versi akun dimuat. Tulisan terbaru tetap disimpan di perangkat; periksa kedua versi kembali.": "Local draft changed while loading the account version. Your latest writing is still saved on device; review both versions again.",
  "Versi akun belum dapat dipastikan. Coba muat lagi; draf di perangkat tetap aman.": "Unable to verify account version. Try loading again; your device draft remains safe.",
  "Draf lokal berubah. Periksa pilihan versi sebelum memuat hasil AI dari akun.": "Local draft changed. Resolve the version choice before loading AI output from your account.",
  "Draf lokal berubah saat hasil AI dimuat. Tulisanmu tetap disimpan di perangkat.": "Local draft changed while loading AI output. Your writing remains saved on device.",
  "Perubahan belum tersimpan. Drafmu tetap aman di perangkat. Coba simpan lagi.": "Changes have not been saved yet. Your draft remains safe on this device. Please try saving again.",
  "Sesimu berakhir. Draf di perangkat tetap aman. Masuk lagi untuk melanjutkan penyimpanan.": "Your session has expired. Your device draft remains safe. Sign in again to continue saving.",
  "Versi cerita di akun berubah dari perangkat lain. Pilih versi yang ingin dilanjutkan; perubahan di sini tetap aman.": "The story version in your account changed from another device. Choose which version to continue; your changes here remain safe.",
  "Isi atau berkas terlalu besar. Kecilkan media atau bagi cerita menjadi beberapa episode, lalu simpan lagi.": "Content or file size is too large. Reduce media size or split the story into multiple episodes, then save again.",
  "Kamu menyimpan terlalu cepat. Tunggu sebentar, lalu coba lagi. Draf di perangkat tetap aman.": "You are saving too quickly. Please wait a moment and try again. Your device draft remains safe.",
  "Layanan sedang kesulitan menyimpan. Draf di perangkat tetap aman. Coba lagi beberapa saat lagi.": "The service is having trouble saving right now. Your device draft remains safe. Please try again shortly.",
  "Akun ini belum dapat menyimpan perubahan tersebut. Periksa akses atau batas paket, lalu coba lagi.": "This account cannot save those changes. Check your permissions or plan limits and try again.",
  "Ada isian yang perlu diperiksa. Lihat penanda pada langkah penulisan, perbaiki, lalu simpan lagi.": "Some fields need attention. Check the highlighted markers in the writing steps, fix them, and save again.",
  "PIN cerita harus berisi 4 sampai 8 angka.": "Story PIN must be 4 to 8 digits.",
  "PIN draf hanya boleh berisi maksimal 8 angka.": "Draft PIN can contain at most 8 digits.",
  "Tambahkan minimal satu adegan sebelum menerbitkan.": "Add at least one scene before publishing.",
  "Adegan pembuka belum dipilih atau tidak ditemukan.": "Opening scene has not been selected or was not found.",
  "Periksa PIN": "Check PIN",
  "Ganti media": "Replace media",
  "Tambah adegan": "Add scene",
  "Pilih pembuka": "Select opening scene",
  "Beri nama adegan": "Name scene",
  "Pilih tujuan": "Select target",
  "Tambah pilihan": "Add choice",
  "Isi pilihan": "Fill choice",
  "Pilih foto": "Select photo",
  "Isi pesan": "Write message",
  "Isi transkrip": "Write transcript",
  "Atur urutan adegan": "Reorder scenes",
  "Episode belum diterbitkan. Periksa status draf dan simpan perubahan terbaru sebelum mencoba lagi.": "Episode was not published. Check draft status and save your latest changes before trying again.",
  "Episode berhasil diterbitkan.": "Episode published successfully.",
  "Episode belum diterbitkan. Periksa isian dan coba lagi.": "Episode could not be published. Check the fields and try again.",
  "Episode belum diterbitkan. Periksa koneksi dan coba lagi.": "Episode could not be published. Check your connection and try again.",
  "Simpan perubahan episode ini sebelum membuat salinan.": "Save changes to this episode before creating a copy.",
  "Episode baru belum dibuat. Draf saat ini tetap aman; coba lagi.": "New episode could not be created. Your current draft remains safe; please try again.",
  "Pengaturan episode belum tersimpan. Draf tetap aman; coba simpan lagi.": "Episode settings could not be saved. Your draft remains safe; please try saving again.",
  "Slide yang dihapus belum tersinkron. Coba simpan lagi.": "Deleted slides have not synced yet. Please try saving again.",
  "Urutan slide belum tersimpan. Coba simpan lagi.": "Slide order could not be saved. Please try saving again.",
  "Render slide belum terkonfirmasi.": "Slide rendering could not be confirmed.",
  "Hasil simpan belum cocok saat dibuka kembali. Draf perangkat tetap tersedia.": "Saved output did not match on read-back. Your local device draft remains available.",
  "Draf ini sedang dipindahkan ke akun lain. Masuk ke akun tersebut untuk melanjutkan.": "This draft is being transferred to another account. Sign in to that account to continue.",
  "Pilih tujuan draf yang valid.": "Please select a valid draft destination.",
  "Tujuan draf belum diperiksa. Coba pilih kembali.": "Draft destination has not been verified. Please select it again.",
  "Browser tidak bisa menyimpan progres draf. Aktifkan penyimpanan situs, lalu coba lagi.": "Browser cannot save draft progress. Enable site storage and try again.",
  "Serial belum dibuat. Coba lagi.": "Series could not be created. Please try again.",
  "Episode belum dibuat. Coba lagi.": "Episode could not be created. Please try again.",
  "Gunakan tautan HTTPS agar media cerita dapat dibuka dengan aman.": "Use an HTTPS link so story media can be loaded securely.",
  "Tautan media tidak valid.": "Invalid media link.",
  "Gunakan tautan media publik, bukan alamat jaringan internal.": "Use a public media link, not an internal network address.",
  "Tautan halaman Altverse bukan media cerita. Unggah media atau gunakan URL media langsung.": "AltVerse page links are not story media. Upload media or use a direct media URL.",

  // Seeded Badges, Tournament Badges & Missions
  "Penggemar Pertama": "First Fan",
  "Mendapatkan follower pertamanya.": "Earned your first follower.",
  "Penulis Populer": "Popular Author",
  "Dikuti oleh 50 pembaca.": "Followed by 50 readers.",
  "Diikuti oleh 50 pembaca.": "Followed by 50 readers.",
  "Bintang Platform": "Rising Star",
  "Dikuti oleh 500 pembaca.": "Followed by 500 readers.",
  "Diikuti oleh 500 pembaca.": "Followed by 500 readers.",
  "Pembaca Pertama": "First Read",
  "Menyelesaikan episode pertamanya.": "Finished reading your first episode.",
  "Pembaca Setia": "Avid Reader",
  "Menyelesaikan 50 episode.": "Finished reading 50 episodes.",
  "Kutu Buku": "Bookworm",
  "Menyelesaikan 200 episode.": "Finished reading 200 episodes.",
  "Pendukung": "Patron",
  "Menghabiskan 100 coin untuk dukungan.": "Spent 100 coins supporting creators.",
  "Sultan Dukungan": "Top Patron",
  "Menghabiskan 1.000 coin untuk dukungan.": "Spent 1,000 coins supporting creators.",
  "Sosialita": "Social Butterfly",
  "Mengikuti 10 author.": "Followed 10 authors.",
  "Podium Perak": "Silver Podium",
  "Podium Perunggu": "Bronze Podium",
  "Juara 1 Turnamen Musim Global": "#1 Champion of the Global Season Tournament",
  "Peringkat 2 Turnamen Musim Global": "#2 Runner-Up of the Global Season Tournament",
  "Peringkat 3 Turnamen Musim Global": "#3 Podium of the Global Season Tournament",
  "Peringkat 4-10 Turnamen Musim Global": "Top 4-10 of the Global Season Tournament",
  "Kreator AU Terbaik #1 Musim Ini": "#1 Top AU Creator of the Season",
  "Kreator AU Peringkat #2 Musim Ini": "#2 Top AU Creator of the Season",
  "Kreator AU Peringkat #3 Musim Ini": "#3 Top AU Creator of the Season",
  "Kreator AU Top 10 Musim Ini": "Top 10 AU Creator of the Season",
  "Top Donatur Utama Musim Ini": "#1 Top Supporter of the Season",
  "Top 3 Donatur Musim Ini": "Top 3 Supporter of the Season",
  "Top 10 Donatur Musim Ini": "Top 10 Supporter of the Season",
  "Season 1: Era Baru": "Season 1: New Era",
  "Login Harian": "Daily Sign-In",
  "Masuk ke aplikasi hari ini.": "Sign in to the app today.",
  "Pembaca Rajin": "Diligent Reader",
  "Baca 5 episode hari ini.": "Read 5 episodes today.",
  "Komentator Aktif": "Active Commenter",
  "Tinggalkan 3 komentar hari ini.": "Leave 3 comments today.",
  "Suka Mendukung": "Supportive Reader",
  "Sukai 5 episode hari ini.": "Like 5 episodes today.",
  "Pembaca Mingguan": "Weekly Reader",
  "Baca 25 episode minggu ini.": "Read 25 episodes this week.",
  "Diskusi Mingguan": "Weekly Discussion",
  "Tinggalkan 15 komentar minggu ini.": "Leave 15 comments this week.",
  "Jaringan Sosial": "Social Network",
  "Ikuti 5 author minggu ini.": "Follow 5 authors this week.",
  "Kolektor": "Collector",
  "Tandai 5 series minggu ini.": "Bookmark 5 series this week.",
};

const EN_TO_ID_MESSAGES: Record<string, string> = {
  ...Object.fromEntries(Object.entries(ID_TO_EN_MESSAGES).map(([k, v]) => [v, k])),
  "Unlock episode": "Buka episode",
  "Episode sale royalty": "Royalti penjualan episode",
  "Season Champion": "Juara Musim",
  "Author of the Season": "Kreator Terbaik Musim Ini",
  "Elite Author": "Kreator Elit",
  "Podium Author": "Kreator Podium",
  "Top 10 Author": "Kreator Top 10",
  "Emperor Supporter": "Supporter Kaisar",
  "Royal Supporter": "Supporter Bangsawan",
  "Top Supporter": "Supporter Teratas",
};

export function translateServerMessage(
  msg: string | null | undefined,
  locale?: Locale | string | null
): string {
  if (!msg || typeof msg !== "string") return "";
  const trimmed = msg.trim();
  if (!trimmed) return "";
  const resolved = locale ? normalizeLocale(locale) : getActiveLocale();

  if (resolved === "en") {
    if (ID_TO_EN_MESSAGES[trimmed]) return ID_TO_EN_MESSAGES[trimmed];
    const waitMatch = /^Tunggu (\d+) detik sebelum mengirim bukti lagi\.?$/i.exec(trimmed);
    if (waitMatch) {
      return `Please wait ${waitMatch[1]} seconds before uploading proof again.`;
    }
    const tooManyAttempts = /^Terlalu banyak percobaan\. Silakan tunggu (\d+) detik\.?$/i.exec(trimmed);
    if (tooManyAttempts) {
      return `Too many attempts. Please wait ${tooManyAttempts[1]} seconds.`;
    }
    const tooManyReqs = /^Terlalu banyak permintaan\. Silakan tunggu (\d+) detik\.?$/i.exec(trimmed);
    if (tooManyReqs) {
      return `Too many requests. Please wait ${tooManyReqs[1]} seconds.`;
    }
    const waitReqs = /^Terlalu banyak permintaan\. Tunggu (\d+) detik lalu coba lagi\.?$/i.exec(trimmed);
    if (waitReqs) {
      return `Too many requests. Please wait ${waitReqs[1]} seconds and try again.`;
    }
    const slideMetaErr = /^Metadata slide (\d+) belum tersimpan\. Coba lagi\.?$/i.exec(trimmed);
    if (slideMetaErr) {
      return `Slide ${slideMetaErr[1]} metadata could not be saved. Please try again.`;
    }
    const dupSceneErr = /^Dua adegan memakai penanda yang sama pada (.+)\. Buat adegan baru agar alur tidak tertukar\.$/i.exec(trimmed);
    if (dupSceneErr) {
      return `Two scenes share the same ID in ${dupSceneErr[1]}. Create a new scene so the flow does not collide.`;
    }
    const nextSceneErr = /^(.+) mengarah ke adegan lanjutan yang belum ada\.$/i.exec(trimmed);
    if (nextSceneErr) {
      return `${nextSceneErr[1]} points to a next scene that does not exist.`;
    }
    const needChoiceErr = /^(.+) membutuhkan minimal satu pilihan pembaca\.$/i.exec(trimmed);
    if (needChoiceErr) {
      return `${needChoiceErr[1]} requires at least one reader choice.`;
    }
    const emptyChoiceErr = /^Pilihan (\d+) pada (.+) belum memiliki teks tombol\.$/i.exec(trimmed);
    if (emptyChoiceErr) {
      return `Choice ${emptyChoiceErr[1]} in ${emptyChoiceErr[2]} has no button text yet.`;
    }
    const targetChoiceErr = /^Pilihan "([^"]+)" pada (.+) belum memiliki adegan tujuan\.$/i.exec(trimmed);
    if (targetChoiceErr) {
      return `Choice "${targetChoiceErr[1]}" in ${targetChoiceErr[2]} has no target scene yet.`;
    }
    const needPhotoErr = /^(.+) membutuhkan foto\. Unggah atau pilih gambar sebelum menerbitkan\.$/i.exec(trimmed);
    if (needPhotoErr) {
      return `${needPhotoErr[1]} requires a photo. Upload or select an image before publishing.`;
    }
    const emptyMsgErr = /^(.+) masih kosong\. Tambahkan minimal satu pesan\.$/i.exec(trimmed);
    if (emptyMsgErr) {
      return `${emptyMsgErr[1]} is still empty. Add at least one message.`;
    }
    const emptyCallErr = /^(.+) belum berisi dialog atau media panggilan\. Isi transkrip atau tambahkan audio atau video\.$/i.exec(trimmed);
    if (emptyCallErr) {
      return `${emptyCallErr[1]} has no call dialogue or media yet. Write a transcript or add audio/video.`;
    }
    const unreachableSceneErr = /^(.+) tidak akan pernah tampil karena berada sesudah adegan penutup \((.+)\)\. Pindahkan sebelum (.+) atau sambungkan dari pilihan lain\.$/i.exec(trimmed);
    if (unreachableSceneErr) {
      return `${unreachableSceneErr[1]} will never be shown because it is placed after a closing scene (${unreachableSceneErr[2]}). Move it before ${unreachableSceneErr[3]} or connect it from another choice.`;
    }
    const notifSeriesMilestone = /^Serial "(.+)" kamu sudah menembus (\d+) suka\. Terima kasih sudah berkarya!$/i.exec(trimmed);
    if (notifSeriesMilestone) {
      return `Your series "${notifSeriesMilestone[1]}" has reached ${notifSeriesMilestone[2]} likes. Thank you for creating!`;
    }
    const notifSeriesLiked = /^Serial "(.+)" baru saja mendapat suka\.$/i.exec(trimmed);
    if (notifSeriesLiked) {
      return `Series "${notifSeriesLiked[1]}" just received a like.`;
    }
    const notifEpLiked = /^Episode "(.+)" baru saja mendapat suka\.$/i.exec(trimmed);
    if (notifEpLiked) {
      return `Episode "${notifEpLiked[1]}" just received a like.`;
    }
    const notifEpComment = /^Episode "(.+)" kamu baru saja mendapat komentar\.$/i.exec(trimmed);
    if (notifEpComment) {
      return `Your episode "${notifEpComment[1]}" just received a comment.`;
    }
    const notifCommentLike = /^Komentar #(\d+) kamu baru saja mendapat suka\.$/i.exec(trimmed);
    if (notifCommentLike) {
      return `Your comment #${notifCommentLike[1]} just received a like.`;
    }
    const notifStreak = /^Streak (\d+) harimu sedang jalan\. Klaim hadiah harian sebelum tengah malam WIB\.$/i.exec(trimmed);
    if (notifStreak) {
      return `Your ${notifStreak[1]}-day streak is active. Claim your daily reward before midnight WIB.`;
    }
    const notifTip = /^(.+) mengirimmu (\d+) koin$/i.exec(trimmed);
    if (notifTip) {
      const actor = notifTip[1] === "Seseorang" ? "Someone" : notifTip[1];
      return `${actor} sent you ${notifTip[2]} coins`;
    }
    const notifBadgeTitle = /^Badge baru: (.+)$/i.exec(trimmed);
    if (notifBadgeTitle) {
      return `New badge: ${ID_TO_EN_MESSAGES[notifBadgeTitle[1]] || notifBadgeTitle[1]}`;
    }
    const notifBadgeBody = /^Kamu membuka badge "(.+)"! Badge ini sekarang ada di koleksimu\.$/i.exec(trimmed);
    if (notifBadgeBody) {
      return `You unlocked the "${ID_TO_EN_MESSAGES[notifBadgeBody[1]] || notifBadgeBody[1]}" badge! It is now in your collection.`;
    }
    const notifMissionTitle = /^Misi "(.+)" selesai!$/i.exec(trimmed);
    if (notifMissionTitle) {
      return `Mission "${ID_TO_EN_MESSAGES[notifMissionTitle[1]] || notifMissionTitle[1]}" completed!`;
    }
    const notifMissionBody = /^Kamu mendapat (\d+) XP dari menyelesaikan misi "(.+)"\.$/i.exec(trimmed);
    if (notifMissionBody) {
      return `You earned ${notifMissionBody[1]} XP for completing mission "${ID_TO_EN_MESSAGES[notifMissionBody[2]] || notifMissionBody[2]}".`;
    }
    const notifNewEp = /^Serial "(.+)" merilis episode baru: "(.+)"$/i.exec(trimmed);
    if (notifNewEp) {
      return `Series "${notifNewEp[1]}" released a new episode: "${notifNewEp[2]}"`;
    }
    const notifNewSeries = /^Serial baru "(.+)" sudah tayang\.$/i.exec(trimmed);
    if (notifNewSeries) {
      return `New series "${notifNewSeries[1]}" is now live.`;
    }
    const notifUnlock = /^(.+) membuka episode "(.+)" milikmu$/i.exec(trimmed);
    if (notifUnlock) {
      const actor = notifUnlock[1] === "Seseorang" ? "Someone" : notifUnlock[1];
      return `${actor} unlocked your episode "${notifUnlock[2]}"`;
    }
    const notifLevelTitle = /^Kamu naik ke Level (\d+)!$/i.exec(trimmed);
    if (notifLevelTitle) {
      return `You reached Level ${notifLevelTitle[1]}!`;
    }
    const notifLevelBody = /^Selamat, level kamu naik dari (\d+) ke (\d+) dengan total (\d+) XP\.$/i.exec(trimmed);
    if (notifLevelBody) {
      return `Congratulations, you leveled up from ${notifLevelBody[1]} to ${notifLevelBody[2]} with ${notifLevelBody[3]} total XP.`;
    }
    const notifActorFollowTitle = /^(.+) mulai mengikuti kamu!$/i.exec(trimmed);
    if (notifActorFollowTitle) {
      return `${notifActorFollowTitle[1]} started following you!`;
    }
    const notifActorFollowBody = /^Reader (.+) kini mengikuti profil authormu\.$/i.exec(trimmed);
    if (notifActorFollowBody) {
      return `Reader ${notifActorFollowBody[1]} is now following your creator profile.`;
    }
    const notifActorSeriesLike = /^(.+) menyukai serial "(.+)"\.$/i.exec(trimmed);
    if (notifActorSeriesLike) {
      return `${notifActorSeriesLike[1]} liked your series "${notifActorSeriesLike[2]}".`;
    }
    const notifActorEpLike = /^(.+) menyukai episode "(.+)"\.$/i.exec(trimmed);
    if (notifActorEpLike) {
      return `${notifActorEpLike[1]} liked your episode "${notifActorEpLike[2]}".`;
    }
    const notifActorComment = /^(.+) berkomentar di episode "(.+)"\.$/i.exec(trimmed);
    if (notifActorComment) {
      return `${notifActorComment[1]} commented on episode "${notifActorComment[2]}".`;
    }
    const notifActorReplyEp = /^(.+) membalas komentarmu di episode "(.+)"\.$/i.exec(trimmed);
    if (notifActorReplyEp) {
      return `${notifActorReplyEp[1]} replied to your comment on episode "${notifActorReplyEp[2]}".`;
    }
    const notifReplyEp = /^Komentarmu di episode "(.+)" baru saja dibalas\.$/i.exec(trimmed);
    if (notifReplyEp) {
      return `Your comment on episode "${notifReplyEp[1]}" received a reply.`;
    }
    const notifActorReply = /^(.+) membalas komentarmu\.$/i.exec(trimmed);
    if (notifActorReply) {
      return `${notifActorReply[1]} replied to your comment.`;
    }
    const notifActorCommentLike = /^(.+) menyukai komentar #(\d+) kamu\.$/i.exec(trimmed);
    if (notifActorCommentLike) {
      return `${notifActorCommentLike[1]} liked your comment #${notifActorCommentLike[2]}.`;
    }
    const notifActorNewEpTitle = /^(.+) merilis episode baru!$/i.exec(trimmed);
    if (notifActorNewEpTitle) {
      return `${notifActorNewEpTitle[1]} released a new episode!`;
    }
    const notifActorNewEpBody = /^Episode baru "(.+)" di serial "(.+)" oleh (.+)\.$/i.exec(trimmed);
    if (notifActorNewEpBody) {
      return `New episode "${notifActorNewEpBody[1]}" in series "${notifActorNewEpBody[2]}" by ${notifActorNewEpBody[3]}.`;
    }
    const notifActorNewSeriesTitle = /^(.+) merilis series baru!$/i.exec(trimmed);
    if (notifActorNewSeriesTitle) {
      return `${notifActorNewSeriesTitle[1]} released a new series!`;
    }
    const notifActorNewSeriesBody = /^Series baru "(.+)" oleh (.+) sudah tayang\. Ketuk untuk mulai membaca\.$/i.exec(trimmed);
    if (notifActorNewSeriesBody) {
      return `New series "${notifActorNewSeriesBody[1]}" by ${notifActorNewSeriesBody[2]} is now live. Tap to start reading.`;
    }
    const notifTierUpTitle = /^Tier Author naik ke (.+)!$/i.exec(trimmed);
    if (notifTierUpTitle) {
      return `Author Tier upgraded to ${notifTierUpTitle[1]}!`;
    }
    const notifTierUpBody = /^Selamat! Profil authormu naik dari (.+) ke (.+) dan membuka benefit baru\.$/i.exec(trimmed);
    if (notifTierUpBody) {
      return `Congratulations! Your creator profile upgraded from ${notifTierUpBody[1]} to ${notifTierUpBody[2]} and unlocked new benefits.`;
    }
    const seasonEraBaru = /^Season (\d+): Era Baru$/i.exec(trimmed);
    if (seasonEraBaru) {
      return `Season ${seasonEraBaru[1]}: New Era`;
    }
    return trimmed;
  }

  if (EN_TO_ID_MESSAGES[trimmed]) return EN_TO_ID_MESSAGES[trimmed];
  const freeSceneLimit = /^Free accounts are limited to (\d+) scenes per episode\.\s*Upgrade to Author Pro to unlock unlimited scenes\.?$/i.exec(trimmed);
  if (freeSceneLimit) {
    return `Akun gratis dibatasi maksimal ${freeSceneLimit[1]} adegan per episode. Upgrade ke Author Pro untuk membuka adegan tanpa batas.`;
  }
  const freeEpisodeLimit = /^Free accounts are limited to (\d+) episodes per series\.\s*Upgrade to Author Pro to unlock unlimited episodes\.?$/i.exec(trimmed);
  if (freeEpisodeLimit) {
    return `Akun gratis dibatasi maksimal ${freeEpisodeLimit[1]} episode per seri. Upgrade ke Author Pro untuk membuka episode tanpa batas.`;
  }
  const freeCheckpointLimit = /^Free accounts are limited to (\d+) checkpoints per episode\.\s*Upgrade to Author Pro to unlock unlimited checkpoints\.?$/i.exec(trimmed);
  if (freeCheckpointLimit) {
    return `Akun gratis dibatasi maksimal ${freeCheckpointLimit[1]} checkpoint per episode. Upgrade ke Author Pro untuk membuka checkpoint tanpa batas.`;
  }
  if (/^Custom phone call audio requires an active Author Pro subscription\.?$/i.test(trimmed)) {
    return "Audio panggilan kustom membutuhkan langganan Author Pro yang aktif.";
  }
  if (/^30 and 90-day analytics ranges are exclusive to Author Pro accounts\.?$/i.test(trimmed)) {
    return "Rentang analitik 30 dan 90 hari khusus untuk akun Author Pro.";
  }
  if (/^Analytics CSV export is exclusive to Author Pro accounts\.?$/i.test(trimmed)) {
    return "Ekspor laporan CSV analitik khusus untuk akun Author Pro.";
  }
  const seasonNewEra = /^Season (\d+): New Era$/i.exec(trimmed);
  if (seasonNewEra) {
    return `Season ${seasonNewEra[1]}: Era Baru`;
  }
  return trimmed;
}
