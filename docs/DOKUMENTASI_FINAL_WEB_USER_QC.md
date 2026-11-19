# Dokumentasi Final Web User (`web_app`) & Panduan QC

Dokumen ini merupakan panduan serah-terima untuk tim atau agent QC guna menguji aplikasi web pengguna Altverse (`web_app/`). Pembaruan terakhir: **19 November 2026, WIB**. Perbaikan Classic/Modern Studio, external wrapper, BGM, QRIS manual, penggantian bukti bayar, serta validasi akses lintas Go, Next.js, dan Flutter telah diuji lokal sesuai cakupan di bawah. Hasil ini tidak menyatakan patch sudah di-deploy.

Status `server-kimm` tag **`2026.11.16.1`** di bagian lingkungan dan smoke test adalah **snapshot pengamatan 16 November 2026**, bukan pemeriksaan ulang produksi pada 19 November. Perbaikan lokal Google Auth, QC-8, QC-9, dan Studio lanjutan tetap dibedakan dari snapshot produksi tersebut. Rujukan lanjutan: [handoff 19 November](AU_STUDIO_HANDOFF_2026-11-19.md), [Knowledge Base AU Studio](AU_STUDIO_KNOWLEDGE_DAN_STATUS.md), dan [matriks kemampuan Modern](research/2026-11-19-modern-capability-matrix.md). Status Limited dalam matriks belum dianggap selesai.

---

## 1. Lingkungan Uji & Status Deploy Produksi

| Komponen | Nilai / Status Terverifikasi (`2026-11-16`) |
| --- | --- |
| Web User (Snapshot Produksi 16 November) | `https://altverse.web.id` (`altverse-web:2026.11.16.1`, saat diperiksa `Up`) |
| API Gateway (Snapshot Produksi 16 November) | `https://api.altverse.web.id/api/v1` (`altverse-api:2026.11.16.1`, saat diperiksa `Up`, `healthy`) |
| CDN Media R2 | `https://img.altverse.web.id` |
| Folder Source Web User | `web_app/` (`Next.js 16.2.9`, React `19.2.4`, TypeScript `5`, port internal `3001`) |
| Backend Pasangan Discovery & Auth | `backend_golang/controllers/reader/discover_controller.go`, `backend_golang/controllers/shared/google_auth_controller.go` |
| Catatan Workspace Lokal 19 November | Patch Google Auth, Classic/Modern Studio, external reader, BGM, dan pembayaran berada di working tree lokal; tidak ada deploy produksi pada sesi QC ini |

---

## 2. Ringkasan Perubahan & Perbaikan Root Cause (`web_app` + Terkait)

### 2.1 Pipeline Media, Gambar Tidak Tampil, Soft-404, & Rate-Limit
Masalah sebelumnya: gambar panel atau cover dianggap hilang saat browsing cepat atau membaca episode multi-panel karena pembatasan request dan respons error HTML palsu (`200 OK`) dari upstream.

- **Bypass Edge Rate-Limit Gambar** ([middleware.ts](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/middleware.ts#L149)):
  - Rute `/api/images/*` dikecualikan dari limiter 240 req/menit per IP (`pathname.startsWith("/api/") && !pathname.startsWith("/api/images/")`) sehingga loading banyak panel dan thumbnail di satu episode tidak memicu HTTP `429`.
- **Validasi Konten & Urutan Upstream Image Proxy** ([route.ts](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/app/api/images/[...path]/route.ts)):
  - `fetchFirst` mengambil media dari `${R2_PUBLIC_BASE}/${joinedPath}` lalu fallback ke `${BACKEND_INTERNAL_URL}/images/${joinedPath}`.
  - Respons non-media (misalnya HTML/JSON soft-404 dengan status `200`) ditolak oleh `isAcceptedMediaProxyContentType` (`proxy-security.ts`) dan diperlakukan sebagai gagal, bukan diteruskan ke `<img>`.
  - Objek yang tidak ditemukan membalas jujur `404` (`Content-Type: text/plain`, `Not Found`).
  - Respons valid dilindungi header `X-Content-Type-Options: nosniff`, `Content-Security-Policy: default-src 'none'; sandbox`, `Cache-Control: public, max-age=31536000, immutable`, serta `resolveSafeProxyResponseType`.
- **Normalisasi Path & Single-Hop Retry Fallback** ([proxy-security.ts](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/lib/proxy-security.ts#L84-L278), [api-client.ts](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/lib/api-client.ts)):
  - `resolveMediaUrl` menormalisasi URL `r2://`, `*.r2.dev/`, `/aureader/...`, `/api/v1/images/...`, `/images/...` (kecuali domain `img.altverse.web.id`), serta path relatif (`covers/...`, `episodes/...`, dll.) ke format aman, sambil memblokir scheme berbahaya (`javascript:`, `vbscript:`, `file:`, `about:`, `data:image/svg+xml`) dan folder privat (`proofs/`, `private/`).
  - `resolveMediaFallbackUrl` + `applyMediaFallbackOnError` mencoba fallback **maksimal 1 kali** dari URL CDN eksternal yang gagal ke proxy same-origin `/api/images/<key>` menggunakan penanda `img.dataset.fallbackTried = "1"` agar tidak terjadi loop `onError` tanpa henti.

### 2.2 Episode Loading, State Reset, & Player Selection
- **Reset State Penuh & Force Refresh** ([reading-view.tsx](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/components/reader/reading-view.tsx#L117-L292)):
  - Setiap perpindahan seri/episode mereset seluruh state (`episode`, `pages`, `previewPages`, `auScript`, `phoneConfig`, `characters`, `savedCarouselPage`, `isLocked`, `loadError`) agar konten episode lama tidak terbawa ke episode baru.
  - Fetch detail episode dan daftar episode memakai `{ forceRefresh: true }` dan `per_page: 100`.
  - Jika pemuatan gagal (`epRes.success === false`), UI menampilkan pesan error dan tombol `Muat Ulang Episode` untuk reload.
- **Pemilihan Mode Reader & Pencocokan Episode** ([reader-logic.ts](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/lib/reader-logic.ts#L54-L145)):
  - `shouldRenderModernPlayer` mencegah episode yang memiliki halaman visual terunggah (`pages.length > 0`) jatuh ke shell `ModernPhonePlayer` kosong ketika tidak ada data script (`checkpoints`, `scenes`, `nodes`) atau konten app substantif di `phoneConfig` (key dekoratif seperti `frame`, `theme`, `passcode` diabaikan melalui `IGNORED_PHONE_META_KEYS`).
  - `findEpisodeIndex` memprioritaskan `currentEpisodeId` sebelum mencocokkan `episode_number` numerik/desimal atau string agar navigasi `Prev` / `Next` tidak tertukar antara DB `id` dan nomor episode.
- **Carousel Panel Retry & Deep-Link Share** ([ClassicCarouselReader.tsx](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/components/reader/ClassicCarouselReader.tsx#L257-L398), [classic-fase5-logic.ts](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/lib/classic-fase5-logic.ts#L103-L115)):
  - Setiap slide menerapkan `applyMediaFallbackOnError`, dan jika masih gagal, slide beralih ke panel error dengan tombol `Muat Ulang Panel` (`?retry=N`) tanpa memblokir slide lain.
  - Tombol share panel memakai `buildPanelSharePath` (`/series/{slugOrId}/{episodeRef}?panel={panelUid}`) berdasarkan origin `altverse.web.id`.

### 2.3 Discovery, Continue Reading, Library, Search, Profil Author, & Upload Studio
- **Sinkronisasi Backend Discovery** ([discover_controller.go](file:///c:/Users/zoan/Documents/development/test/altverse/backend_golang/controllers/reader/discover_controller.go)):
  - `GetSeries` kini mengisi `IsLiked`, `IsFollowingAuthor` (khusus viewer `reader`), dan `AuthorFollowersCount`.
  - `ListSeries` mendukung parameter `genre` berbasis ID, nama, atau slug.
  - `ListEpisodes` menerima `id` numerik maupun `slug`.
  - `Search` memetakan `sort=latest` ke `OrderBy="newest"`.
  - `buildContinueReadingItem` menyertakan field navigasi lengkap (`series_slug`, `last_episode_id`, `progress_percentage`, `last_episode`).
- **Continue Reading & Kartu Seri** ([reader-logic.ts](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/lib/reader-logic.ts#L147-L204), [page.tsx](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/app/page.tsx), [series-card.tsx](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/components/shared/series-card.tsx)):
  - `extractContinueReadingTarget` dan `buildEpisodeReadHref` menormalkan bentuk payload datar maupun nested ke `/series/{slugOrId}/{episodeNumber}` (fallback `/read/{seriesId}/{episodeId}`), dipakai di Home (`page.tsx`) dan Library (`library/page.tsx`).
  - `SeriesCard` mengarahkan ke canonical `/series/${slugOrId}`, menampilkan badge `AU Modern` / `AU Classic`, `UP · Ep. N`, indikator `Wattpad` / `Referensi` bila `source_url` terisi, serta `applyMediaFallbackOnError` untuk cover.
- **Detail Seri** ([series/[id]/page.tsx](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/app/series/[id]/page.tsx)):
  - Mengambil detail dan hingga `100` episode dengan `forceRefresh: true`, menambahkan `applyMediaFallbackOnError` pada gambar cover, avatar karakter, dan thumbnail part, merender tautan referensi `source_url`, dan menyalin `window.location.href` pada tombol Share.
- **Library & Koleksi** ([library/page.tsx](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/app/library/page.tsx)):
  - Menunggu `isInitialized` sebelum memutus sesi belum login, memperbaiki tampilan `Halaman terakhir`, serta menambah accordion lihat isi koleksi (`reader/collections/{colId}`) dan tombol `Keluarkan` seri dari koleksi.
- **Search / Discover** ([search/page.tsx](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/app/search/page.tsx)):
  - Menambah filter format (`Semua Format`, `AU Modern (HP)`, `AU Classic (Thread)`) lewat parameter `au_type`, serta opsi urutan `trending`, `popular`, `latest`, dan `liked`.
- **Profil Publik Author & Tip Koin** ([author-profile/[id]/page.tsx](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/app/author-profile/[id]/page.tsx)):
  - Memprioritaskan `pen_name`, membatasi tombol Follow hanya untuk role `reader`, menampilkan tombol `Kelola Pengikut` jika author membuka profilnya sendiri, serta menyediakan modal kirim tip koin (`wallet/tip`) yang otomatis menyegarkan saldo/profil.
- **Manajemen Seri & Upload Halaman Author** ([author/series/page.tsx](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/app/author/series/page.tsx), [author/episodes/[id]/pages/page.tsx](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/app/author/episodes/[id]/pages/page.tsx)):
  - Mengisi `source_url` pada form buat/edit seri dan memakai `path` relatif (`res.data?.path`) untuk menyimpan cover dan halaman.
  - Pada seri berformat `classic`, unggahan file dari halaman manajemen page disinkronkan per batch 20 item ke `author/episodes/${episodeId}/panels/upload-slides` agar `classic_panels` dan halaman reader tetap selaras 1:1.

### 2.4 Share Link Canonical, Sitemap, Notifikasi, Auth Google, & Hardening BFF
- **Domain Resmi `altverse.web.id`**:
  - Pencarian string `austories` di seluruh file `.ts`, `.tsx`, dan `.mjs` dalam `web_app/` menghasilkan `0` kecocokan.
  - Sitemap dinamis ([sitemap.ts](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/app/sitemap.ts)) memindai seluruh halaman `per_page=50` (mengatasi batas 50 seri pertama) dengan `force-dynamic` dan base URL `NEXT_PUBLIC_APP_URL || "https://altverse.web.id"`.
  - Target notifikasi web ([notification-target.ts](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/lib/notification-target.ts)) hanya mengizinkan origin `altverse.web.id` / `www.altverse.web.id` atau path relatif aman, serta memetakan rute `/series/{slug}/episodes/{ep}` lama ke `/series/{slug}/{ep}`.
- **Autentikasi BFF & Google Sign-In/Sign-Up**:
  - [api/auth/login/route.ts](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/app/api/auth/login/route.ts): menerima email/password atau Google `id_token`, memblokir honeypot `_hp`, menolak akun ber-role `admin` di portal Web User (HTTP `403`), meneruskan flag `new_account` untuk akun Google baru, dan menyimpan access/refresh token hanya di cookie `HttpOnly` (tidak dikirim ke state browser).
  - [google-sign-in-button.tsx](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/components/shared/google-sign-in-button.tsx), [login/page.tsx](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/app/login/page.tsx), [register/page.tsx](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/app/register/page.tsx):
    - Tersedia di kedua halaman `/login` (`variant="signin"`) maupun `/register` (`variant="signup"` dengan `preferredRole={role}` `reader`/`author`).
    - Menginisialisasi Google Identity Services (`accounts.google.com/gsi/client`) hanya sekali per instance GIS + `client_id` (guard modul `initializedAccountsId` / `initializedClientId` + handler stabil `activeCredentialHandler`, opsi `ux_mode: "popup"`, `auto_select: false`, `itp_support: true`) sehingga perubahan tema, React StrictMode, atau navigasi SPA `/login` <-> `/register` tidak memutus callback popup.
    - Merender kontainer tombol GIS (`buttonRef`) dengan dimensi terukur (tanpa `display: none` saat `id.renderButton` dipanggil) dengan overlay indikator `Memuat ...` / `Memproses ...`.
    - Alur paska-konfirmasi Google: akun baru (`new_account: true`) dengan pilihan role `author` pada `/register` langsung memanggil `POST /api/auth/switch-role` `{ role: "author" }` lalu masuk ke `/onboarding`; akun lama (`new_account: false`) mempertahankan role aslinya dan diarahkan ke `?next=` yang tervalidasi aman (`resolveSafeNextPath`), `/author/dashboard`, atau `/`, disertai `router.refresh()`.
    - Menjaga guard keamanan backend `403 email_requires_password` (tidak otomatis menggabungkan akun Google ke akun password yang sudah ada tanpa login password lebih dulu).
  - **Prasyarat Infrastruktur Google Cloud Console (Wajib untuk Live Domain)**:
    - Pengujian live CDP pada `https://altverse.web.id/login` menunjukkan Google Client ID produksi (`162738627648-log3vnc3h42qvr9ob9jqd6vq2q8701dj.apps.googleusercontent.com`) menerima respons HTTP `403` dari `accounts.google.com/gsi/button` dengan log `[GSI_LOGGER]: The given origin is not allowed for the given client ID.` dan popup `origin_mismatch`. Pastikan `https://altverse.web.id` (serta origin dev lokal bila perlu, mis. `http://localhost:3000`) sudah ditambahkan di **Authorized JavaScript origins** pada Google Cloud Console OAuth 2.0 Web Client ID tersebut.
  - **Isolasi Cache Antar Akun** ([auth-store.ts](../web_app/lib/auth-store.ts), [api-client.ts](../web_app/lib/api-client.ts)): pembaruan 19 November membatasi cache dan in-flight request berdasarkan epoch sesi/cache serta perubahan ID pengguna. Respons refresh profile lama tidak dapat memasang ulang identitas akun sebelumnya. Reader juga membersihkan payload lama ketika sesi atau akses berubah.
  - **Header Keamanan & Cache Dokumen HTML** ([next.config.ts](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/next.config.ts)): `output: "standalone"`, `Cross-Origin-Opener-Policy: same-origin-allow-popups` (menjaga koneksi `window.opener` popup OAuth Google), `X-Frame-Options: DENY`, `Content-Security-Policy: frame-ancestors 'none'`, `X-Content-Type-Options: nosniff`, dan `Cache-Control: no-cache, must-revalidate` untuk dokumen non-aset statis.

---

### 2.5 Pembaruan Studio, External Reader, BGM, dan Bukti Bayar pada 19 November

- **Mode AU Modern per episode**: author memilih Modern Studio atau `external_link`, memeriksa URL publik, dan melihat status review. Sumber baru atau berubah menjadi draf `pending_review`; domain hosting terpercaya tetap memerlukan pemeriksaan isi. Duplikat sumber ditinjau manual dengan konfirmasi hak, bukan auto-ban.
- **Kontrak dan konkurensi**: URL navigasi mempertahankan slash/fragment yang bermakna, sedangkan `normalized_url` dipakai untuk review dan deteksi duplikat. `expected_external_revision` menjaga save dan keputusan admin; pergantian mode turut menginvalidasi revisi native agar editor lama tidak menerbitkan sumber yang salah.
- **Wrapper reader**: Web memakai iframe sandbox jika embed diizinkan situs, atau kartu sumber dan tombol tab baru bila diblokir. Flutter memakai WebView dengan navigasi terbatas pada origin sumber. Info sumber, laporan, bookmark, like, dan navigasi episode tetap tersedia. Domain internal Altverse beserta subdomain, tujuan privat, shortener, dan berkas unduhan ditolak oleh lapisan validasi server.
- **Paywall dan durasi baca**: URL, domain, dan BGM disembunyikan sebelum akses. GET awal dan tracking lama tidak menghitung view/XP external reader. Endpoint `external-read` memerlukan token bertanda tangan yang terikat sumber/revisi/viewer dan telah berumur minimal 15 detik di server. Klien hanya mengakumulasi waktu ketika cerita dimuat dan tampilan aktif; akses diperiksa ulang saat pencatatan.
- **BGM empat mode**: satu picker upload/URL digunakan untuk Classic upload, Classic Studio, Modern Studio, dan Modern external link. Reader mengonsumsi `music_path`/`music_title` top-level setelah akses diberikan. Pada sumber eksternal, musik menunggu tindakan Putar. Revoke, pergantian akun, refetch gagal, dan keluar reader membersihkan sumber serta media lama.
- **QRIS manual dan penggantian bukti**: pilih paket -> Bayar -> modal QRIS terikat order -> unggah screenshot wajib -> konfirmasi WhatsApp -> review admin. Penggantian bukti tetap privat, tidak otomatis mengaktifkan koin/Pro, dan pembersihan bukti lama tidak boleh menghapus referensi aktif. Respons upload lama tidak boleh memasang bukti pada order lain.
- **Batas perlindungan**: paywall hanya menahan pengiriman URL melalui Altverse. URL publik yang sudah diketahui tetap dapat dibuka di luar aplikasi, dan isi pihak ketiga dapat berubah setelah review. Token 15 detik membuktikan waktu sejak masuk yang diverifikasi server, bukan perhatian manusia terhadap halaman lintas origin.

## 3. Peta Route `web_app` untuk Cakupan QC

### Halaman Publik & Reader
- `/` (`page.tsx`): Home / FYP / Continue Reading / Daftar Seri
- `/onboarding` (`onboarding/page.tsx`): Onboarding & pilihan preferensi awal
- `/search` (`search/page.tsx`): Discover, pencarian karya & kreator, filter format (`modern` / `classic`), genre, urutan
- `/series/[id]` (`series/[id]/page.tsx`): Detail seri (support numeric ID atau slug), daftar episode, like, bookmark/koleksi, share, referensi `source_url`
- `/series/[id]/[episode]` (`series/[id]/[episode]/page.tsx`): Route canonical reader berdasarkan nomor episode / slug (dipakai juga untuk share deep-link `?panel=<uid>`)
- `/read/[seriesId]/[episodeId]` (`read/[seriesId]/[episodeId]/page.tsx`): Route reader langsung by ID
- `/author-profile/[id]` (`author-profile/[id]/page.tsx`): Profil publik kreator, daftar karya, follow (reader), kirim tip koin
- `/u/[userId]` (`u/[userId]/page.tsx`): Profil publik reader
- `/leaderboard`, `/badges`, `/missions`, `/activity`, `/library`, `/wallet`, `/notifications`, `/profile`, `/settings`
- `/login`, `/register`, `/reset-password`, `/privacy`, `/privacy-policy`, `/classic-playground`

### Halaman Author Mode
- `/author/dashboard` (`author/dashboard/page.tsx`), `/author/analytics`, `/author/pro`, `/author/withdrawals`, `/author/builder`
- `/author/series` (`author/series/page.tsx`) & `/author/series/[id]/episodes`
- `/author/episodes/[id]/pages` (`author/episodes/[id]/pages/page.tsx`), `classic-studio`, `modern-studio`

### BFF Internal Routes (`/api/*`)
- `/api/auth/login`, `/api/auth/register`, `/api/auth/logout`, `/api/auth/session`, `/api/auth/switch-role`
- `/api/proxy/[...path]` (meneruskan API terautentikasi ke backend dengan cookie `HttpOnly`, dilindungi `isSafeApiProxyPath`)
- `/api/images/[...path]` (proxy media aman R2 -> backend internal, support `GET` & `HEAD`)

---

## 4. Checklist & Skenario QC untuk Agent Penguji

### Prioritas P0 (Kritis: Episode, Gambar, Auth, & Pembayaran)
1. **Load Episode & Tampilan Gambar**:
   - Buka minimal 1 seri **AU Classic** (hasil upload slides & hasil Classic Studio) dan 1 seri **AU Modern**.
   - Verifikasi seluruh gambar cover, avatar karakter, dan panel/halaman tampil normal; di DevTools Network tidak boleh ada loop request `/api/images/...` yang berulang untuk URL yang sama (`data-fallback-tried="1"` membatasi retry ke 1x).
   - Uji akses URL gambar yang tidak ada (`/api/images/covers/tidak-ada-test.jpg`): wajib membalas HTTP `404` (`text/plain`), bukan `200` HTML.
   - Buka episode visual biasa (bukan Modern HP dengan node/scene): pastikan tampil di reader halaman/carousel, bukan layar `ModernPhonePlayer` kosong.
   - Uji perpindahan beruntun antar episode (`Next Episode` -> `Prev Episode` -> buka episode lain): pastikan halaman/script episode sebelumnya hilang seketika saat loading, lalu konten episode target ter-load penuh tanpa terpotong.
   - Uji kasus error/gagal muat slide di carousel: pastikan tombol `Muat Ulang Panel` muncul dan memuat ulang gambar saat diklik.
2. **Auth Email, Google Sign-In/Sign-Up, & Batas Role**:
   - **Login Google di `/login` & `/register`**: pastikan `https://altverse.web.id` sudah terdaftar di Authorized JavaScript origins Google Cloud Console, lalu verifikasi tombol Google muncul di `/login` dan `/register` (`GET /api/v1/auth/google/config` mengembalikan `enabled: true`, `web_enabled: true`).
   - **Register akun Google baru (`/register`)**: uji pilih mode `Reader` lalu pilih akun Google baru -> harus masuk ke `/onboarding` lalu aktif sebagai `reader`; ulangi dengan akun Google baru lain dan pilih `Mode Author Studio` -> `/api/auth/switch-role` dipanggil sehingga akun aktif ber-role `author` dan masuk `/onboarding`.
   - **Login akun Google lama & redirect `?next=`**: login ulang via `/login` (atau via `/register` menggunakan akun lama) -> harus langsung masuk sesuai role akun asli (atau tujuan `?next=...` yang valid) tanpa memaksa ubah role, serta tanpa menyimpan token di `localStorage` atau `sessionStorage`.
   - **Guard keamanan email password (`403 email_requires_password`)**: coba login Google dengan email yang sebelumnya terdaftar via password -> harus ditolak `403` dan menampilkan pesan terstruktur agar masuk lewat password lebih dulu.
   - Uji login dengan akun `admin`: wajib ditolak HTTP `403` oleh `/api/auth/login`.
   - Logout lalu login ke akun reader kedua: pastikan saldo koin, riwayat baca, dan daftar bookmark tidak menampilkan data cache milik akun sebelumnya (`clearAllApiCaches()`).
3. **Alur Episode Terkunci (Paywall) & Wallet / Author Pro**:
   - Buka episode terkunci saat belum login dan saat koin tidak cukup vs cukup: pastikan banner paywall tampil dengan preview pages (jika ada), dan setelah unlock halaman langsung terbuka tanpa harus refresh manual.
   - Uji alur order QRIS di `/wallet` dan `/author/pro`: pastikan modal QR tidak terbuka bila pembuatan order ditolak backend, dan tombol submit proof terkunci selama upload.
   - Ganti screenshot bukti pada order yang sama, tutup/buka modal, dan coba order lain: preview, referensi tersimpan, dan tautan WhatsApp harus tetap terkait order aktif. Bukti baru tidak boleh menyetujui transaksi secara otomatis.
   - Untuk Modern external link, pastikan paywall tidak membuat iframe/WebView atau memuat BGM. Setelah unlock, uji sumber embeddable dan fallback. Revoke akses lalu simulasikan refetch gagal: sumber dan musik lama wajib hilang.

### Prioritas P1 (Alur Utama Reader, Author, & Share Link)
4. **Share Link, Deep-Link Panel, & Domain `altverse.web.id`**:
   - Klik tombol Share di halaman seri (`/series/[id]`): salinan clipboard harus memakai URL aktif `https://altverse.web.id/series/...` tanpa string `austories.com`.
   - Klik tombol Share Slide pada `ClassicCarouselReader`: URL salinan harus berbentuk `https://altverse.web.id/series/{slugOrId}/{episodeRef}?panel={panelUid}` dan saat dibuka di tab baru otomatis melompat ke slide tersebut.
   - Klik notifikasi di `/notifications`: URL target internal diarahkan dengan benar (`/series/{slug}/{ep}`, `/author-profile/{id}`, `/wallet`, dll.), sementara host asing ditolak.
   - Cek `https://altverse.web.id/sitemap.xml`: pastikan merender daftar URL seri `https://altverse.web.id/series/...`.
5. **Home (`Continue Reading`), Library, Search, & Profil**:
   - Baca beberapa halaman pada sebuah episode, kembali ke `/` dan `/library`: kartu Continue Reading harus mengarah tepat ke `/series/{slugOrId}/{episodeNumber}` dengan progress bar masuk akal.
   - Di `/library` tab Koleksi: buka isi koleksi, klik judul seri, lalu uji tombol `Keluarkan` seri dari koleksi dan hapus koleksi.
   - Di `/search`: uji pencarian teks, filter format (`AU Modern (HP)` vs `AU Classic (Thread)`), filter genre, dan sort (`trending`, `popular`, `latest`, `liked`).
   - Di `/author-profile/[id]`: uji tombol Follow sebagai `reader` (berubah status + angka pengikut tetap konsisten setelah refresh), kirim tip koin dari modal tip, dan pastikan role `author` diarahkan beralih ke `reader` jika mencoba follow.
6. **Upload Author (`Classic` vs `Modern`)**:
   - Buat/edit seri dengan `source_url` (mis. URL Wattpad) lalu upload cover: verifikasi badge `Wattpad` / `Referensi` muncul di `SeriesCard` dan tautan dapat dibuka dari `/series/[id]`.
   - Pada episode dari seri `classic`, upload multi-gambar di `/author/episodes/[id]/pages`: pastikan halaman tersimpan dan tampil di `ClassicCarouselReader` maupun studio classic tanpa duplikasi atau hilang urutan.

### Prioritas P2 (Responsivitas & Keamanan Dasar)
7. **Tampilan Responsif & State Kosong/Error**:
   - Cek viewport mobile (`375px`) dan desktop (`1280px+`) pada `/`, `/search`, `/series/[id]`, `/series/[id]/[episode]`, `/author-profile/[id]`, dan `/wallet`.
   - Pastikan tidak ada elemen terpotong horizontal atau teks yang tumpang tindih di `SeriesCard` maupun kontrol carousel.
8. **Audit Header & Keamanan**:
   - Cek response header halaman HTML (`/login`, `/register`, `/`) di browser DevTools: pastikan `Cross-Origin-Opener-Policy: same-origin-allow-popups`, `X-Frame-Options: DENY`, `X-Content-Type-Options: nosniff`, `Content-Security-Policy: frame-ancestors 'none'`, dan `Cache-Control: no-cache, must-revalidate`.
   - Pastikan token session tidak terbaca lewat `document.cookie` maupun Web Storage.

---

## 5. Hasil Verifikasi Lokal dan Snapshot Historis

### Hasil lokal terbaru: 19 November 2026

| Cakupan | Hasil teramati | Bukti lokal |
| --- | --- | --- |
| Go full suite | 986 test lulus, 33 package | `.tasks/go-20261119-final.log` |
| Web unit dan komponen | 277/277 lulus, 21 suite | `scratch/real-runtime-qc-20261119/web-unit-final.log` (UTF-16) |
| Web TypeScript, lint, production build | TypeScript lulus; ESLint 0 error/721 warning; build lulus, 31 halaman statis | `scratch/real-runtime-qc-20261119/{web-eslint-final.json,real-web-build.log}` |
| Flutter full suite dan analyzer | 306/306 lulus; No issues found | `.tasks/flutter-test-20261119-final.log`, `.tasks/flutter-analyze-20261119-final.log` |
| Android debug APK | Build lulus; APK lokal 192.777.829 byte | `.tasks/android-build-20261119-final.log`; `frontend/build/app/outputs/flutter-apk/app-debug.apk` |
| Web Admin | 6 unit test lulus; TypeScript lulus; lint 0 error/5 warning; build lulus, 15 halaman statis | `.tasks/admin-qc-20261119-report.md`, `.tasks/proof-registry-qc-20261119.md` |

Browser QC Chromium memakai API dan sesi mock pada desktop 1440 serta mobile 390 untuk external wrapper dan BGM Classic/Modern. Cakupan mencakup editor sumber, paywall/unlock, iframe atau fallback, Info Sumber/laporan, kontrol musik, dan qualified read. JSON dan screenshot: `scratch/external-web-qc-20261119/`; script: `scratch/external_web_qc_20261119.py`.

Web Admin diuji dengan mock pada 1440x1000 dan 1000x900 untuk antrean review, persetujuan duplikat yang disengaja, konflik revisi, alasan penolakan, pengaturan domain, dan detail laporan. Font Geist diverifikasi kembali pada kedua viewport. Dua regresi komponen Finance memastikan state gambar/error mengikuti ID order dan pointer bukti terbaru serta melepas object URL lama. Bukti: `scratch/external-admin-qc-20261119/` serta laporan Admin di tabel.

Real E2E lokal terisolasi menggunakan Go, PostgreSQL, Redis dan DevStorage **lulus**: 8 skenario HTTP utama dan 1 roundtrip Classic, ditambah browser HTTPS pada 1440x1000 dan 390x844 yang memakai API asli, tanpa page/console error. Audio upload dimainkan, PIN Modern membuka dokumen sampai home, serta gambar Classic 1080x1350 termuat dari storage. Skenario Free/Pro memastikan pembayaran pending tidak memberi Pro dan persetujuan bukti benar-benar membuka batas seri berikutnya tanpa menambah koin author. Bukti final: `scratch/real-runtime-qc-20261119/FINAL-SUMMARY.json`, laporan API/Classic/browser dan screenshot. Dua bug nyata, resolusi BGM dua kali serta GET yang mendahului hidrasi sesi, diperbaiki dan diuji ulang. Mock browser tetap diberi label terpisah; fixture khusus membuktikan storage SPA bekerja dan akses DOM parent ditolak. Situs contoh publik diuji sebagai placeholder/fallback yang tersedia, bukan sebagai replika Jeanverseis.

Empat container QC dan Next sementara sudah dihentikan. Data, storage dan container pengujian dipertahankan; database aktif, pembayaran dan layanan produksi tidak diubah. Roundtrip Classic nyata mencakup upload foto, belum seluruh skin atau engine capture.

Klaim paritas penuh tetap dibatasi oleh fitur berstatus Limited pada matriks, anti-spoiler per cabang/adegan yang belum server-side, progres dua perangkat pada revisi sama yang masih last-write-wins, serta belum adanya pengujian perangkat fisik/Safari. Build APK bukan pengganti uji perangkat.

### Snapshot historis Google Auth dan produksi: 16 November 2026

Angka berikut dipertahankan sebagai riwayat patch Google Sign-In/Sign-Up + COOP tanggal 16 November, bukan hasil suite terakhir pada 19 November:

- **Unit & Regression Test Suite (`web_app/`)**:
  ```powershell
  cd web_app; node --experimental-strip-types --test lib/*.test.ts lib/*.test.cjs components/reader/modern-phone-player.test.cjs
  ```
  Hasil teramati: **`189` tests passed, `0` failed, `0` skipped (`21` suites)**, mencakup antara lain [google-sign-in.test.ts](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/lib/google-sign-in.test.ts), [password-reset.test.ts](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/lib/password-reset.test.ts), [reader-bugs.test.ts](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/lib/reader-bugs.test.ts), [security-cache.test.ts](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/lib/security-cache.test.ts), [notification-target.test.ts](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/lib/notification-target.test.ts), [qc-pages.test.cjs](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/lib/qc-pages.test.cjs), [payment-flow.test.ts](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/lib/payment-flow.test.ts), dan [classic-fase5.test.ts](file:///c:/Users/zoan/Documents/development/test/altverse/web_app/lib/classic-fase5.test.ts).
- **Typecheck (`web_app/`)**:
  ```powershell
  cd web_app; npx tsc --noEmit
  ```
  Hasil teramati: **exit code `0`** (tanpa error TypeScript).
- **ESLint (`web_app/`)**:
  ```powershell
  cd web_app; npx eslint next.config.ts app/api/auth/login/route.ts components/shared/google-sign-in-button.tsx app/login/page.tsx app/register/page.tsx lib/google-sign-in.test.ts
  ```
  Hasil teramati: **`0` error** (`59` warning `@typescript-eslint/no-explicit-any` bawaan harness/file uji).
- **Production Next.js Build Lokal (`web_app/`)**:
  ```powershell
  cd web_app; npm run build
  ```
  Hasil teramati: **`Next.js 16.2.9 (Turbopack)` selesai tanpa error (`Compiled successfully in 5.0s`, `31/31` static pages)**, exit code `0`.
- **Smoke Test Produksi Langsung (`2026-11-16`, `server-kimm` tag `2026.11.16.1`, sebelum deploy patch Google Sign-In/COOP lokal)**:
  - `GET https://api.altverse.web.id/health`: HTTP `200` (`{"status":"ok"}`).
  - `GET https://altverse.web.id/`, `/series/31`, `/read/31/32`: HTTP `200`, `has_austories=False`.
  - `GET https://altverse.web.id/api/proxy/reader/fyp`: HTTP `200` (`15389` bytes).
  - `GET https://api.altverse.web.id/api/v1/reader/series/31/episodes/2` dan `.../series/3/episodes/1`: HTTP `200`, halaman episode (`image_path`) termuat identik baik via CDN `img.altverse.web.id` maupun BFF `/api/images/...` (`image/jpeg` dan `image/png` HTTP `200`), sedangkan objek tidak ada membalas HTTP `404` (`text/plain`).
  - `GET https://api.altverse.web.id/api/v1/auth/google/config`: HTTP `200` (`enabled: true`, `web_enabled: true`, `client_id` dan `android_client_id` terisi; `oauth_enabled: false` sesuai desain alur `id_token`).
  - `POST https://api.altverse.web.id/api/v1/auth/google` dengan JWT dummy ditolak HTTP `401` (`Token Google tidak valid.`), dan `POST https://api.altverse.web.id/api/v1/webhooks/midtrans` dengan tanda tangan tidak valid ditolak HTTP `401`.
