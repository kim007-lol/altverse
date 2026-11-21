# Panduan audit QC Altverse per 21 November 2026

Panduan ini mencakup 20 commit dari `77ca294` sampai `f3d29ef` di branch `kim007-lol/feat/author-studio-cross-platform`. Perubahannya meliputi Author Studio dan Reader, pembayaran QRIS manual, pengelolaan seri, batas Author Free/Pro, AI Author Studio, routing provider di Admin, serta perbaikan akun, notifikasi, dan UI. Baseline sebelum batch adalah `3034454`.

## Mulai pengujian

| Panduan | Cakupan dan yang perlu dicatat saat QC |
| --- | --- |
| [Author Studio Classic, Modern, dan Reader](qc/AU_STUDIO_2026-11-21.md) | Cara menemukan Studio, editor dan preview, draft, publikasi, player, konten lama, serta tema terang/gelap dan layar sempit. |
| [QRIS manual, seri, dan Author Pro](qc/QRIS_SERI_DAN_AUTHOR_PRO_2026-11-21.md) | Pemilihan paket, modal pembayaran, kirim atau ganti bukti, WhatsApp, verifikasi, edit seri, kategori, dan batas paket. |
| [AI Author Studio dan AI Router](qc/AI_AUTHOR_DAN_ROUTER_2026-11-21.md) | Diskusi, memori seri, Blueprint, proposal, apply/undo, sumber foto/link, kuota, rotasi key, fallback, dan operasi Admin. |
| [Akun, push, dan stabilitas layar](qc/AKUN_NOTIFIKASI_DAN_LAYAR_2026-11-21.md) | Google Web/APK, Firebase, isolasi akun dan role, Profile, loading/retry, katalog gagal, dan cache Web. |

Siapkan satu Reader, satu Author Free, satu Author Pro, dan satu Admin uji. Pakai satu seri Classic dan satu seri Modern khusus QC. Untuk uji akses, siapkan reader yang memiliki dan tidak memiliki akses episode. Untuk QRIS, gangguan provider, dan skenario kegagalan yang mengubah data, gunakan staging atau fixture. Lakukan smoke publik dengan GET tanpa sesi. Untuk Android, catat versi APK, versi OS, tema, pembesaran teks, dan keadaan aplikasi ketika push diterima.

Jalankan satu alur lengkap per format dari Hub Author sampai Reader. Ulangi dari Web dan APK untuk memeriksa hasil simpan, publish, dan baca lintas klien. Lanjutkan dengan kasus batas Free/Pro, QRIS, kegagalan provider, login Google, dan push. Gunakan ID dari setiap panduan saat mencatat hasil.

| ID kasus | Lingkungan, versi, dan role | Hasil aktual | Bukti aman atau ID bug | Status |
| --- | --- | --- | --- | --- |
| Isi ID dari matriks | Isi build dan akun uji | Isi hasil yang diamati | Screenshot, response code/request ID, atau log tanpa credential | Lulus / Gagal / Terblokir / Belum diuji |

## Versi yang diuji dan status per lingkungan

| Komponen | Versi yang tercatat | Bukti dan batas |
| --- | --- | --- |
| Go produksi | `altverse-api:2026.11.20.2-ae688cb` | API sehat saat deploy dan saat pemeriksaan Web 21 November. Sender Firebase aktif dengan credential read-only. [Hasil deploy API dan Firebase](DEPLOY_FIREBASE_GOOGLE_2026-11-20.md) |
| Web produksi | `altverse-web:2026.11.21.1`, `716e363`, aktif sejak 11.29.23 WIB pada 21 November | Login, Playground, dan rute kedua Studio memberi HTTP 200. API Studio memberi 401 tanpa sesi. Interaksi Studio diuji dengan fixture pada image yang sama. [Audit UI dan rilis Web](STUDIO_UI_AUDIT_2026-11-21.md) |
| Admin produksi | `altverse-admin:2026.11.20.1` | Container yang sama teramati pada pemeriksaan terakhir. Pengelolaan provider dan impor tercatat pada audit sebelumnya. [E2E dan impor](LIVE_E2E_DAN_FIX_MOBILE_2026-11-20.md) |
| Android | APK release `1.0.1+2`, package `com.altverse.app`, minimum API 24 | Signature v2 diverifikasi. APK dibangun dari stage `716e363` dengan patch Settings lokal yang sudah ada. Pemeriksaan fisik menunggu perangkat. [APK lokal](../scratch/studio-ui-20261121/altverse-1.0.1-studio-ui.apk) |
| iOS | Source Flutter dan integrasi platform, minimum iOS 15 | Build dan penerimaan perangkat masih perlu dilakukan pada lingkungan Apple dengan konfigurasi Firebase dan APNs yang sesuai. [Handoff push](PUSH_NOTIFICATION_HANDOFF_2026-11-20.md) |
| Pool AI | Snapshot setelah impor pada 20 November | 5 provider, 16 key, 9 key aktif dari Token Harbor dan AnyModel, 7 dijeda. Status sehat, kuota, dan cooldown bisa berubah. Periksa Admin saat QC. [Bukti live](LIVE_E2E_DAN_FIX_MOBILE_2026-11-20.md) |

## Perubahan yang masuk ke batch ini

| Area | Hasil untuk pengguna | Sumber implementasi |
| --- | --- | --- |
| Classic Author | Pilihan Studio atau unggah slide, composer untuk cast dan panel, template seri, Playground, simpan dan publish, render-upload, serta ekspor. | `77ca294`, `b0a19cb`, `716e363` |
| Modern Author | Alur pengaturan cerita dan virtual phone, scene dan cabang, flow map, preview, draft, publikasi snapshot, serta opsi sumber eksternal dengan moderasi. | `77ca294`, `b0a19cb`, `716e363` |
| Reader dan discovery | Penentuan format episode, player Modern, carousel Classic, bookmark panel, progres, keamanan akses/PIN, musik episode, dan pembacaan tautan yang disetujui. | `77ca294`, `ae688cb` |
| Seri, QRIS, dan Pro | Edit judul, sampul, metadata, dan beberapa kategori. Checkout QRIS manual untuk koin dan Pro, pengiriman atau penggantian bukti, konfirmasi WhatsApp, serta batas fitur di klien dan server. | `77ca294`, `ae688cb` |
| AI penulisan | Memori per seri, diskusi, Blueprint, job persisten, proposal terstruktur, cek lalu apply atau undo, impor konteks foto/link, serta kuota. | `e09f25b`, `6f3c99a`, `127471e`, `b0a19cb`, `5809042` |
| Router dan Admin | Kelola provider dan key dari Admin, credential terenkripsi, perputaran dan fallback, batas pemakaian, serta indikator kesehatan pool. | `3000307`, `2f37fea`, `6b1af0d` |
| Akun, push, dan layar | Google runtime config, Firebase dan lifecycle sesi, profil XP, layout dan retry, pemisahan data per akun, serta header cache privat. | `5809042`, `ae688cb`, `cd19014` |
| Keterbacaan Studio | Tema kontrol Classic Flutter selaras dengan latar editor. Toolbar tetap dapat diakses pada layar kecil. Modern Flutter menjaga judul, aksi simpan, dan preview. Kedua Studio Web membungkus judul panjang dan tombol Modern menyesuaikan kontras aksen. | `716e363` |

Migrasi di batch ini bersifat additive. `000026` menambah snapshot Modern, `000027` menambah ID panel Classic dari klien, `000028` menambah template Classic per seri, `000029` menambah sumber eksternal episode, `000030` menambah penyimpanan AI Studio, dan `000031` menambah routing provider. Urutan dan prasyarat operasi ada pada [runbook DevOps](DEVOPS_AI_ROUTER_DEPLOY_2026-11-20.md) dan [aturan database](../DATABASE_GUARD.md).

## Bukti uji dan kriteria sign-off

| Bukti tercatat | Cara membacanya |
| --- | --- |
| Audit live 20 November, 57 dari 59 pemeriksaan inti lulus | Mencakup edit seri, save Studio, penguncian, alur AI, dan baca snapshot QC. Inline Modern ditolak compiler pada saat uji live. Digest menghasilkan ringkasan dengan aktor yang salah dan diperbaiki author QC. Prompt inline yang telah diperbaiki lulus uji provider nyata dengan compiler lokal. Pengujian ulang endpoint live sesudah rilis masih terbuka. [Laporan E2E](LIVE_E2E_DAN_FIX_MOBILE_2026-11-20.md) |
| Audit layar dan Studio akhir, 567 tes Flutter dan 322 tes Web lulus | Flutter analyzer bersih. Build Web produksi lulus. Chromium lulus di 14 kombinasi dan 35 state. Kontras di bawah 4,5:1 dan overflow yang ditemukan pada state yang diukur turun menjadi nol. [Bukti UI](STUDIO_UI_AUDIT_2026-11-21.md) |
| Google dan Firebase | Endpoint config aktif dan FCM `validate_only` lulus. Penyelesaian login Google melalui picker dan penerimaan push fisik masih terbuka. [Bukti deploy](DEPLOY_FIREBASE_GOOGLE_2026-11-20.md) |
| Kemampuan scene dan aplikasi Modern | Periksa status per scene dan aplikasi dalam matriks. Kasus `Limited` tetap memerlukan pencatatan batas saat sign-off. [Matriks Modern](research/2026-11-19-modern-capability-matrix.md) |

Jika ada kasus gagal atau terblokir, catat langkah reproduksi, versi, dan efek pada pengguna sebelum sign-off. Beri perhatian pada akses lintas akun, pembayaran ganda, data draft yang berubah setelah gagal validasi, konten terkunci yang terlihat sebelum syarat terpenuhi, dan aksi yang tidak terlihat pada layar kecil. Matriks di atas menjadi tempat mencatat hasil manual yang belum tercakup oleh bukti sebelumnya.

## Jejak commit untuk audit kode

| Commit | Perubahan |
| --- | --- |
| `77ca294` | Integrasi Studio Classic/Modern, Reader, seri, Free/Pro, QRIS manual, slot tautan eksternal, dan moderasi. |
| `96525d1` | Handoff Studio, riset dan matriks kemampuan, serta bukti QC awal. |
| `e09f25b` | Model, endpoint, job, memori, compiler, kuota, dan pengaturan AI. |
| `6f3c99a` | UI penulisan AI di Web dan Flutter. |
| `3a3d970` | Riset arsitektur AI, handoff, dan cara menjalankan. |
| `127471e` | Pemulihan request AI dan ketepatan konteks sumber. |
| `b0a19cb` | Pemulihan, review proposal, dan tampilan Studio di mobile. |
| `11fcf9a` | Bukti review alur, kode, dan UI AI Studio. |
| `3000307` | Routing provider dan key terenkripsi dari konfigurasi Admin. |
| `2f37fea` | Panel CRUD provider dan key dengan secret write-only. |
| `6710a08` | Handoff routing, kontrol keamanan, pemasangan, dan bukti. |
| `6b1af0d` | Format provider tambahan dan kesehatan routing yang terlihat di Admin. |
| `5ad9216` | Runbook rilis dan cara impor provider melalui paket terenkripsi. |
| `5809042` | Parsing Profile, Google mobile, Firebase push, prompt inline AI, serta cache privat proxy. |
| `ae688cb` | Ketahanan layar, state per akun dan role, preferensi, dan metadata Library. |
| `be61142` | Override Firebase, bukti pemeriksaan live, dan handoff mobile. |
| `cd19014` | Policy Next.js agar respons privat mempertahankan `no-store, private`. |
| `c6823a3` | Bukti rilis API/Web dan konfigurasi Google/Firebase. |
| `716e363` | Perbaikan tema, kontras, dan tata letak kedua Studio serta regresi browser dan widget. |
| `f3d29ef` | Bukti rilis Web `2026.11.21.1` dan artefak APK `1.0.1+2`. |

```sh
git log --reverse --oneline 3034454..f3d29ef
git diff --name-status 3034454..f3d29ef
git show --stat 716e363
```

Catatan pada dokumen bertanggal lebih awal tetap berfungsi sebagai bukti saat pengujian dilakukan. Gunakan tabel rilis di halaman ini dan rujukan buktinya untuk melihat stage akhir batch. [Indeks dokumentasi](README.md)
