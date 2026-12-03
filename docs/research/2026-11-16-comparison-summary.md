# Ringkasan keputusan riset Studio Author

16 November 2026. Referensi iFake dan Jeanverseis diperiksa melalui sumber resmi; implementasi Altverse diperiksa melalui kode Go/Flutter/Next.js oleh auditor terpisah.

## Hasil utama

| Area | Acuan pengalaman | Kondisi kode Altverse | Arah pembaruan |
| --- | --- | --- | --- |
| Classic menulis cepat | Percakapan, pengirim, konfigurasi terpisah, proyek dapat dilanjutkan | Web masih 3 kolom; composer Flutter berada dalam halaman panjang | Composer bawah tetap terjangkau, pilih pengirim 1 tap, settings dalam sheet |
| Classic memperbaiki cerita | Kontrol edit mudah; kebutuhan Altverse mencakup sisip/reorder/split | Flutter kontrol lebih sedikit; tap preview tidak memilih bubble yang tepat | Satu spesifikasi aksi pesan dan slide untuk kedua klien |
| Classic output | Pratinjau dan gambar yang bisa dibagikan | Perbedaan rasio panel/episode; QC masih memakai canvas live | QC pada hasil capture, satu aturan rasio dan hasil identik ke reader |
| Modern menulis adegan | Multi-pesan dalam scene, pilihan menuju jalur tertentu, ending | Editor masih checkpoint; nested messages belum dimainkan reader | Editor dan runtime scene/message/choice yang sama secara semantik |
| Modern pengaturan HP/apps | Editor lengkap, susunan ikon dan isi eksplorasi terpisah | Field dapat hilang saat roundtrip; sebagian app hanya visual | Dokumen kanonik lossless dan capability matrix yang diuji |
| Modern simpan dan publish | Draft tersimpan; update publikasi terpisah | Save episode published menulis sumber reader langsung | Snapshot publikasi dan draft episode yang terpisah |
| Lintas platform | Karya utuh saat pindah perangkat/editor | Skema ada tetapi editor/reader berbeda dukungan | Fixture end-to-end bersama Go, Dart, TypeScript |
| Virtual iPhone | Referensi Apple iOS 27 dan Jeanverseis phone preview | Aset legacy iOS18/26 dan player belum dinilai visual runtime | Profil visual berversi, ikon default berwarna/Clear opsional, material/motion konsisten |

## Yang tidak boleh disimpulkan dari audit ini

- Jumlah skin, scene type, atau widget yang tersedia tidak membuktikan seluruhnya dapat diedit dan dimainkan.
- Tes helper yang lulus tidak membuktikan ergonomi satu tangan, hasil capture, atau end-to-end publish.
- Screenshot iFake tidak membuktikan gesture sender/edit/export tertentu. Hal tersebut masih membutuhkan observasi aplikasi langsung sebelum menyatakan persis.
- Referensi Jeanverseis diambil dari sesi aktif dan panduan/screenshot resmi; browser interaktif tidak tersedia pada provider audit ini.
- Status hasil ini adalah riset dan audit. Source aplikasi belum diperbarui oleh pekerjaan ini.

## Bukti

Lihat [Classic](2026-11-16-classic-studio-code-audit.md), [Modern](2026-11-16-modern-studio-code-audit.md), [iFake](2026-11-16-ifake-reference-research.md), [Jeanverseis](2026-11-16-jeanverseis-live-reference.md), [iPhone/iOS](2026-11-16-ios-phone-visual-reference.md), dan [rencana implementasi](../../studio-author-upgrade-plan.md).
