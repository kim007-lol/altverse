# Audit & Rencana Perbaikan Bug Reader (AU Modern & AU Classic)

Dokumen ini mencatat seluruh temuan bug nyata dari penelusuran kode lintas stack (**Backend Go**, **Web Next.js**, dan **Mobile Flutter**) pada fitur membaca **AU Modern** dan **AU Classic**, lengkap dengan lokasi kode, akar masalah, dan rencana perbaikannya.

---

## Ringkasan Temuan

| ID | Tipe | Platform | Severity | Ringkasan Bug | Status |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **MOD-01** | AU Modern | Mobile | **Kritis** | Tidak ada Bar Engagement (Like, Komentar, Simpan, Share, Views) & Navigasi Episode (Switcher, Next Episode) di AU Modern Mobile | Fixed |
| **MOD-02** | AU Modern | Web | **Kritis** | Baru membuka lockscreen AU Modern langsung mengirim `progress_percentage: 100` ke server (dianggap tamat 100% sebelum baca) | Fixed |
| **MOD-03** | AU Modern | Web + Mobile | **Tinggi** | `au-progress` tidak pernah mengirim `progress_percent`, sehingga progres AU Modern di `trc_reading_histories` selalu `0%` | Fixed |
| **MOD-04** | AU Modern | Mobile | **Tinggi** | View episode AU Modern ber-PIN tidak pernah tercatat (`TrackingService.trackView` lupa dipanggil setelah PIN terbuka) | Fixed |
| **MOD-05** | AU Modern | Backend | **Sedang** | `POST /reader/series/:id/verify-passcode` hanya menerima numeric ID (`ParseUint`), gagal `400` jika menerima `slug` seri | Fixed |
| **MOD-06** | AU Modern | Web | **Sedang** | Dock engagement `fixed bottom-4` bisa menutupi bagian bawah simulator HP di layar pendek + string Control Center & Reset Dialog masih hardcoded Bahasa Indonesia | Fixed |
| **CLS-01** | AU Classic | Web | **Kritis** | Off-by-one bug (`pageNum = pageIndex + 1` padahal sudah 1-based) + pemanggilan endpoint progress pakai `seriesParam/episodeParam` alih-alih DB ID | Fixed |
| **CLS-02** | AU Classic | Mobile | **Tinggi** | Mode baca Vertikal (`ListView.builder`) tidak meng-update counter halaman, progres bar, dan auto-save progress saat di-scroll | Fixed |
| **CLS-03** | AU Classic | Web | **Sedang** | "Ulangi dari Awal" (`handleRestartClassicFromTop`) hanya menghapus `localStorage`, tidak mereset progres di server sehingga reload melompat balik ke tengah episode | Fixed |
| **CLS-04** | AU Classic | Web | **Rendah** | `ClassicAuRenderer` (mode blok naskah) masih punya state per-panel lama dan beberapa string hardcoded Bahasa Indonesia | Fixed |

---

## Detail Bug & Rencana Perbaikan

### A. AU Modern

#### 1. `MOD-01` [Kritis - Mobile]: Tidak ada Bar Engagement & Navigasi Episode di AU Modern Mobile
- **Lokasi**: `frontend/lib/features/reader/screens/reading_screen.dart` (`_modernPlayer`)
- **Akar Masalah**: `_modernPlayer()` hanya merender `ModernPhonePlayer` dan `MusicPlayerWidget`. Berbeda dengan AU Classic dan Web, pembaca AU Modern di Mobile tidak bisa Like episode, buka Komentar, Simpan seri, Bagikan episode, melihat jumlah Views, membuka Daftar Episode Cepat, atau lanjut ke Episode Berikutnya dari dalam layar baca.
- **Perbaikan**: Tambahkan compact engagement & navigation dock (non-overlapping di bagian bawah `Column`, bukan menumpuk di atas HP) pada `_modernPlayer()` berisi: Views, Like, Komentar, Simpan, Share, Daftar Episode, dan Next Episode (dengan modal konfirmasi).

#### 2. `MOD-02` [Kritis - Web]: Baru buka AU Modern langsung dianggap 100% selesai
- **Lokasi**: `web_app/components/reader/reading-view.tsx` (`loadEpisode`)
- **Akar Masalah**: Kondisi `if (user && !lockedFlag && !requiresPin && !isExternal && epPages.length === 0)` langsung menembak `progress_percentage: 100` dan `track/read` saat episode dimuat. Karena AU Modern tidak memakai `pages` gambar (`epPages.length === 0`), episode langsung ditandai 100% selesai meski pembaca baru melihat lockscreen.
- **Perbaikan**: Hanya jalankan auto-complete tersebut jika episode benar-benar AU Classic non-page (`auType !== "modern"`). Untuk AU Modern, progres diatur oleh `ModernStoryPlayer` sesuai perpindahan scene.

#### 3. `MOD-03` [Tinggi - Web & Mobile]: Progres AU Modern di `trc_reading_histories` selalu `0%`
- **Lokasi**:
  - `web_app/components/reader/modern-story-player.tsx` (`apiPut .../au-progress?by=id`)
  - `frontend/lib/features/reader/widgets/modern_canonical_phone_player.dart` (`_persist`)
  - `backend_golang/controllers/reader/au_progress_controller.go` (`Save`)
- **Akar Masalah**: Payload `au-progress` dari Web dan Mobile tidak menyertakan `progress_percent`. Backend hanya menulis `row.ProgressPercentage` jika `state.ProgressPercent > 0`.
- **Perbaikan**: Hitung persentase progres berdasarkan posisi scene terhadap total scene (`flow.finished ? 100 : Math.max(5, Math.round(((visitedCount) / totalScenes) * 100))`) dan kirim `progress_percent` di setiap sinkronisasi `au-progress` pada Web & Mobile.

#### 4. `MOD-04` [Tinggi - Mobile]: View AU Modern ber-PIN tidak tercatat
- **Lokasi**: `frontend/lib/features/reader/screens/reading_screen.dart` (`onReaderDocumentLoaded`)
- **Akar Masalah**: Saat `_modernPasscodeRequired == true`, `TrackingService.trackView` dilewati saat load awal. Namun ketika PIN berhasil dibuka di `onReaderDocumentLoaded`, `TrackingService.trackView` lupa dipanggil.
- **Perbaikan**: Panggil `TrackingService.trackView(seriesId: widget.seriesId, episodeId: widget.episodeId)` di dalam `onReaderDocumentLoaded`.

#### 5. `MOD-05` [Sedang - Backend]: `VerifyPasscode` gagal pada URL `slug`
- **Lokasi**: `backend_golang/controllers/reader/reading_controller.go` (`VerifyPasscode`)
- **Akar Masalah**: `c.Param("id")` di-parse dengan `strconv.ParseUint` saja, sehingga permintaan dengan `slug` seri ditolak `400 invalid series id`.
- **Perbaikan**: Resolusi `:id` memakai `h.episodeSvc.GetSeriesByIdentifier(c.Param("id"))` seperti `ReadEpisodeNested` (dengan fallback `ParseUint` untuk mock test).

#### 6. `MOD-06` [Sedang - Web UI & Bilingual]: Dock floating menumpuk di layar pendek & teks hardcoded ID
- **Lokasi**:
  - `web_app/components/reader/reading-view.tsx` (Modern return wrapper)
  - `web_app/components/reader/modern-story-player.tsx` (Control Center, Notification overlay, Reset dialog, footer)
- **Perbaikan**:
  - Ubah wrapper AU Modern di `reading-view.tsx` menjadi `flex flex-col min-h-dvh` dengan Engagement Dock rapi di bawah frame HP (tidak `fixed` menutupi tombol HP).
  - Ubah semua teks UI Control Center, Reset dialog, notifikasi, dan footer di `modern-story-player.tsx` menjadi bilingual (`en` default / `id` switch).

---

### B. AU Classic

#### 7. `CLS-01` [Kritis - Web]: Off-by-one slide progress & endpoint progress pakai param URL
- **Lokasi**: `web_app/components/reader/reading-view.tsx` (`handleSaveCarouselProgress`)
- **Akar Masalah**: `ClassicCarouselReader` memanggil `onSaveProgress(idx + 1, pct)` (1-based), lalu `handleSaveCarouselProgress` menambahkan `+ 1` lagi (`const pageNum = pageIndex + 1`), sehingga posisi simpan meleset +1 slide. Selain itu, endpoint progress memanggil `seriesParam`/`episodeParam` alih-alih `actualSeriesId`/`actualEpisodeId`.
- **Perbaikan**: Gunakan `pageNum = Math.max(1, pageIndex)` (1-based yang benar) dan `last_read_block: Math.max(0, pageIndex - 1)`, serta kirim ke `actualSeriesId` & `actualEpisodeId` dengan `?by=id`.

#### 8. `CLS-02` [Tinggi - Mobile]: Mode Vertikal tidak update counter halaman & progres baca
- **Lokasi**: `frontend/lib/features/reader/screens/reading_screen.dart` (`ListView.builder` pada `_isVerticalReadMode`)
- **Akar Masalah**: `ListView.builder` tidak terhubung ke scroll listener untuk menghitung indeks slide aktif, sehingga label halaman, persentase, dan auto-save progress tidak berjalan saat membaca vertikal.
- **Perbaikan**: Pasang `NotificationListener<ScrollNotification>` pada `ListView.builder` mode vertikal untuk memperbarui `_currentPage`, `_pageIndex`, `_scheduleProgress`, dan `_checkQualifiedCarouselRead` secara halus saat user menggulir.

#### 9. `CLS-03` [Sedang - Web]: Restart bacaan AU Classic tidak mereset progres di server
- **Lokasi**: `web_app/components/reader/reading-view.tsx` (`handleRestartClassicFromTop`)
- **Akar Masalah**: Hanya menghapus `localStorage`, sehingga saat reload halaman, `au-progress` dari server mengembalikan `last_read_block` lama.
- **Perbaikan**: Kirim reset `au-progress` (`last_read_block: 0, progress_percent: 0`) ke server saat user menekan "Ya, Ulangi".

#### 10. `CLS-04` [Rendah - Web]: String hardcoded ID & sisa state per-panel di `ClassicAuRenderer`
- **Lokasi**: `web_app/components/reader/classic-au-renderer.tsx`
- **Perbaikan**: Bersihkan state per-panel yang tidak terpakai dan pastikan teks fallback (`sekarang` / `now`, `Pesan baru masuk...` / `New message...`, `Karakter` / `Character`) bilingual sesuai locale aktif.
