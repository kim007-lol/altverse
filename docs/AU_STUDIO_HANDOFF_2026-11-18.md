# Handoff AU Studio Author Altverse

Snapshot implementasi dan riset 18 November. Rilis berikutnya serta langkah penerimaan lintas platform tercatat pada [panduan audit QC 21 November](QC_ALTVERSE_2026-11-21.md).

Tanggal handoff: 18 November 2026, WIB

**Status:** snapshot historis. Status terbaru, perubahan setelah snapshot ini, dan gap yang masih aktif ada di [handoff 19 November](AU_STUDIO_HANDOFF_2026-11-19.md). Jangan memakai bagian gap/urutan berikut sebagai kondisi terkini tanpa membaca handoff terbaru.

Baca dokumen ini sebelum melanjutkan pekerjaan AU Studio. Repository sedang berada dalam working tree yang sengaja berisi perubahan besar lintas Go, Next.js, Flutter, kontrak, test, dan dokumentasi. Jangan melakukan reset atau checkout massal. Gunakan `git status` dan pertahankan perubahan yang sudah ada.

## Tujuan produk

Owner ingin Author Studio AU Classic dan AU Modern yang mudah dipakai author baru, nyaman di web dan mobile, serta menghasilkan dokumen yang dapat dibaca sama oleh reader Altverse.

- AU Classic mengikuti kebiasaan composer iFake: pilih pengirim, tulis percakapan dengan cepat, edit bubble, atur status dan media, reorder atau split slide, preview, render ke ukuran konsisten, lalu publish ke carousel reader.
- AU Modern mengikuti alur Jeanverseis yang sudah diteliti: detail cerita, perangkat dan home screen, karakter, scene multi-pesan, pilihan bercabang, aplikasi eksplorasi, preview sebagai reader, draft, publish snapshot, duplicate, dan continuation.
- Semua kontrak harus selaras antara Go, Next.js, dan Flutter.
- UI harus memakai istilah yang dipahami author. Error harus memberi sebab dan tindakan berikutnya.
- Virtual phone harus terasa seperti iPhone modern dengan area sentuh yang stabil, ikon dan app state yang konsisten, serta fallback reduced motion.

## Bukti riset yang sudah tersedia

Riset tidak menyimpan password, cookie, token, header sesi, atau cerita privat.

- iFake: [`docs/research/2026-11-16-ifake-reference-research.md`](research/2026-11-16-ifake-reference-research.md). Bukti resmi meliputi project lokal, percakapan tersimpan, beberapa gaya pesan, background, dark mode, group conversation, dan non-chat creation. Gesture sender, edit, dan export yang tidak terlihat pada sumber resmi tidak boleh disebut sebagai parity persis.
- Jeanverseis: [`docs/research/2026-11-16-jeanverseis-live-reference.md`](research/2026-11-16-jeanverseis-live-reference.md) dan [`docs/research/2026-11-16-jeanverseis-live-qc.md`](research/2026-11-16-jeanverseis-live-qc.md). Alur author uji yang terdokumentasi meliputi create blank, autosave, save now, settings, characters, multi-message scene, choice, call, photo gate, Notes, Mail, Calendar, Safari, Weather, X, Instagram, Maps, Music, WhatsApp archive, Gallery, reader Test Rig, ending, dan publish dialog.
- Perbandingan Altverse live: [`docs/research/2026-11-16-altverse-live-modern-qc.md`](research/2026-11-16-altverse-live-modern-qc.md). QC live menemukan clock/date dan app content hilang setelah reopen, preview draft kosong memakai sample, branching belum mempunyai destination, editor aplikasi belum lengkap, dan recovery lokal belum terlihat pada versi yang diuji.
- Audit kode Modern: [`docs/research/2026-11-16-modern-studio-code-audit.md`](research/2026-11-16-modern-studio-code-audit.md). Audit ini mencatat bug static pada save subset, hydration v2, cast, app visibility, graph, nested messages, ending, progress, dan pemisahan draft dari published.
- Audit kode Classic: [`docs/research/2026-11-16-classic-studio-code-audit.md`](research/2026-11-16-classic-studio-code-audit.md).
- Referensi visual iPhone: [`docs/research/2026-11-16-ios-phone-visual-reference.md`](research/2026-11-16-ios-phone-visual-reference.md).

Status riset Jeanverseis harus dibaca sebagai referensi pengalaman dan acceptance target. Fitur yang terkunci plan dicatat sebagai gated dan tidak boleh dibypass. Implementasi Altverse harus memakai media dan data milik Altverse.

## Implementasi yang sudah ada di working tree

### Go

- Kontrak AU Modern v2 dan normalizer v1 ke v2 berada di `backend_golang/pkg/modernau/` dan `contracts/au-modern-contract.json`.
- `modern_studio_service.go`, repository Modern, controller Modern, revision check, R2 document store, draft snapshot, publish snapshot, duplicate, dan continuation sudah ditambahkan.
- `ModernStudioView` mengembalikan dokumen kanonik, revision, dan published revision.
- Validasi draft mengizinkan graph yang belum selesai untuk disimpan. Validasi publish tetap menolak scene atau tujuan yang tidak lengkap.
- AU Classic memiliki controller, service, repository, template, panel UID, render upload, R2 GC, cast, asset, dan endpoint carousel.
- Database tetap additive only. Jangan menjalankan `DROP`, `TRUNCATE`, `migrate fresh`, down migration, atau penghapusan massal. Baca [`DATABASE_GUARD.md`](../DATABASE_GUARD.md).

### Next.js Web

- Studio Modern aktif berada di `web_app/components/studio/modern/` dan route `web_app/app/author/episodes/[id]/modern-studio/page.tsx`.
- `use-modern-document.ts` memuat dokumen episode, menyimpan full canonical document, menyimpan recovery ke localStorage per user dan episode, mendeteksi conflict revision 409, melakukan read-back setelah save, dan memisahkan draft dari publish.
- Editor aktif meliputi Detail, Cast, Scene, Flow Map, app content, preview, publish, duplicate, continuation, undo, redo, backup JSON, serta pesan error yang ramah.
- `web_app/lib/modern-document.ts`, `modern-flow.ts`, dan `modern-feedback.ts` adalah adapter kanonik web. Unknown fields dan nested message fields dipertahankan.
- Reader Modern memakai player canonical yang sama untuk Test Rig dan reader. `ModernPhonePlayer` mengambil progress remote bila localStorage kosong dan mengirim update dengan debounce.
- Classic Web memakai `ClassicStudioWorkspace`, composer percakapan, Live Cast, editor Fase 1 sampai Fase 6, render upload, carousel reader, draft playground, export ZIP, dan template.

### Flutter

- `frontend/lib/features/author/screens/modern_studio_screen.dart` sekarang menggunakan lima langkah: Detail cerita, Karakter, Tulis cerita, Coba sebagai pembaca, Terbitkan.
- Editor kanonik yang aktif adalah `AuDeviceEditor`, `AuHomeScreenEditor`, `ModernFlowComposer`, `ModernContentEditor`, dan `ModernPhonePlayer`. `AuFlowEditor` lama masih ada sebagai widget terpisah, tetapi bukan sumber aktif screen Modern.
- `frontend/lib/features/author/modern/modern_document.dart` menyimpan full raw document, cast canonical, draft lokal per account dan episode, serta validasi yang tidak menghalangi save draft.
- `frontend/lib/features/author/modern/modern_errors.dart` memetakan status API ke pesan yang dapat ditindaklanjuti. Konflik revision sekarang menyebut `Konflik revisi` dan menjelaskan recovery.
- `frontend/lib/features/author/screens/classic_studio_screen.dart` mempunyai composer, rich message editor, draft recovery, render, reorder, duplicate, split, undo, QC carousel, cast, dan error handling. Perbaikan terakhir memastikan Cast hanya berubah setelah update API sukses.
- Reader Modern Flutter memakai runtime canonical, nested messages, gates, calls, photos, notes, ending, progress, dan phone projection.

## Verifikasi terakhir yang benar-benar dijalankan

- Go: `go test ./...` dari `backend_golang` menghasilkan **761 test lulus di 33 package**.
- Web: `node --experimental-strip-types --test lib/*.test.ts lib/*.test.cjs components/reader/modern-phone-player.test.cjs` menghasilkan **218/218 lulus di 21 suite**.
- Web TypeScript: `npx tsc --noEmit` lulus.
- ESLint scoped Modern: **0 error, 17 warning**. Warning adalah baseline `any`, dependency React, dan unused variable. Error `prefer-const` di `web_app/lib/modern-document.test.ts` sudah diperbaiki.
- Flutter: `flutter test` menghasilkan **242 test lulus**.
- Flutter analyzer: `No issues found`.
- Flutter memakai engine artifact lokal revision `587c18f873b8ab57330422bce09047420d9c7f42` melalui `FLUTTER_PREBUILT_ENGINE_VERSION`, karena wrapper SDK mencoba URL engine kosong bila variable itu tidak diberikan.

Test lokal tidak membuktikan deployment produksi, Safari, device iOS/Android fisik, uploaded media sungguhan, atau cross-device backend QC. Jangan menyatakan parity UI penuh hanya dari test helper.

## Perubahan terakhir pada sesi ini

1. Pesan 409 pada Flutter di `frontend/lib/features/author/modern/modern_errors.dart` sekarang menyebut konflik revision secara eksplisit. Draft lokal tetap ada dan publish tidak dipanggil.
2. Update Cast Classic di `frontend/lib/features/author/screens/classic_studio_screen.dart` sekarang berhenti jika API gagal. State Cast lama tidak diganti oleh hasil lokal yang belum tersimpan.
3. Fixture `web_app/lib/modern-document.test.ts` memakai `const` untuk state yang tidak di-reassign sehingga scoped lint tidak lagi memiliki error.
4. Dokumentasi status, indeks docs, README, dan arsitektur Modern diperbarui ke 18 November 2026.

## Gap yang masih terbukti dan menjadi pekerjaan berikutnya

1. Playground Classic belum otomatis meneruskan draft lokal ke create series dan episode pada semua jalur web dan Flutter.
2. Katalog skin Classic Web belum membaca seluruh 46 skin dari kontrak pusat secara langsung. Resolver dan helper sudah mencakup sebagian, tetapi pilihan UI perlu parity katalog yang eksplisit.
3. Progress Modern Web sudah memiliki fallback GET remote ketika localStorage kosong, tetapi conflict local versus remote dan resume graph lintas dua perangkat belum diuji melalui backend hidup.
4. Penetapan kepemilikan device Modern masih perlu keputusan produk yang final: phone bersama serial atau snapshot per episode. Jangan mengubah field device episode tanpa aturan ini.
5. App visibility active, hidden, dan locked perlu diverifikasi dari dokumen yang disimpan dan reader projection. Jangan menganggap status preview otomatis bertahan setelah normalisasi tanpa test roundtrip Go.
6. Gate anti-spoiler server side, unlock hanya untuk episode published, dan fail-closed pada pemeriksaan render Classic masih perlu hardening sesuai audit kode.
7. Publish Modern sudah memakai draft dan published revision, tetapi perlu QC backend hidup untuk memastikan reader tetap melihat snapshot lama sebelum Update published berhasil.
8. Visual phone iPhone perlu golden screenshot Web dan Flutter pada light/dark, mobile/desktop, reduced motion, serta device fisik.
9. Fitur Jeanverse yang plan-gated seperti voice memo, FaceTime, X post, YouTube, Shopee, Bank, TikTok, chat kedua, dan ending Notes/Instagram harus memiliki capability label Altverse yang jujur. Jangan membuat tombol dekoratif yang tidak memiliki runtime.

## Urutan kerja sesi berikutnya

1. Baca `AGENTS.md`, `RTK.md`, `CLAUDE.md`, `DATABASE_GUARD.md`, dan dokumen ini.
2. Jalankan `git status --short`; jangan mereset working tree.
3. Jalankan test Go, Web, dan Flutter dengan command yang tercatat di atas.
4. Pilih satu gap dengan bukti source dan acceptance test yang jelas. Prioritas paling aman: backend live roundtrip Modern atau Playground handoff Classic.
5. Ubah kontrak Go, TypeScript, dan Dart dalam satu pekerjaan jika field berubah.
6. Tambahkan regresi yang memeriksa roundtrip full document, revision, reader snapshot, dan pesan error yang mudah dipahami.
7. Jalankan ulang test yang relevan dan update dokumen ini serta `docs/AU_STUDIO_KNOWLEDGE_DAN_STATUS.md` berdasarkan output nyata.
8. Deployment adalah langkah terpisah. Jangan deploy atau menjalankan migrasi aktif tanpa scope dan verifikasi yang sesuai.

## Titik masuk cepat

- Knowledge base: [`AU_STUDIO_KNOWLEDGE_DAN_STATUS.md`](AU_STUDIO_KNOWLEDGE_DAN_STATUS.md)
- Rencana implementasi: [`../studio-author-upgrade-plan.md`](../studio-author-upgrade-plan.md)
- Riset: [`research/README.md`](research/README.md)
- Kontrak Modern: [`../contracts/au-modern-contract.json`](../contracts/au-modern-contract.json)
- Fixture lintas runtime: [`../contracts/modern-studio-fixture.json`](../contracts/modern-studio-fixture.json)
- Modern Go: [`../backend_golang/pkg/modernau/`](../backend_golang/pkg/modernau/)
- Modern Web: [`../web_app/components/studio/modern/`](../web_app/components/studio/modern/)
- Modern Flutter: [`../frontend/lib/features/author/screens/modern_studio_screen.dart`](../frontend/lib/features/author/screens/modern_studio_screen.dart)
- Database policy: [`../DATABASE_GUARD.md`](../DATABASE_GUARD.md)
