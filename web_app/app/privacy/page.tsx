import type { Metadata } from "next";
import Link from "next/link";
import {
  Shield,
  Lock,
  UserCheck,
  FileText,
  Trash2,
  Mail,
  ExternalLink,
  ArrowLeft,
  CheckCircle2,
  Database,
  Smartphone,
  CreditCard,
  AlertTriangle,
} from "lucide-react";

export const metadata: Metadata = {
  title: "Kebijakan Privasi (Privacy Policy) - AltVerse",
  description:
    "Kebijakan Privasi resmi aplikasi AltVerse (Alternative Universe) - com.altverse.app untuk pemenuhan standar Google Play Store dan perlindungan data pengguna.",
};

export default function PrivacyPolicyPage() {
  const lastUpdated = "11 November 2026";
  const contactEmail = "privacy@altverse.web.id";
  const supportEmail = "support@altverse.web.id";

  return (
    <div className="min-h-screen bg-[#0D0D12] text-[#F3F1EC] selection:bg-[#FF5A3C] selection:text-white pb-20">
      {/* Top Header Navigation */}
      <header className="sticky top-0 z-40 bg-[#14141E]/90 backdrop-blur-md border-b-2 border-[#242436] px-4 py-3.5">
        <div className="max-w-4xl mx-auto flex items-center justify-between">
          <Link
            href="/"
            className="flex items-center gap-2.5 font-display font-black text-lg text-white hover:opacity-90 transition-opacity"
          >
            <div className="w-8 h-8 rounded-xl bg-[#FF5A3C] border-2 border-[#1D1611] flex items-center justify-center font-black text-sm shadow-[2px_2px_0px_#1D1611]">
              AU
            </div>
            <span>
              Alt<span className="text-[#FFC837]">Verse</span>
            </span>
          </Link>
          <div className="flex items-center gap-3">
            <Link
              href="/"
              className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg text-xs font-bold text-[#A4A4B8] hover:text-white hover:bg-white/5 transition-colors"
            >
              <ArrowLeft className="w-3.5 h-3.5" />
              <span>Kembali ke Beranda</span>
            </Link>
          </div>
        </div>
      </header>

      {/* Hero Header */}
      <section className="px-4 pt-10 pb-8 bg-gradient-to-b from-[#181826] to-[#0D0D12] border-b border-[#242436]">
        <div className="max-w-4xl mx-auto">
          <div className="inline-flex items-center gap-2 px-3 py-1 rounded-full bg-[#FF5A3C]/10 border border-[#FF5A3C]/30 text-[#FF7B61] text-xs font-black tracking-wider uppercase mb-4">
            <Shield className="w-3.5 h-3.5" />
            <span>Dokumen Resmi & Standar Rilis Google Play</span>
          </div>
          <h1 className="text-3xl sm:text-4xl font-display font-black text-white tracking-tight mb-3">
            Kebijakan Privasi (Privacy Policy)
          </h1>
          <p className="text-sm sm:text-base text-[#A4A4B8] leading-relaxed max-w-2xl mb-4">
            Kebijakan Privasi ini menjelaskan bagaimana aplikasi mobile{" "}
            <strong className="text-white">AltVerse (Alternative Universe)</strong> (package:{" "}
            <code className="px-1.5 py-0.5 rounded bg-black/40 text-[#FFC837] font-mono text-xs">
              com.altverse.app
            </code>
            ) dan platform situs web{" "}
            <strong className="text-white">altverse.web.id</strong> mengumpulkan,
            menggunakan, mengelola, serta melindungi data dan hak privasi Anda.
          </p>
          <div className="flex flex-wrap items-center gap-y-2 gap-x-6 text-xs text-[#8E8EA6]">
            <span>
              Aplikasi: <strong className="text-[#F3F1EC]">AltVerse (Alternative Universe)</strong>
            </span>
            <span>
              Package Name: <strong className="text-[#FFC837]">com.altverse.app</strong>
            </span>
            <span>
              Terakhir Diperbarui: <strong className="text-[#F3F1EC]">{lastUpdated}</strong>
            </span>
          </div>
        </div>
      </section>

      {/* Main Content */}
      <main className="max-w-4xl mx-auto px-4 pt-8">
        {/* Quick Highlights Box */}
        <div className="p-5 rounded-2xl bg-[#1A1A28] border-2 border-[#2F2F45] shadow-[4px_4px_0px_#14141E] mb-10">
          <h2 className="text-sm font-black uppercase tracking-wider text-[#FFC837] mb-3 flex items-center gap-2">
            <CheckCircle2 className="w-4 h-4 text-[#10B981]" />
            Prinsip Utama Privasi AltVerse
          </h2>
          <div className="grid grid-cols-1 sm:grid-cols-3 gap-3 text-xs text-[#CBCBD9]">
            <div className="p-3 rounded-xl bg-black/30 border border-white/5">
              <strong className="block text-white mb-1">Bukan Penjual Data</strong>
              Kami tidak pernah menjual, menyewakan, atau memperdagangkan data pribadi Anda kepada pihak ketiga mana pun.
            </div>
            <div className="p-3 rounded-xl bg-black/30 border border-white/5">
              <strong className="block text-white mb-1">Kontrol Penuh Pengguna</strong>
              Anda dapat mengedit data profil dan meminta penghapusan akun Anda secara permanen kapan saja.
            </div>
            <div className="p-3 rounded-xl bg-black/30 border border-white/5">
              <strong className="block text-white mb-1">Enkripsi Standar Industri</strong>
              Seluruh data dalam transmisi terlindungi protokol HTTPS/TLS dan hash sandi berstandar tinggi.
            </div>
          </div>
        </div>

        {/* Article Body */}
        <div className="space-y-10 text-sm leading-relaxed text-[#CBCBD9]">
          {/* Section 1 */}
          <section id="pendahuluan" className="space-y-3">
            <h2 className="text-xl font-display font-extrabold text-white flex items-center gap-2.5">
              <span className="w-7 h-7 rounded-lg bg-[#FF5A3C] text-[#1D1611] flex items-center justify-center font-black text-xs">
                1
              </span>
              Pendahuluan
            </h2>
            <p>
              Selamat datang di AltVerse. Kami menghormati privasi setiap pengguna, baik pembaca maupun kreator cerita
              Alternative Universe (AU). Kebijakan Privasi ini berlaku untuk semua layanan yang disediakan oleh AltVerse
              melalui aplikasi Android (<code className="text-[#FFC837]">com.altverse.app</code>), aplikasi web, serta
              layanan Application Programming Interface (API) terkait.
            </p>
            <p>
              Dengan mengunduh, memasang, mendaftar, atau menggunakan AltVerse, Anda memahami dan menyetujui praktik
              pengelolaan informasi yang dijelaskan dalam dokumen ini. Jika Anda tidak menyetujui ketentuan ini, Anda dapat
              memilih untuk tidak menggunakan aplikasi kami.
            </p>
          </section>

          {/* Section 2 */}
          <section id="data-yang-dikumpulkan" className="space-y-4">
            <h2 className="text-xl font-display font-extrabold text-white flex items-center gap-2.5">
              <span className="w-7 h-7 rounded-lg bg-[#FF5A3C] text-[#1D1611] flex items-center justify-center font-black text-xs">
                2
              </span>
              Data Pribadi yang Kami Kumpulkan
            </h2>
            <p>
              Kami mengumpulkan informasi yang Anda berikan secara langsung, informasi yang dihasilkan dari penggunaan
              layanan, dan informasi dari penyedia pihak ketiga yang Anda tautkan:
            </p>

            <div className="space-y-3">
              <div className="p-4 rounded-xl bg-[#14141E] border border-[#242436] space-y-2">
                <div className="flex items-center gap-2 text-white font-bold">
                  <UserCheck className="w-4 h-4 text-[#FF5A3C]" />
                  <span>A. Informasi Akun & Profil</span>
                </div>
                <ul className="list-disc list-inside text-xs space-y-1 pl-1 text-[#A4A4B8]">
                  <li>Nama pengguna (username) dan nama tampilan (display name).</li>
                  <li>Alamat email yang valid untuk verifikasi akun, login, dan pemulihan akses.</li>
                  <li>Kata sandi (disimpan hanya dalam bentuk hash kriptografi satu arah yang aman).</li>
                  <li>Foto profil (avatar) dan deskripsi biografi profil yang Anda unggah secara sukarela.</li>
                  <li>Peran akun (Pembaca, Penulis / Kreator, atau Keduanya).</li>
                </ul>
              </div>

              <div className="p-4 rounded-xl bg-[#14141E] border border-[#242436] space-y-2">
                <div className="flex items-center gap-2 text-white font-bold">
                  <Lock className="w-4 h-4 text-[#FFC837]" />
                  <span>B. Otentikasi Google Sign-In</span>
                </div>
                <p className="text-xs text-[#A4A4B8]">
                  Jika Anda memilih masuk menggunakan akun Google pada perangkat Android atau web, kami menerima data
                  identitas dasar dari Google OAuth API:
                </p>
                <ul className="list-disc list-inside text-xs space-y-1 pl-1 text-[#A4A4B8]">
                  <li>Google User ID (pengenal unik untuk validasi token keamanan).</li>
                  <li>Alamat email akun Google Anda.</li>
                  <li>Nama tampilan dan URL foto profil publik Google Anda.</li>
                  <li>
                    <strong className="text-white">Catatan Penting:</strong> Kami tidak pernah meminta, mengakses, atau
                    menyimpan kata sandi akun Google Anda.
                  </li>
                </ul>
              </div>

              <div className="p-4 rounded-xl bg-[#14141E] border border-[#242436] space-y-2">
                <div className="flex items-center gap-2 text-white font-bold">
                  <CreditCard className="w-4 h-4 text-[#10B981]" />
                  <span>C. Transaksi Koin & Keuangan Penulis</span>
                </div>
                <ul className="list-disc list-inside text-xs space-y-1 pl-1 text-[#A4A4B8]">
                  <li>Catatan saldo koin AltVerse, riwayat top up koin, dan pembukaan episode berbayar.</li>
                  <li>
                    Nomor referensi pesanan dan status transaksi dari mitra payment gateway resmi (Midtrans). Kami{" "}
                    <strong>tidak menyimpan nomor kartu kredit, detail CVV, atau kredensial perbankan sensitif</strong> di
                    server kami.
                  </li>
                  <li>
                    Bagi Kreator (Penulis Pro): Nama pemilik rekening, nama bank atau nomor dompet digital (e-wallet /
                    QRIS) untuk keperluan pencairan royalti/pendapatan karya.
                  </li>
                </ul>
              </div>

              <div className="p-4 rounded-xl bg-[#14141E] border border-[#242436] space-y-2">
                <div className="flex items-center gap-2 text-white font-bold">
                  <FileText className="w-4 h-4 text-[#38BDF8]" />
                  <span>D. Konten Buatan Pengguna (User Generated Content - UGC)</span>
                </div>
                <ul className="list-disc list-inside text-xs space-y-1 pl-1 text-[#A4A4B8]">
                  <li>
                    Cerita AU Classic dan Modern yang Anda buat di AltVerse Studio (dialog percakapan, panel gambar komik,
                    sampul cerita, deskripsi bab).
                  </li>
                  <li>Komentar, ulasan bab, tanda suka (likes), daftar koleksi favorit, dan riwayat membaca cerita.</li>
                </ul>
              </div>

              <div className="p-4 rounded-xl bg-[#14141E] border border-[#242436] space-y-2">
                <div className="flex items-center gap-2 text-white font-bold">
                  <Smartphone className="w-4 h-4 text-[#A78BFA]" />
                  <span>E. Data Perangkat & Diagnostik Teknis</span>
                </div>
                <ul className="list-disc list-inside text-xs space-y-1 pl-1 text-[#A4A4B8]">
                  <li>
                    Device Token Firebase Cloud Messaging (FCM) untuk mengirimkan notifikasi rilis bab dan interaksi sosial.
                  </li>
                  <li>Alamat IP, tipe perangkat keras, versi sistem operasi Android, dan versi aplikasi AltVerse.</li>
                  <li>Catatan log sistem untuk audit keamanan, pencegahan serangan DDoS, dan bot abuse.</li>
                </ul>
              </div>
            </div>
          </section>

          {/* Section 3 */}
          <section id="tujuan-penggunaan" className="space-y-3">
            <h2 className="text-xl font-display font-extrabold text-white flex items-center gap-2.5">
              <span className="w-7 h-7 rounded-lg bg-[#FF5A3C] text-[#1D1611] flex items-center justify-center font-black text-xs">
                3
              </span>
              Tujuan Penggunaan Data
            </h2>
            <p>Data pribadi yang dikumpulkan digunakan semata-mata untuk tujuan operasional berikut:</p>
            <ul className="list-disc list-inside space-y-1.5 pl-2">
              <li>
                <strong className="text-white">Menyediakan Layanan Inti:</strong> Memungkinkan Anda membaca cerita AU,
                menggunakan simulator ponsel modern, serta mempublikasikan karya di AltVerse Studio.
              </li>
              <li>
                <strong className="text-white">Sinkronisasi Lintas Perangkat:</strong> Menyimpan progres membaca, bookmark,
                dan kepemilikan koin agar dapat diakses dari smartphone maupun web browser.
              </li>
              <li>
                <strong className="text-white">Pemrosesan Transaksi:</strong> Memfasilitasi pembelian koin dan penyaluran
                bagi hasil kepada penulis secara transparan.
              </li>
              <li>
                <strong className="text-white">Pemberitahuan & Notifikasi:</strong> Memberikan info rilis episode baru dari
                penulis favorit Anda, balasan komentar, serta pencapaian lencana prestasi (dapat diatur atau dinonaktifkan
                kapan saja di menu Pengaturan).
              </li>
              <li>
                <strong className="text-white">Keamanan & Kepatuhan:</strong> Mencegah penyalahgunaan akun, spam, fraud,
                dan memenuhi kewajiban hukum yang berlaku di Indonesia.
              </li>
            </ul>
          </section>

          {/* Section 4 */}
          <section id="pihak-ketiga" className="space-y-4">
            <h2 className="text-xl font-display font-extrabold text-white flex items-center gap-2.5">
              <span className="w-7 h-7 rounded-lg bg-[#FF5A3C] text-[#1D1611] flex items-center justify-center font-black text-xs">
                4
              </span>
              Layanan Pihak Ketiga & Pengungkapan Data
            </h2>
            <p>
              Untuk mengoperasikan aplikasi dengan standar keandalan tinggi, kami bekerja sama dengan penyedia layanan pihak
              ketiga tepercaya. Mitra ini hanya memiliki akses ke data yang diperlukan untuk menjalankan fungsinya masing-masing:
            </p>

            <div className="grid grid-cols-1 sm:grid-cols-2 gap-3 text-xs">
              <div className="p-3.5 rounded-xl bg-[#14141E] border border-[#242436] space-y-1">
                <div className="flex items-center justify-between text-white font-bold">
                  <span>Google Play Services & OAuth</span>
                  <ExternalLink className="w-3 h-3 text-[#A4A4B8]" />
                </div>
                <p className="text-[#8E8EA6]">
                  Digunakan untuk autentikasi Google Sign-In yang aman dan integrasi lingkungan Android.
                </p>
                <a
                  href="https://policies.google.com/privacy"
                  target="_blank"
                  rel="noreferrer"
                  className="text-[#FF5A3C] hover:underline inline-block pt-1"
                >
                  Kebijakan Privasi Google
                </a>
              </div>

              <div className="p-3.5 rounded-xl bg-[#14141E] border border-[#242436] space-y-1">
                <div className="flex items-center justify-between text-white font-bold">
                  <span>Firebase Cloud Messaging (FCM)</span>
                  <ExternalLink className="w-3 h-3 text-[#A4A4B8]" />
                </div>
                <p className="text-[#8E8EA6]">
                  Layanan Google LLC untuk menyalurkan notifikasi push instan ke perangkat pengguna.
                </p>
                <a
                  href="https://firebase.google.com/support/privacy"
                  target="_blank"
                  rel="noreferrer"
                  className="text-[#FF5A3C] hover:underline inline-block pt-1"
                >
                  Kebijakan Privasi Firebase
                </a>
              </div>

              <div className="p-3.5 rounded-xl bg-[#14141E] border border-[#242436] space-y-1">
                <div className="flex items-center justify-between text-white font-bold">
                  <span>Cloudflare Inc. (CDN & R2)</span>
                  <ExternalLink className="w-3 h-3 text-[#A4A4B8]" />
                </div>
                <p className="text-[#8E8EA6]">
                  Penyimpanan media terenkripsi (gambar bab, avatar) dan sistem mitigasi keamanan jaringan.
                </p>
                <a
                  href="https://www.cloudflare.com/privacypolicy/"
                  target="_blank"
                  rel="noreferrer"
                  className="text-[#FF5A3C] hover:underline inline-block pt-1"
                >
                  Kebijakan Privasi Cloudflare
                </a>
              </div>

              <div className="p-3.5 rounded-xl bg-[#14141E] border border-[#242436] space-y-1">
                <div className="flex items-center justify-between text-white font-bold">
                  <span>Midtrans Payment Gateway</span>
                  <ExternalLink className="w-3 h-3 text-[#A4A4B8]" />
                </div>
                <p className="text-[#8E8EA6]">
                  Pemrosesan transaksi pembelian koin melalui QRIS, transfer bank, dan e-wallet resmi berlisensi Bank Indonesia.
                </p>
                <a
                  href="https://midtrans.com/privacy-policy"
                  target="_blank"
                  rel="noreferrer"
                  className="text-[#FF5A3C] hover:underline inline-block pt-1"
                >
                  Kebijakan Privasi Midtrans
                </a>
              </div>
            </div>
          </section>

          {/* Section 5: MANDATORY GOOGLE PLAY REQUIREMENT */}
          <section
            id="penghapusan-akun"
            className="p-5 rounded-2xl bg-[#1F1714] border-2 border-[#FF5A3C]/40 space-y-3 shadow-[4px_4px_0px_#14141E]"
          >
            <div className="flex items-center gap-2 text-[#FF5A3C] font-black uppercase tracking-wider text-sm">
              <Trash2 className="w-4 h-4" />
              <span>5. Hak Pengguna & Prosedur Penghapusan Akun / Data</span>
            </div>
            <p className="text-white font-medium">
              Sesuai ketentuan Google Play Developer Policy mengenai Data Pengguna (User Data), kami memberikan hak penuh
              kepada pengguna untuk menghapus akun dan seluruh data pribadi yang tersimpan di platform kami.
            </p>
            <div className="space-y-2 text-xs text-[#CBCBD9]">
              <p>
                <strong className="text-white">Langkah Permintaan Penghapusan Akun:</strong>
              </p>
              <ol className="list-decimal list-inside space-y-1.5 pl-2 text-[#A4A4B8]">
                <li>
                  <strong className="text-white">Melalui Aplikasi:</strong> Masuk ke tab{" "}
                  <code className="text-[#FFC837]">Profil</code> &gt; pilih ikon{" "}
                  <code className="text-[#FFC837]">Pengaturan</code> &gt; gulir ke opsi{" "}
                  <code className="text-[#FFC837]">Hapus Akun</code>, lalu konfirmasi penghapusan.
                </li>
                <li>
                  <strong className="text-white">Melalui Email Bantuan Resmi:</strong> Kirimkan email ke alamat{" "}
                  <a href={`mailto:${contactEmail}`} className="text-[#FF5A3C] font-bold underline">
                    {contactEmail}
                  </a>{" "}
                  atau{" "}
                  <a href={`mailto:${supportEmail}`} className="text-[#FF5A3C] font-bold underline">
                    {supportEmail}
                  </a>{" "}
                  dengan subjek <em>&quot;Permintaan Penghapusan Akun dan Data Pribadi AltVerse&quot;</em> menggunakan
                  alamat email yang terdaftar pada akun Anda.
                </li>
              </ol>
              <p className="pt-2 text-[#8E8EA6]">
                <strong className="text-white">Batas Waktu Retensi:</strong> Setelah permintaan diverifikasi, data identitas
                pribadi Anda (email, nama, hash password, foto profil, dan token perangkat) akan dihapus secara permanen
                dari basis data aktif kami dalam kurun waktu maksimal{" "}
                <strong className="text-white">30 (tiga puluh) hari kalender</strong>. Data log keamanan yang diagregasi
                dapat disimpan secara teranonimkan untuk keperluan kepatuhan audit hukum.
              </p>
            </div>
          </section>

          {/* Section 6 */}
          <section id="perlindungan-anak" className="space-y-3">
            <h2 className="text-xl font-display font-extrabold text-white flex items-center gap-2.5">
              <span className="w-7 h-7 rounded-lg bg-[#FF5A3C] text-[#1D1611] flex items-center justify-center font-black text-xs">
                6
              </span>
              Perlindungan Privasi Anak (Children&apos;s Privacy)
            </h2>
            <div className="p-4 rounded-xl bg-[#14141E] border border-[#242436] flex items-start gap-3">
              <AlertTriangle className="w-5 h-5 text-[#FFC837] shrink-0 mt-0.5" />
              <div className="text-xs space-y-1 text-[#CBCBD9]">
                <p>
                  Aplikasi AltVerse tidak dirancang atau ditujukan untuk anak-anak di bawah usia 13 tahun (atau batas usia
                  minimum yang ditentukan oleh undang-undang perlindungan data di wilayah Anda).
                </p>
                <p className="text-[#8E8EA6]">
                  Kami tidak secara sadar mengumpulkan data pribadi dari anak-anak di bawah batas usia tersebut. Jika orang
                  tua atau wali mendapati bahwa anak mereka telah memberikan data pribadi kepada kami tanpa izin, silakan
                  segera hubungi kami di <code className="text-[#FFC837]">{contactEmail}</code> agar kami dapat mengambil
                  tindakan cepat untuk menghapus akun dan data tersebut dari sistem kami.
                </p>
              </div>
            </div>
          </section>

          {/* Section 7 */}
          <section id="keamanan-data" className="space-y-3">
            <h2 className="text-xl font-display font-extrabold text-white flex items-center gap-2.5">
              <span className="w-7 h-7 rounded-lg bg-[#FF5A3C] text-[#1D1611] flex items-center justify-center font-black text-xs">
                7
              </span>
              Keamanan Data (Data Security)
            </h2>
            <p>
              Kami menerapkan standar keamanan teknis dan organisasi yang ketat untuk mencegah akses tanpa hak, pengubahan,
              atau kebocoran data Anda:
            </p>
            <ul className="list-disc list-inside space-y-1 pl-2 text-xs text-[#A4A4B8]">
              <li>Enkripsi data saat transmisi menggunakan Transport Layer Security (TLS 1.2 / TLS 1.3).</li>
              <li>Penyimpanan kata sandi menggunakan fungsi hashing satu arah yang tahan terhadap brute-force.</li>
              <li>Pembatasan akses internal berbasis peran (Role-Based Access Control) yang dipantau ketat.</li>
              <li>Perlindungan infrastruktur web dari serangan otomatis dan bot melalui Cloudflare WAF.</li>
            </ul>
          </section>

          {/* Section 8 */}
          <section id="perubahan-kebijakan" className="space-y-3">
            <h2 className="text-xl font-display font-extrabold text-white flex items-center gap-2.5">
              <span className="w-7 h-7 rounded-lg bg-[#FF5A3C] text-[#1D1611] flex items-center justify-center font-black text-xs">
                8
              </span>
              Perubahan pada Kebijakan Privasi
            </h2>
            <p>
              Kami berhak memperbarui Kebijakan Privasi ini secara berkala untuk mencerminkan perubahan pada fitur layanan,
              teknologi, atau regulasi hukum yang berlaku. Setiap perubahan substansial akan diumumkan melalui pembaruan di
              halaman ini serta penyesuaian tanggal &quot;Terakhir Diperbarui&quot; di bagian atas. Kami menganjurkan Anda
              untuk meninjau halaman ini secara berkala.
            </p>
          </section>

          {/* Section 9 */}
          <section id="kontak-kami" className="space-y-4 pt-4 border-t border-[#242436]">
            <h2 className="text-xl font-display font-extrabold text-white flex items-center gap-2.5">
              <span className="w-7 h-7 rounded-lg bg-[#FF5A3C] text-[#1D1611] flex items-center justify-center font-black text-xs">
                9
              </span>
              Informasi Kontak Pengembang
            </h2>
            <p>
              Jika Anda memiliki pertanyaan, keluhan, atau permintaan terkait hak privasi dan perlindungan data pribadi Anda
              di AltVerse, silakan hubungi tim kami melalui saluran resmi berikut:
            </p>
            <div className="p-4 rounded-xl bg-[#14141E] border border-[#242436] space-y-2 text-xs">
              <div className="flex items-center gap-2 text-white">
                <Database className="w-4 h-4 text-[#FF5A3C]" />
                <span>Pengembang: <strong>Tim AltVerse Platform</strong></span>
              </div>
              <div className="flex items-center gap-2 text-white">
                <Mail className="w-4 h-4 text-[#FFC837]" />
                <span>
                  Email Khusus Privasi:{" "}
                  <a href={`mailto:${contactEmail}`} className="text-[#FF5A3C] hover:underline font-bold">
                    {contactEmail}
                  </a>
                </span>
              </div>
              <div className="flex items-center gap-2 text-white">
                <Mail className="w-4 h-4 text-[#10B981]" />
                <span>
                  Email Bantuan Umum:{" "}
                  <a href={`mailto:${supportEmail}`} className="text-[#FF5A3C] hover:underline font-bold">
                    {supportEmail}
                  </a>
                </span>
              </div>
              <div className="flex items-center gap-2 text-white">
                <ExternalLink className="w-4 h-4 text-[#38BDF8]" />
                <span>
                  Website Resmi:{" "}
                  <a href="https://altverse.web.id" className="text-[#FFC837] hover:underline font-bold">
                    https://altverse.web.id
                  </a>
                </span>
              </div>
              <div className="text-[#8E8EA6] pt-1">
                Lokasi: Indonesia | Layanan Terdaftar untuk Platform Google Play Store & Web
              </div>
            </div>
          </section>
        </div>
      </main>

      {/* Footer */}
      <footer className="max-w-4xl mx-auto px-4 mt-16 pt-6 border-t border-[#242436] text-xs text-[#8E8EA6] flex flex-col sm:flex-row items-center justify-between gap-4">
        <div>
          &copy; {new Date().getFullYear()} AltVerse (Alternative Universe). Hak Cipta Dilindungi.
        </div>
        <div className="flex items-center gap-4">
          <Link href="/" className="hover:text-white transition-colors">
            Beranda
          </Link>
          <Link href="/privacy" className="text-white font-bold">
            Kebijakan Privasi
          </Link>
          <Link href="/login" className="hover:text-white transition-colors">
            Masuk
          </Link>
          <Link href="/register" className="hover:text-white transition-colors">
            Daftar
          </Link>
        </div>
      </footer>
    </div>
  );
}

