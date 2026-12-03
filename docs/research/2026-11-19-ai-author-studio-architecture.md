# Riset dan keputusan arsitektur AI Author Studio

Tanggal riset: 19 November 2026. Lingkup: memori per series, kontinuitas episode,
AI kolaboratif untuk AU Classic dan AU Modern, serta jembatan gambar/link eksternal.

## Kebutuhan produk

Author tetap pemilik cerita. AI membantu diskusi, menyusun Blueprint yang dapat
diedit, kemudian menyiapkan proposal. Proposal baru mengubah draf setelah author
menekan Terapkan. Tidak ada publikasi otomatis.

Series baru memiliki memori terpisah. Episode lanjutan mengambil Story Bible,
catatan karakter, konflik terbuka, ringkasan episode terdahulu, dan akhir cerita
yang benar-benar tersimpan. Author dapat memperbaiki ingatan yang keliru.

## Sumber primer dan temuan

Dokumentasi berikut diambil melalui HTTPS pada tanggal riset. Salinan HTML/teks
dan metadata HTTP tersedia lokal di `scratch/ai-author-research-20261119/`.
Folder scratch merupakan bukti riset lokal, bukan artefak yang perlu dideploy.

| Sumber | Temuan yang memengaruhi implementasi |
| --- | --- |
| [OpenAI Structured Outputs](https://developers.openai.com/api/docs/guides/structured-outputs) | Skema ketat membantu bentuk keluaran, tetapi penolakan, hasil terpotong, kesalahan makna, dan ketidakcocokan aturan aplikasi tetap harus ditangani. |
| [OpenAI Images and Vision](https://developers.openai.com/api/docs/guides/images-vision) | Gambar dapat dimasukkan sebagai input; teks kecil, rotasi, dan interpretasi visual mempunyai keterbatasan. Sampel halaman tidak setara dengan membaca seluruh episode. |
| [OpenAI Data Controls](https://developers.openai.com/api/docs/guides/your-data) | `store:false` bukan janji zero retention. Kebijakan penyimpanan dan kontrol organisasi penyedia tetap berlaku. |
| [Anthropic Effective Context Engineering](https://www.anthropic.com/research/effective-context-engineering-for-ai-agents) | Konteks perlu dipilih, diringkas, dan diberi struktur; memasukkan seluruh riwayat terus-menerus memperbesar biaya dan gangguan. |
| [Anthropic Building Effective Agents](https://www.anthropic.com/research/building-effective-agents) | Workflow eksplisit dengan tahap dan validasi lebih cocok untuk proses terarah daripada agen otonom bebas yang mengubah produk. |
| [Lost in the Middle](https://arxiv.org/abs/2307.03172) | Jendela konteks panjang tidak menjamin semua fakta diingat dengan sama baiknya; posisi informasi memengaruhi kinerja retrieval. |

Kesimpulan di bawah adalah keputusan rekayasa Altverse berdasarkan sumber itu
dan pembacaan source Go, Next.js, Flutter, kontrak Classic, serta skema Modern.
Sumber publik tidak membuktikan bahwa aplikasi ini sudah bebas kesalahan.

## Workflow yang dipilih

1. Author menyimpan kanvas sebelum membuka bantuan AI.
2. Server memverifikasi kepemilikan dan merakit konteks satu series.
3. Bila konteks gambar/link belum cukup, tampilkan jembatan ringkasan/screenshot.
4. Diskusi membantu mengklarifikasi tujuan, konflik, tokoh, dan bentuk episode.
5. Blueprint tampil dalam bahasa manusia; author bisa mengedit dan menyetujuinya.
6. Job menyusun proposal dengan JSON terstruktur dan validator aplikasi.
7. Author memeriksa proposal dan memilih lokasi/cabang penyisipan.
8. Terapkan melakukan compare-and-swap di server terhadap versi sumber aktual.
9. Batalkan hasil terakhir tersedia selama draf hasil penerapan belum diubah.

Pemisahan job dari penerapan diperlukan karena request Next.js BFF dan Flutter
dapat timeout atau dicoba ulang. Retry transport tidak boleh membayar model atau
menerapkan adegan dua kali. `request_id` persisten menjadi kunci idempotensi.

## Memori milik aplikasi

Memori tidak dititipkan pada ingatan percakapan penyedia model. PostgreSQL
menyimpan kepemilikan, revision, status, sumber/hash, kuota, dan pointer kecil.
Payload besar disimpan dalam object `ai-private/` terenkripsi AES-GCM di R2.

Lapisan memori:

- Story Bible: premis, tone, aturan dunia, catatan paten, catatan karakter,
  konflik terbuka. Fakta paten hanya berubah melalui tindakan author.
- Timeline: nomor episode numerik, sumber, hash, ringkasan, akhir, kualitas,
  dan status konfirmasi. Episode mendatang tidak masuk konteks episode lampau.
- Sesi episode: diskusi, Blueprint, dan proposal yang memiliki revision sendiri.
- Kanvas aktual: diekstrak kembali dan dibandingkan fingerprint-nya sebelum
  operasi sensitif, sehingga edit manual tidak bergantung pada callback UI.

Vector database belum diperlukan untuk versi awal. Timeline numerik dan konteks
terbatas lebih sederhana untuk diotorisasi dan diuji. Kebutuhan retrieval semantik
dapat ditinjau lagi bila panjang seri dan pengukuran kualitas menuntutnya.

Fakta author tidak dipotong diam-diam. Jika konteks melampaui batas yang aman,
operasi harus meminta peringkasan atau menunjukkan cakupan yang tidak disertakan.
Ringkasan otomatis bukan jaminan ingatan sempurna.

## Pemahaman lintas sumber

### Studio native

Classic membaca teks panel beserta nama pemeran live, bukan melakukan OCR ulang
pada gambar render Studio. Panel upload dan halaman legacy tetap dideteksi.

Modern membaca dokumen `phone + script.flow`. Alur dapat memiliki banyak akhir;
AI tidak boleh menganggap elemen terakhir array sebagai akhir universal. Setiap
cabang memiliki konteks akhir dan penyisipan memerlukan pilihan edge yang jelas.

Ekstraksi deterministik tidak memanggil model berbayar pada setiap autosave.

### Classic upload dan screenshot eksternal

Ambil byte gambar melalui penyimpanan yang sudah diotorisasi. Model tidak diberi
URL arbitrer untuk diunduh sendiri. Batas jumlah gambar/ukuran diterapkan sebelum
panggilan. Jika gambar banyak, pilih bagian awal dan akhir, lalu catat indeks
yang benar-benar dianalisis dan tandai hasil `partial`.

Digest disimpan berdasarkan hash sumber dan versi extractor. Hasil inferensi
harus dikonfirmasi atau dikoreksi author sebelum menjadi konteks terverifikasi.
Perubahan gambar membatalkan kecocokan cache lama.

Screenshot AI menggunakan endpoint privat, ID opaque, enkripsi, batas ukuran,
dan masa simpan sementara. Screenshot tidak dijadikan aset publik Studio.

### Modern link eksternal

Gunakan pengambil HTML publik dengan anti-SSRF, batas byte, timeout, pemeriksaan
redirect, dan tanpa cookie pihak ketiga. Abaikan script/style/form/teks tersembunyi.
Judul, URL, atau metadata halaman saja tidak cukup untuk menyimpulkan cerita.

SPA kosong, teks sedikit, halaman login, atau PIN menghasilkan konteks `sparse`.
Author kemudian dapat menempel ringkasan, mengunggah screenshot, atau menjawab:

1. Siapa tokoh dan hubungan mereka?
2. Apa konflik/perubahan penting pada episode sebelumnya?
3. Adegan atau kalimat terakhir berhenti di mana?

Jangan mencoba melewati login/PIN. Hasil pembacaan eksternal tetap memerlukan
konfirmasi. Menambah recap tidak mengubah episode link menjadi Studio native.

## Batas keamanan dan biaya

- Otorisasi author/series/episode di setiap endpoint, job, memori, dan attachment.
- Cerita, OCR, HTML, serta teks yang diunggah adalah data tidak tepercaya. Instruksi
  di dalamnya tidak boleh mengubah system policy, memanggil tool, atau mengirim secret.
- Model tidak mempunyai tool untuk memodifikasi database, menerbitkan, atau browsing.
- Secret penyedia hanya di server. UI Admin menampilkan kesiapan, bukan nilai secret.
- Kuota Free/Pro memakai status pengguna terkini dari DB dan reservasi atomik.
- Job persisten dengan lease, idempotensi, status, pembatalan, dan audit penggunaan.
- Jangan mengulang panggilan berbayar secara otomatis ketika hasil billing tidak pasti.
- Klien/provider menolak redirect credential, response terlalu besar, JSON rusak,
  refusal, dan keluaran terpotong. Error untuk author tidak berisi raw body penyedia.
- Tidak ada provider yang dikonfigurasi berarti bantuan generatif tidak tersedia.
  Memori/ringkasan manual tetap berguna; tidak ada balasan AI tiruan.

## Penerapan yang menjaga reader

Classic melewati validator panel yang sudah dipakai Studio, termasuk batas skin,
cast, media, ukuran, dan watermark. UID, urutan, dan render lama tidak boleh dipalsukan
oleh model. Perubahan native harus dirender lagi melalui alur Studio yang sudah ada.

Modern mempertahankan konfigurasi telepon/aplikasi dan field ekstensi. Penyisipan
mengganti satu edge yang dipilih, menyambungkan kembali suffix, serta menolak orphan
atau alur baru yang memotong cerita lama. Bantuan inline mempertahankan ID, media,
pengirim, struktur pesan, pilihan, dan edge; hanya teks yang dipoles.

Undo memeriksa draf terbaru di server. Perubahan author setelah apply tidak boleh
ditimpa oleh undo lama. Snapshot published dan mode eksternal tidak diubah diam-diam.

## Strategi pembuktian

Pengujian harus membedakan tiga tingkat bukti:

1. Unit/kontrak: extractor, enkripsi, parser provider, compiler, kuota, CAS, DTO UI.
2. Integrasi lokal: Go + database/penyimpanan terisolasi + provider terkontrol,
   memeriksa retry, lintas-series, stale state, apply/undo, dan alur bridge.
3. Model nyata: memerlukan konfigurasi provider dan evaluasi cerita oleh author.
   Provider terkontrol tidak membuktikan kualitas narasi atau biaya model nyata.

Hasil pengujian dan prasyarat deployment dicatat terpisah dari riset ini dalam
handoff implementasi, agar rencana tidak disalahartikan sebagai fitur yang sudah live.
