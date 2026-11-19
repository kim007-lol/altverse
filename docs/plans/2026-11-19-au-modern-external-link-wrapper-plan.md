# AU Modern External Link Wrapper dan BGM Lintas Mode

Tanggal: 19 November 2026, WIB. Status: implementasi lokal dan QC akhir; hasil terukur ada pada [handoff](../AU_STUDIO_HANDOFF_2026-11-19.md).

Dokumen ini merekonsiliasi plan awal dengan implementasi. Nomor migrasi, persetujuan sumber, duplikat, sandbox dan pencatatan baca di bawah menggantikan keputusan awal yang berbeda.

## Tujuan produk dan alur

| Format | Pilihan author | Reader Altverse |
| --- | --- | --- |
| Classic | Unggah gambar AU yang sudah jadi | Carousel gambar dan interaksi episode/panel |
| Classic | Bangun di Classic Studio | Hasil render pada carousel yang sama |
| Modern | Bangun di Modern Studio | Virtual phone dan alur cerita kanonik |
| Modern | Tempel tautan cerita publik yang berhak ditayangkan | WebView aplikasi atau iframe/kartu sumber Web, dengan interaksi Altverse |

Keempat jalur memakai panel musik episode bersama: unggah audio, tempel URL HTTPS, judul, pratinjau, simpan dan hapus. Reader menyediakan play/pause dan mute. BGM Altverse untuk sumber eksternal mulai berhenti agar tidak bertabrakan dengan audio situs sumber.

Author memilih sumber -> menulis judul/harga dan URL -> pemeriksaan teknis -> simpan draft/pending review -> admin memeriksa revisi sumber -> author menerbitkan -> reader melewati akses/paywall -> sumber dimuat di wrapper. Persetujuan admin tidak otomatis menerbitkan draft.

## Keputusan keamanan yang berlaku

1. **Semua tautan baru atau berubah menunggu review manual**, termasuk hosting populer. Label hosting hanya klasifikasi, bukan jaminan konten aman.
2. Backend memeriksa HTTPS, panjang URL, userinfo, domain internal, IP privat/loopback/reserved, DNS, redirect, tipe respons, pemendek URL, daftar blokir dan heuristik HTML terbatas. IP hasil pemeriksaan dipasang ke koneksi yang dipakai. Timeout 5 detik, maksimum 3 redirect dan 64 KB HTML.
3. Semua host `altverse.web.id`, subdomainnya dan origin aplikasi terkonfigurasi ditolak sebagai sumber cerita. Aturan ini tidak melarang CDN audio Altverse yang sah.
4. `external_url` mempertahankan path, trailing slash dan fragment untuk navigasi. `normalized_url` hanya identitas review/dedup; jangan dipakai mengganti URL cerita.
5. URL sumber dan musik tidak diserialisasi langsung dari model Episode. Reader hanya menerima field tersebut setelah akses dan kebijakan sumber diperiksa.
6. Episode eksternal boleh berbayar. **Paywall Altverse tidak dapat mengunci URL publik di luar Altverse**; author menerima peringatan ini pada form harga.
7. Duplikat lintas author menjadi sinyal review hak penayangan. Persetujuan membutuhkan `duplicate_acknowledged:true`. Tidak ada auto-ban atau larangan permanen semata-mata karena duplikat.
8. Laporan ditangani manual. Sumber dapat dihentikan atau domain diblokir melalui tindakan admin, bukan ban otomatis.
9. Web menghormati CSP/X-Frame-Options. Sandbox hanya `allow-scripts allow-same-origin`, tanpa forms, popups, downloads atau top-navigation. Tidak ada proxy/bypass HTML situs sumber.
10. WebView tidak menerima token/header autentikasi Altverse atau JavaScript bridge. Navigasi asing, skema berbahaya, HTTP auth dan sertifikat tidak sah ditolak; izin perangkat tidak diberikan otomatis. Konten/audio lama dibersihkan saat sumber berganti atau reader ditutup.

Validasi, isolasi dan review mengurangi risiko; bukan jaminan phishing, konten ilegal atau perubahan konten sumber sesudah review dapat dicegah 100 persen.

## Kontrak Go

Migrasi additive: `backend_golang/migrations/000029_add_episode_external_link.up.sql`. Nomor 000026 telah dipakai snapshot Modern. Migrasi database aktif dan deployment bukan bagian dari verifikasi lokal.

Field: `modern_source_type` (`studio` / `external_link`, default studio), `external_url`, `external_url_normalized`, `external_embeddable`, `external_review_status`, `external_review_reason`, `external_revision`. URL asli/normalisasi serta music URL/title model memakai `json:"-"`; DTO berizin mengirim field yang sesuai.

| Endpoint | Kontrak |
| --- | --- |
| `POST /author/episodes/check-external-url` | Body `{external_url}`; respons URL navigable, normalized_url, domain, embeddable, trust_tier, review_status dan warning. Tidak menyetujui/menerbitkan episode. |
| Create/PATCH episode author | Pilihan sumber, URL, judul, harga, music_path/music_title. PATCH menerima expected_external_revision opsional. URL berubah kembali draft/pending dan menaikkan revisi. |
| Publish episode | Sumber external wajib approved. Harga, status seri/episode dan paket tetap divalidasi server. |
| Reader episode GET | Setelah akses: top-level modern_source_type, external_url/domain/embeddable/review_status, music_path/title, external_read_token, external_read_min_seconds:15. |
| `POST /reader/series/:id/episodes/:episodeId/external-read` | Body `{token}`; sukses `{qualified:true,counted:boolean}`; terlalu awal 425 + retry_after_seconds. Token usang/akses dicabut menghasilkan 4xx dan client memuat ulang dokumen. |
| `GET /admin/episodes/external-links` | Queue, filter status, pagination, sumber, revisi, alasan dan duplicate_count. |
| `POST /admin/episodes/:id/external-link/review` | approved, reason, expected_external_revision, duplicate_acknowledged; alasan penolakan wajib, URL/kebijakan diperiksa ulang. |
| `GET /admin/reports/:id` | Detail privileged menambah metadata external; target_preview tetap string untuk kompatibilitas. |
| `PUT /admin/settings` | Menerima dan mempertahankan external_trusted_domains, external_blocked_domains, external_shortener_domains, external_allow_custom_domains. Array kosong/false sah; omitted fields tidak menghapus konfigurasi lain. |

Pergantian sumber menaikkan modern_revision juga. Native save/publish/clone memeriksa mode setelah row terkunci, sehingga editor lama ditolak. PATCH menulis field yang dikirim saja agar simpan judul tidak menimpa musik bersamaan.

Qualified read memakai token bertanda tangan, terikat viewer/peer/episode/revisi sumber, minimum 15 detik dan TTL 15 menit. Client menghitung foreground+loaded. Server mengulang akses/status dan dedup per viewer/episode/hari; replay tidak menambah view/XP. Guest/pemilik tidak diberi XP. GET awal atau endpoint tracking lama tidak menjadi pintasan. Urutan lock series -> episode. Server membuktikan waktu berlalu dan akses, bukan perhatian manusia.

## Client dan gerbang verifikasi

- **Web**: source picker dan form edit, EpisodeMusicPanel keempat mode, iframe/fallback 12 detik, Info Sumber, salin/buka eksplisit, laporan ke `POST /reports`, like/comment/bookmark/share/navigasi. BGM tetap hidup pada cabang Modern fullscreen. Callback lama tidak memperbarui akun/episode lain.
- **Flutter**: owned episode dimuat sebelum edit, revisi sumber dikirim; respons musik terlambat tidak menimpa input/episode lain. WebView origin-lock, error/timeout, info sumber dan toolbar sosial. Gagal main frame tidak disembunyikan callback page-finished. Reader membersihkan payload sensitif saat akses ditolak atau identitas berubah. User pause berbeda dari suspend lifecycle; cleanup lama tidak menahan pemuatan dokumen baru.
- **Admin**: queue exact revision, alasan penolakan dan konfirmasi duplikat; kebijakan domain dapat diedit tanpa kehilangan konfigurasi pembayaran/media. Detail laporan menyertakan URL/status/revisi serta akses ke review/blokir domain.
- **Go**: full suite setelah edit terakhir, termasuk URL/SSRF/paywall/review/revisi/native source race/settings/read qualification.
- **Web/Admin**: unit, typecheck, lint, production build dan browser workflow. Fixture browser harus diberi label mock.
- **Flutter**: pure/widget/integration widget tests, analyzer dan APK debug. WebView/device media pada perangkat nyata tetap memerlukan Android/iPhone yang tersedia.
- **Integrasi**: HTTP Go dan database/storage lokal terisolasi diuji bila lingkungan tersedia, terpisah dari fixture browser. Jangan menyebut mock atau build sebagai uji produksi.

Rincian hasil dan sisa batas verifikasi disimpan pada handoff. Tidak ada deploy, pembayaran produksi, atau perubahan database aktif yang tersirat dari hasil lokal.
