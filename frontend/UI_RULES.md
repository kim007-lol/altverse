# AU Reader - Frontend UI Rules

Aturan wajib untuk semua perubahan UI di `frontend/`. Berlaku untuk developer maupun AI agent.

## 1. Dilarang memakai emoji

- Jangan pernah menulis emoji atau simbol dekoratif bergaya emoji di kode UI (string, label, tag, snackbar, komentar yang tampil ke user).
  Contoh terlarang: kilat, bintang, api, centang, bintang berkilau.
- Gunakan ikon bawaan Flutter: `Icon(Icons.bolt_rounded)`, `Icon(Icons.star_rounded)`, dan seterusnya.
- Untuk komponen yang butuh ikon di samping teks, pakai parameter ikon yang sudah ada:
  - `PopTag(label: 'FEATURED', icon: Icons.star_rounded)`
  - `PopButton(text: 'Login', icon: Icons.bolt_rounded)`
  - `ComicAuthBanner(speechText: '...', speechIcon: Icons.bolt_rounded)`
- Penanda wajib pada form memakai `Icon(Icons.star_rounded, size: 12)`, bukan karakter bintang.
- Penegakan otomatis: `frontend/test/ui_qa_test.dart` memindai seluruh `lib/` dan gagal jika menemukan emoji.
  Jalankan `flutter test test/ui_qa_test.dart` sebelum commit.

## 2. Semua warna, bentuk, dan font datang dari token

- Ambil `final tokens = AppTheme.tokensOf(context);`. Jangan hardcode warna atau shadow di layar.
- Preset desain: `popPanel` (default saat install pertama), `inkPaper`, `midnightInk`. Setiap komponen baru harus tetap
  terlihat benar di ketiganya (tanpa hard shadow, border 1px, font serif atau grotesque ikut berganti).
- Gunakan `AppTheme.fontDisplay(context, ...)` untuk judul dan `AppTheme.fontBody(context, ...)` untuk isi.
- Font hanya yang dibundel di `assets/fonts/` (PlusJakartaSans, BricolageGrotesque, Fraunces, SpaceGrotesk).
  Jangan menambah `google_fonts` atau font yang diambil lewat jaringan: aplikasi harus tetap benar saat offline.
- Bobot font harus ada di bundel. BricolageGrotesque hanya 700 dan 800, jadi jangan pakai `FontWeight.w900`.

## 3. Komponen dasar

| Komponen | Lokasi | Fungsi |
|---|---|---|
| `PopPanel` | `core/widgets/pop_panel.dart` | Kartu dengan border dan shadow mengikuti token |
| `PopButton` | `core/widgets/pop_panel.dart` | Tombol taktil, bergeser masuk ke shadow saat ditekan |
| `PopTag` | `core/widgets/pop_panel.dart` | Label kecil huruf kapital, opsional ikon |
| `PopSectionTitle` | `core/widgets/pop_panel.dart` | Judul section dengan kotak ikon aksen |
| `ComicAuthBanner` | `features/auth/widgets/auth_banner.dart` | Banner ilustrasi di atas Login dan Register |

## 4. Aturan alur navigasi (go_router)

- Halaman yang dibuka dengan `context.go(...)` tidak punya stack. Tombol back wajib memakai
  `context.canPop() ? context.pop() : context.go('/login')`.
- Setiap layar auth harus punya jalan keluar ke layar lawannya (Login ke Register, Register ke Login, Onboarding ke keduanya).
- String yang dicari `google_auth_flow_test.dart` tidak boleh diubah: `'Login'`, `'Register'`, `"Don't have an account? "`,
  `'Confirm Password'`, dan `OutlinedButton` pada `GoogleAuthSection`.

## 5. Checklist sebelum selesai

1. `flutter analyze --no-pub` tanpa issue.
2. `flutter test` semua lulus (termasuk `ui_qa_test.dart`).
3. Pindai manual: tidak ada emoji, tidak ada warna hardcode baru, tidak ada font di luar bundel.
4. Cek ketiga preset tema dan mode terang serta gelap.

