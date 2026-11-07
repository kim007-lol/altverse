# Pop Panel sebagai Tema Default + Sapu Seluruh Layar Reader

Tanggal: 2026-11-03
Status: Disetujui (menunggu review spec)

## Konteks

First download saat ini berakhir di Midnight Ink gelap dengan aksen ungu
`#C084FC` (`AuthProvider._primaryColor`, `_themeMode`, `_designPreset`).
Pop Panel sudah ada sebagai preset ketiga, tetapi belum menjadi default dan
belum merata di seluruh layar reader. Banyak layar masih memakai warna
hardcoded / konstanta tema lama (mis. `Colors.purple`, `Colors.grey`,
`AppTheme.textSecondary`), terutama `reader_guide_screen` (95 referensi),
`author_profile_screen` (79), `series_detail_screen` (62), `search_screen`
(55), dan `reader_profile_screen` (44).

## Tujuan

1. Instalasi baru langsung menampilkan Pop Panel terang dengan aksen coral
   dari splash sampai beranda — tanpa ungu.
2. Preferensi tema pengguna lama tidak berubah.
3. Seluruh layar reader-facing memakai bahasa visual Pop Panel secara
   konsisten, tanpa warna hardcoded yang bertentangan.
4. Dua tema lain (Ink & Paper, Midnight Ink) tetap tersedia dan tetap berfungsi.

## Non-tujuan

- Tidak ada perubahan backend / schema / migration.
- Tidak ada deploy dan tidak ada commit tanpa permintaan eksplisit.
- Tidak menambah carousel onboarding baru.
- Tidak mengubah copy, alur validasi, atau logika bisnis.

## Keputusan

### 1. Default dan migrasi

- `AuthProvider`:
  - `_primaryColor = Color(0xFFFF5A3C)` (signature Pop Panel terang).
  - `_themeMode = ThemeMode.light`.
  - `_designPreset = AppThemePreset.popPanel`.
- `AppThemePreset.fromStorage` fallback → `popPanel`.
- `AppTheme.tokensOf` fallback → `popPanel`.
- `AppTheme._defaultPrimary` → `#FF5A3C`.
- `AppTheme.lightTheme/darkTheme/buildLightTheme/buildDarkTheme` tidak dipakai
  di produksi maupun test (hanya definisi). Dibiarkan apa adanya; tidak
  termasuk pekerjaan ini.
- Guard first run memakai flag eksplisit, bukan sekadar keberadaan key:
  - Key baru `theme_customized=true` di SharedPreferences, disimpan HANYA
    saat pengguna sendiri mengganti preset, mode, atau aksen
    (`applyDesignPreset`, toggle mode, `updateThemeColor`).
  - `_applyServerTheme` hanya menimpa brightness/aksen dari server bila
    `theme_customized` bernilai true.
  - Migrasi pengguna lama: bila salah satu key lama
    (`theme_preference`, `theme_color`, `design_preset`) sudah ada tetapi
    `theme_customized` belum ada, anggap true agar sinkronisasi mereka tetap
    berjalan seperti sekarang.
  - Instalasi baru tetap Pop Panel terang di setiap launch sampai pengguna
    memilih tema sendiri; auto-save preferensi default tidak membuka pintu
    bagi `theme_preference=dark` bawaan server.
- Pengguna lama: key lokal dan `design_preset` mereka tidak disentuh.
- Pemilih tema (3 preset + mode + aksen) tetap utuh. `theme_color_screen`
  memakai aksen aktif, bukan default ungu.

### 2. Primitif Pop Panel

File baru: `frontend/lib/core/widgets/pop_panel.dart`.

- `PopPanel`: surface, border 2px, radius token, hard shadow offset (4,4)
  saat `tokens.hardShadow` aktif; jatuh ke border lembut tanpa shadow pada
  preset lain.
- `PopSectionTitle`: ikon dalam kotak aksen + judul display bold.
- `PopTag`: label uppercase pill ber-border untuk status/tahap.
- Helper dekorasi untuk `Container` yang sudah ada, agar migrasi bertahap.

Token semantik baru di `AppThemeTokens`: `success`, `warning`, dan `overlay`
(scrim gambar). Nilai disesuaikan per preset; `overlay` konstan.
Semua layar reader memakai token ini, bukan `Colors.*` mentah.

### 3. Alur masuk (splash → login → register → pilih role)

- Splash: latar krem tema, ikon buku di dalam panel kuning ber-border,
  wordmark Bricolage.
- Login: form dalam panel Pop, label/teks memakai token (hapus
  `AppTheme.textSecondary` statis), CTA coral dengan hard shadow, tombol
  Google tetap OutlinedButton dengan logo.
- Register: indikator dua langkah bergaya tag komik; kartu pilihan role
  memakai `PopPanel` dengan state terpilih border aksen + shadow; field dan
  validasi tidak berubah.
- Pilih role: dua kartu panel besar; state terpilih jelas; warna abu/amber
  hardcoded diganti token.

### 4. Sapu seluruh layar reader

Daftar layar: auth (splash, login, register, role choice), home, search,
library, reader profile, author profile, series detail, reading, collections,
following, activity, my comments, missions, badges, wallet (reader &
gamification), daily reward, leaderboard, tier benefit, gamification dashboard,
reader guide, ranking info, notifikasi reader, design theme, theme color.

Aturan:
- Warna hanya dari `AppThemeTokens` / `ColorScheme` / token semantik baru.
- `Colors.purple`, `Colors.grey` untuk teks, dan konstanta legacy
  `AppTheme.textSecondary` dkk. dihapus dari layar reader.
- Pengecualian: `Colors.transparent`, scrim gambar lewat token `overlay`,
  dan warna status (error/success/warning) lewat token.
- Layar traffic tinggi (home, series detail, library, profil, auth) memakai
  `PopPanel`/`PopSectionTitle`; layar lain minimal tokenization + header/kartu
  utama.
- Reading screen tetap imersif; chrome memakai token.

### 5. Konsolidasi Tema & Warna

Saat ini tema tersebar di beberapa tempat: di Settings ada tiga baris
("Tema Tampilan", "Dark Mode", "Accent Color"), dan di Profil ada shortcut
"Tema Warna" yang membuka layar terpisah. Semua digabung menjadi SATU layar
dan SATU istilah: **Tema & Warna**.

- `DesignThemeScreen` menjadi satu-satunya layar tema, berisi berurutan:
  kartu preset (Ink & Paper / Midnight Ink / Pop Panel), pemilih mode
  Terang/Gelap, lalu grid aksen (swatch preset + warna kustom) yang sebelumnya
  ada di `ThemeColorScreen`.
- `ThemeColorScreen` tidak lagi dipakai sebagai layar terpisah; kontennya
  dipindah/di-inline lalu file serta rutenya dihapus bila tidak ada pemakai
  lain.
- Settings: satu baris "Tema & Warna" (ikon palet, subtitle
  `Pop Panel • Terang • #FF5A3C`) membuka layar tersebut. Baris "Dark Mode"
  dan "Accent Color" dihapus dari Settings.
- Profil reader: shortcut "Tema Warna" diganti "Tema & Warna" dan membuka
  layar yang sama, sehingga pengguna tidak perlu masuk ke Settings untuk
  mengganti tema/warna. Entri duplikat di profil author diarahkan ke layar
  yang sama agar tidak ada dua layar berbeda.
- Tidak ada perubahan perilaku penyimpanan: setiap perubahan tetap memanggil
  `applyDesignPreset` / `toggleThemeMode` / `updateThemeColor` yang sudah ada.

### 6. Tombol kembali pada layar yang di-push

Audit navigasi menemukan dua layar reader yang dibuka lewat `Navigator.push`
tetapi tidak punya affordance kembali sama sekali:

- `ActivityScreen` (dari ikon lonceng di Home): tambah `IconButton`
  kembali di header, hanya tampil saat `Navigator.canPop(context)`.
- `SearchScreen` (dari search bar di Home, sekaligus tab Discover): tambah
  tombol kembali kondisional yang sama di header. Sebagai tab tombol tidak
  muncul; saat di-push tombol muncul dan memanggil `Navigator.maybePop`.

Aturan umum: layar tab/root (home, library, leaderboard, profil, onboarding,
auth) tidak perlu tombol kembali; layar yang di-push wajib punya affordance
kembali (AppBar otomatis atau tombol eksplisit). Redesain Pop Panel pada
sapu layar reader mempertahankan affordance ini. `FollowingScreen` adalah
dead code (tidak dipakai di navigasi mana pun) sehingga tidak disentuh;
`CreateSeriesScreen` sudah punya tombol kembali sendiri.

### 7. Aturan ikon: Material Icons, tanpa emoji

Aturan keras produk: tidak ada emoji di permukaan apa pun — UI Flutter,
admin web, template broadcast/notifikasi, judul yang dibuat backend, bahkan
debug log dan komentar kode. Ikon dirender dengan Material Icons (Flutter)
atau lucide-react (admin web), berwarna sesuai makna.

Katalog visual baru `frontend/lib/core/theme/badge_visuals.dart`:

- `BadgeVisual(IconData icon, Color color)`.
- Badge seed dipetakan lewat slug stabil: `first-fan`, `popular-author`,
  `rising-star`, `first-read`, `avid-reader`, `bookworm`, `patron`,
  `big-spender`, `social-butterfly`. Masing-masing punya ikon dan warna
  berbeda.
- Badge di luar seed dipetakan lewat kata kunci nama/slug (follower,
  comment, streak, support/tip, read/chapter, bookmark, author, star) agar
  tetap semantik.
- Badge yang benar-benar tidak dikenal memilih satu dari lima varian
  deterministik berbasis hash slug/nama — dua badge berbeda tidak pernah
  tampil identik.
- `xpSourceVisual(source)` memetakan `login`, `read_episode`, `comment`,
  `follow`, `bookmark`, `like_episode` ke ikon+warna; dipakai dashboard
  gamifikasi karena backend tidak lagi mengirim emoji.
- `tierVisual(tier)` memetakan popular/diamond/gold/silver/bronze ke
  `workspace_premium`, `diamond`, dan `emoji_events` dengan warna logam.

Backend: seluruh nilai `DailySource.Icon` dikosongkan (""); klien menentukan
visual dari `source`. Emoji di judul notifikasi, service gamifikasi, log
WebSocket, dan komentar kode dihapus. Admin web: judul template broadcast
tanpa emoji; brand sidebar/login memakai ikon `BookOpen`.

Tombol aksi profil reader: `Padding` horizontal 24, dua tombol `Expanded`
dengan jarak 12 dan padding vertikal 14, sehingga tidak lagi menyentuh tepi
layar dan lebarnya seimbang.

### 8. Tombol kembali wajib sejak layar masih memuat

Perluas aturan di bagian 6 sampai ke cabang loading. Aturan keras: setiap
layar yang dibuka lewat `push` (detail seri, profil author, pembaca/komik,
badge, wallet, dsb.) WAJIB menampilkan tombol kembali, termasuk selama
kontennya masih dimuat. Layar root/tab (home, search, leaderboard, library,
profile, splash, login, register, onboarding, dashboard author) sengaja tidak
menampilkan tombol kembali.

- Primitif baru `frontend/lib/core/widgets/loading_screen.dart`:
  `LoadingScreen(color:, backgroundColor:)` merender indikator muat dan tombol
  `Icons.arrow_back_rounded` (tooltip `'Kembali'`) HANYA bila
  `Navigator.canPop(context)` benar, sehingga aman dipakai di tab maupun layar
  yang di-push.
- Lima cabang loading lama yang berupa
  `Scaffold(body: Center(child: CircularProgressIndicator()))` polos sudah
  dialihkan ke primitif ini: `badges_screen.dart`,
  `reader_profile_screen.dart`, `author_profile_screen.dart`,
  `series_detail_screen.dart`, dan `reading_screen.dart`.
- `SliverAppBar` yang berada di dalam `headerSliverBuilder` (bukan properti
  `appBar:` Scaffold) tetap memunculkan tombol kembali otomatis selama rute
  bisa di-pop — sudah diverifikasi lewat widget test, jadi layar seperti
  `AuthorProfileScreen` tidak perlu `appBar:` terpisah.
- Penjaga regresi `frontend/test/back_button_test.dart`: berisi widget test
  untuk `LoadingScreen` plus pemindai statis yang menandai cabang loading polos
  di seluruh `lib/`, sehingga pola lama tidak bisa muncul lagi tanpa membuat
  tes gagal.

## Alur data & error handling

Tidak ada perubahan data. Guard first-run hanya membaca flag lokal
SharedPreferences. Kegagalan server theme tetap non-fatal seperti sekarang.
Tidak ada request baru ke backend.

## Pengujian

Unit/widget test baru:
- Fresh install → preset Pop Panel, light, aksen coral.
- Preferensi tersimpan → tidak ditimpa default baru.
- Login pertama dengan server `theme_preference=dark` → tetap Pop Panel
  terang (guard `theme_customized=false`).
- Pengguna lama (key tema sudah ada, `theme_customized` belum ada) → dianggap
  true dan tema server tetap diterapkan.
- Setelah pengguna mengganti tema → `theme_customized=true` dan sinkronisasi
  server berjalan.
- Berganti preset tetap menyimpan dan mengubah brightness/aksen.
- Settings hanya punya satu entri "Tema & Warna"; layar itu memuat preset,
  mode, dan aksen sekaligus; tidak ada lagi alur terpisah ke ThemeColorScreen.
- Widget test navigasi: `ActivityScreen` dan `SearchScreen` yang di-push
  menampilkan tombol kembali; `SearchScreen` sebagai tab tidak menampilkannya.
- Audit tombol kembali lulus: setiap layar yang di-push punya affordance
  kembali di state loading, error maupun loaded, dan penjaga
  `test/back_button_test.dart` tetap hijau.
- Audit emoji: skrip pemindaian (rentang Unicode emoji) atas
  `frontend/lib/**/*.dart` dan `backend_golang/**/*.go` menghasilkan nol
  temuan; `web_admin` (tanpa node_modules/dist) juga nol.
- Katalog visual: badge seed yang berbeda menghasilkan ikon/warna berbeda;
  badge tak dikenal tetap deterministik dan tidak identik dengan badge lain.

Verifikasi:
- `flutter analyze` bersih; seluruh `flutter test` lulus.
- Emulator: hapus data aplikasi → screenshot splash, login, register 2
  langkah, pilih role, home; lalu setiap layar reader di atas di bawah Pop
  Panel; cek kontras, status bar, overflow.
- Emulator: buka Activity dari lonceng Home dan Discover dari search bar Home,
  tekan tombol kembali pada masing-masing, dan pastikan kembali ke Home.
- Cek dua preset lain tetap tampil benar.

## Kriteria penerimaan

- Instalasi baru tidak menampilkan ungu sama sekali.
- Pengguna lama dengan tema tersimpan tidak berubah.
- Tidak ada warna hardcoded terlarang tersisa di layar reader (kecuali
  pengecualian yang didokumentasikan).
- Tema, mode, dan warna hanya diatur dari satu layar "Tema & Warna" yang bisa
  dibuka dari Profil tanpa melewati Settings.
- Tidak ada emoji di UI, template notifikasi, maupun log/komentar; semua
  ikon memakai Material Icons / lucide dengan warna.
- Semua tes dan analyze lulus; tidak ada overflow/error runtime baru.

## Risiko

- Sinkronisasi tema lintas perangkat pada instalasi baru sengaja ditunda
  sampai pengguna punya preferensi lokal. Trade-off diterima.
- Sapuan layar luas; dikerjakan per kelompok layar dan diverifikasi dengan
  screenshot emulator untuk menekan regresi.
- Perubahan token dapat memengaruhi widget test lama; tes akan disesuaikan
  hanya bila ekspektasi lama memang bertentangan dengan default baru.
