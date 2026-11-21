# Perbaikan keterbacaan dan layout Studio AU

Tanggal: 21 November 2026, WIB. Commit source: `716e363`.

Screenshot owner menunjukkan Classic Studio Flutter berlatar gelap dengan
kolom krem dan teks putih. Studio menetapkan warna Scaffold sendiri tetapi
mewarisi tema kontrol terang aplikasi. AppBar juga mewarisi tipografi gelap,
sementara terlalu banyak tombol menghabiskan ruang judul di HP.

## Perbaikan yang sudah diverifikasi

| Area | Penyebab dan hasil perbaikan |
| --- | --- |
| Classic Flutter | Tema editor gelap diterapkan pada batas widget, termasuk dialog. Label dan nilai kolom memiliki latar yang sesuai; tombol Simpan/Publish terlihat pada baris sendiri di layar sempit. Alat lainnya tersedia pada Menu Lanjutan. |
| Classic Playground | Masalah tema yang sama diperbaiki memakai tema editor bersama. Dropdown skin/rasio mendapat batas lebar dan judul/action menyesuaikan HP. |
| Modern Flutter | Judul AppBar sebelumnya bisa mendapat lebar nol. Aksi simpan ringkas, status draf saat keyboard terbuka, dan preview test rig kini menyesuaikan layar serta pembesaran teks. |
| Classic Web | Judul panjang tanpa spasi melebarkan halaman. Judul kini membungkus dan tombol kembali mempertahankan ruangnya. |
| Modern Web | Judul panjang melebarkan halaman; teks putih pada aksen tema gelap memberi kontras 3,42:1. Judul kini membungkus dan warna teks tombol dipilih berdasarkan luminansi aksen. |

Tema editor Classic terpisah dari tema slide. Perubahan tidak mengubah warna
gambar hasil render atau dokumen AU, endpoint, biaya, maupun aturan Free/Pro.
Perubahan pada player Modern dibatasi pada mode test rig editor.

## Bukti pengujian

- Flutter: **567/567 tes lulus**, full suite dengan `--concurrency=2`.
  Analyzer seluruh frontend: **No issues found**.
- Pengujian awal full suite paralel sempat gagal pada dua tes socket lokal
  lama karena HTTP timer masih berjalan ketika teardown. Keduanya lulus pada
  rerun terpisah 31/31; full suite berikutnya juga lulus tanpa perubahan
  timeout aplikasi atau pengurangan assertion.
- Classic screen baru: delapan kasus 320/390px, tema terang/gelap, font asli,
  kontras nilai/label minimal 4,5:1, tombol terlihat dan menu dapat diakses.
- Playground: regresi tema/layout dan sinkronisasi 5/5 lulus.
- Modern: dua regresi tema/layar 320px, teks 2x, keyboard, simpan draf dan
  preview; gabungan lima suite terkait 37/37 lulus.
- Web: **322 tes lulus**; lint berkas TSX yang berubah memberi nol error dan
  26 warning lama. Build Docker produksi beserta pemeriksaan TypeScript lulus.
- Chromium production build: **14 kombinasi viewport/tema/zoom**, 35 state
  halaman. Ukuran 320, 390, 1024, 1440px; tema terang/gelap dan zoom 125%.
  Sebelum fix ada 29 state horizontal overflow dan 41 pengukuran tombol
  di bawah kontras 4,5:1. Sesudah fix keduanya nol, tanpa page error.

Browser memakai respons API fixture lokal. Data episode tidak ditulis ke
server produksi. Pemeriksaan membuktikan state yang tercantum, bukan seluruh
tool, modal, skin, jenis scene, atau setiap perangkat fisik.

Tes browser dapat diulang pada build Web lokal dengan Python Playwright dan
Chromium terpasang:

```text
python tests/studio_ui_browser.py http://127.0.0.1:3001
```

Tes memblokir jaringan di luar origin lokal, menolak target nonlokal, dan
memastikan tidak ada request mutasi. Bukti detail dan screenshot lokal:
`scratch/studio-ui-20261121/browser-baseline.json` serta
`scratch/studio-ui-20261121/browser-fixed.json`.

## APK pengganti

[APK 1.0.1 build 2](../scratch/studio-ui-20261121/altverse-1.0.1-studio-ui.apk)
sudah dibangun sebagai release dan lolos verifikasi tanda tangan v2. Package
`com.altverse.app`, minimum API 24, target API 36. Sertifikat sama dengan
APK sebelumnya, sehingga fingerprint OAuth Android tidak berubah.

- Ukuran: 73.849.083 byte.
- SHA-256: `d3071c12b19df713a9cd609294f9e1d578d28ab66177a918c6dfa41782062845`.
- Metadata: `scratch/studio-ui-20261121/apk-release.json`.
- APK dibuat dari working tree yang mempertahankan patch Settings lama di
  luar commit audit. Tidak diklaim sebagai build checkout sepenuhnya bersih.

Perbaikan Flutter masuk melalui pemasangan APK baru; deploy Web tidak
memperbarui APK lama. APK belum diuji pada HP fisik dalam audit ini.

## Status rilis Web

Web sudah dipasang pada **21 November 2026 pukul 11.29.23 WIB** dengan image
`altverse-web:2026.11.21.1`, dari arsip commit `716e363`. Checksum arsip
diverifikasi sebelum image dimuat; label revision image juga diperiksa.
Image yang sama sudah melewati 14 kasus browser produksi lokal sebelum deploy.

| Pemeriksaan sesudah deploy | Hasil yang diamati |
| --- | --- |
| Container | Web berjalan pada image baru; tidak ada restart. API, Admin, Redis, dan tunnel mempertahankan ID container sebelumnya. API dan Redis sehat. |
| Publik | `/login`, `/classic-playground`, `/author/episodes/1/classic-studio`, dan `/author/episodes/1/modern-studio` mengembalikan HTTP 200 HTML. Sampel aset JavaScript yang dirujuk setiap halaman juga HTTP 200. |
| API | `/health` HTTP 200; kedua endpoint author Studio mengembalikan HTTP 401 tanpa sesi. |
| Google config | API langsung dan BFF HTTP 200, `enabled=true`, `web_enabled=true`; BFF tetap `no-store, private`. Ini tidak menguji login Google interaktif. |
| Log Web | Pemeriksaan pukul 11.31.30 WIB tidak menemukan pola `Error:`, `FATAL`, `UnhandledPromiseRejection`, atau `uncaught` sejak deploy. |

Pemeriksaan publik memakai GET tanpa sesi dan membuktikan ketersediaan rute,
aset, serta pembatasan akses. Interaksi editor diuji melalui fixture browser
lokal pada image produksi yang sama. Tidak ada episode produksi yang diubah
untuk audit UI ini. Bukti lokal: `scratch/studio-ui-20261121/public-smoke.json`
dan `scratch/studio-ui-20261121/web-deploy-result.json`.

Backup konfigurasi dan bukti server berada di
`/opt/altverse/releases/2026.11.21.1/`. Script deploy memulihkan konfigurasi
lama dan membuat ulang Web jika pemeriksaan kesiapan gagal. Pemulihan manual
ke konfigurasi sebelum rilis, bila diperlukan:

```sh
cd /opt/altverse
cp releases/2026.11.21.1/env.before .env
chmod 600 .env
docker compose -p altverse --env-file .env -f docker-compose.yml -f docker-compose.firebase.yml up -d --no-build --no-deps web
```

Periksa ulang halaman publik setelah pemulihan. Backup `.env` tetap di
server dengan izin terbatas dan tidak dimasukkan ke Git.
