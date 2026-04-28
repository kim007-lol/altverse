# Audit & Perbaikan Author Profile & Author Builder (AU Modern & AU Classic)

Dokumen ini mencatat seluruh temuan bug nyata hasil penelusuran kode lintas stack (**Backend Go**, **Web Next.js**, dan **Mobile Flutter**) pada alur **Profil Author**, **Author Dashboard / Studio Hub**, **AU Modern Studio**, dan **AU Classic Studio**, beserta status perbaikan dan peningkatan UI/UX Studio.

---

## Ringkasan 12 Bug Terkonfirmasi (12/12 Fixed)

| ID | Area | Platform | Severity | Ringkasan Bug | Status |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **AUTH-01** | UI Global & Author | Web | **Kritis** | Class `.pop-btn-outline` dipakai di 15+ tombol Author/Reader tapi tidak didefinisikan di `globals.css` (tombol jadi transparan tak berbentuk) | **Fixed** |
| **AUTH-02** | Author Profile Edit | Web | **Kritis** | Mode Author di `profile/page.tsx` memuat bio dari `user.bio` (bio Reader) bukan `user.author_bio`, padahal menyimpan ke `author_bio` | **Fixed** |
| **AUTH-03** | Public Author Profile | Web | **Tinggi** | `/author-profile/[id]` tidak pakai `forceRefresh: true`, `<img>` banner/avatar tanpa fallback `onError`, dan tidak ada tombol pintas Edit Profil untuk pemilik | **Fixed** |
| **AUTH-04** | Dashboard & Builder Hub | Web | **Tinggi** | `dashboard/page.tsx` kirim file banner 2x (`banner` + `file` -> upload 2x size) & `builder/page.tsx` fetch episode tanpa `per_page: 100` dan tanpa `forceRefresh: true` | **Fixed** |
| **AUTH-05** | AU Builder Hub | Mobile | **Tinggi** | `au_builder_placeholder_screen.dart` fetch `authorSeries` tanpa `forceRefresh: true` (series baru tidak muncul saat kembali) & tap series memaksa `autoCreateNextEpisode: true` | **Fixed** |
| **MSTD-01** | AU Modern Builder Hub | Web | **Kritis** | Episode bertipe `external_link` tetap menampilkan tombol "Open Modern Studio" di `builder/page.tsx` yang langsung error di backend | **Fixed** |
| **MSTD-02** | AU Modern Studio | Web | **Tinggi** | Tombol Back di `modern-studio.tsx` mengarah ke `/author/series/0/episodes` (404) jika `seriesId === 0` | **Fixed** |
| **MSTD-03** | AU Modern Studio | Web + Mobile | **Sedang** | Pesan status, dialog clone, dan pesan publish di `modern-studio.tsx` dan `modern_studio_screen.dart` masih hardcoded Bahasa Indonesia | **Fixed** |
| **MSTD-04** | AU Modern Studio | Mobile | **Sedang** | Setelah `_publish()` / `_clone()` berhasil di `modern_studio_screen.dart`, cache daftar episode tidak di-invalidate sehingga status episode di layar sebelumnya bisa basi | **Fixed** |
| **CSTD-01** | AU Classic Studio | Web | **Tinggi** | `ClassicStudioWorkspace.tsx` memuat `author/episodes/:id` dan `author/series/:id` tanpa `forceRefresh: true` | **Fixed** |
| **CSTD-02** | AU Classic Studio | Web + Mobile | **Tinggi** | Tombol Publish di `ClassicStudioWorkspace.tsx` dan `classic_studio_screen.dart` tidak memiliki guard double-click pada tahap publish, tanpa cek 0 slide, dan toast/snackbar hardcoded ID | **Fixed** |
| **CSTD-03** | Quick Page Editor | Web | **Sedang** | `author/episodes/[id]/pages/page.tsx` tidak meng-invalidate cache daftar episode setelah upload/reorder/delete halaman sehingga `pages_count` basi | **Fixed** |

---

## Ringkasan Perbaikan & Peningkatan UI/UX Studio

### A. Author Profile & Author Hub
1. **`AUTH-01` (Web `globals.css`)**: Definisi resmi `.pop-btn-outline` (base, `:hover`, `:active`, `:disabled`) sesuai design token editorial.
2. **`AUTH-02` (Web `profile/page.tsx`)**: Mode Author kini memuat dan menyegarkan bio dari `author_bio` dan meng-invalidate cache profil publik/reader setelah disimpan.
3. **`AUTH-03` (Web `author-profile/[id]/page.tsx`)**: Fetch `forceRefresh: true`, fallback `onError` untuk banner & avatar, serta tombol pintas **Edit Profile / Dashboard / Followers** untuk pemilik profil.
4. **`AUTH-04` (Web `author/dashboard/page.tsx` & `author/builder/page.tsx`)**: Hapus duplikat field `file` pada upload banner, invalidate cache profil author, dan gunakan `per_page: 100` + `forceRefresh: true`.
5. **`AUTH-05` (Mobile `au_builder_placeholder_screen.dart`)**: Fetch `forceRefresh: true`, tambah `RefreshIndicator`, tap kartu series membuka `EpisodeManagementScreen(autoCreateNextEpisode: false)` dengan tombol pintas `+ Ep N` terpisah.

### B. AU Modern & AU Classic Studio Fixes
6. **`MSTD-01` (Web `author/builder/page.tsx`)**: Episode `external_link` kini menampilkan tombol **Edit External Link** yang mengarah ke manajemen episode, bukan Modern Studio.
7. **`MSTD-02` (Web `modern-studio.tsx`)**: Fallback rute Back ke `/author/series` jika `seriesId === 0`.
8. **`MSTD-03` & `MSTD-04` (Web `modern-studio.tsx` & Mobile `modern_studio_screen.dart`)**: Pesan publish/clone/status bilingual (`tr(en, id)` / `AppStrings.current.tr`), guard double-click publish, dan invalidasi cache daftar episode (`invalidateApiCache` / `ApiService.invalidateCacheFor`).
9. **`CSTD-01`, `CSTD-02`, `CSTD-03` (Web `ClassicStudioWorkspace.tsx`, `pages/page.tsx` & Mobile `classic_studio_screen.dart`)**: Fetch `forceRefresh: true`, guard double-click + guard 0 slide saat publish, toast/snackbar bilingual, dan invalidasi cache episode setelah upload/reorder/delete/publish.

### C. Upgrade UI/UX AU Builder & Studio (Real App Icons & Visual Polish)
- **Web AU Builder Hub (`web_app/app/author/builder/page.tsx`)**: Hero Workspace dengan cluster ikon aplikasi asli (`AppIcon`: WhatsApp, Instagram, X, Messages, Notes, Photos, Phone, Music), 3 kartu Studio Mode yang terstruktur dengan ikon app langsung, serta kartu episode lengkap dengan status pill & harga koin.
- **Web AU Modern Studio (`web_app/components/studio/modern/modern-studio.tsx`)**: Mini strip ikon aplikasi asli di header studio.
- **Mobile AU Builder Hub (`frontend/lib/features/author/screens/au_builder_placeholder_screen.dart`)**: Hero Creator Workspace dengan bar `IosRealAppIcon` asli (Liquid Glass iOS 26), 2 kartu format showcase (AU Classic vs AU Modern), kartu series berikon app + tombol pintas `+ Ep`.
- **Mobile AU Modern & Classic Studio (`modern_studio_screen.dart`, `classic_studio_screen.dart`)**: Ikon `IosRealAppIcon` asli pada setiap baris aplikasi di tab `Aplikasi HP`, dock preview strip, kartu ringkasan `Terbitkan`, serta aksen ikon app di AppBar mode lebar (tetap 100% aman di layar sempit 320px).
