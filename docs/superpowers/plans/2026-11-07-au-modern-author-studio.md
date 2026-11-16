# AU Modern Author Studio Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Lengkapi Author Studio AU Modern di Altverse dengan mengadopsi sistem, fitur, dan flow dari au.jeanverseis.com, dilayani oleh SATU backend Go untuk DUA UI (Flutter app dan Next.js web_app).

**Architecture:** Backend Go adalah satu-satunya pemilik skema dan validasi. Skema AU Modern naik ke `formatVersion 2` secara aditif: struktur baru (`meta`, `device`, `characters`, `apps`, `flow`) ditambahkan ke `phone_config` dan `au_script` yang sudah ada, TANPA menghapus atau mengubah arti key lama. Paket Go `pkg/modernau` menjadi jembatan kompatibilitas dua arah, sehingga player pembaca yang sudah berjalan tetap berfungsi tanpa perubahan.

**Tech Stack:** Go (Gin, GORM, PostgreSQL JSONB, Cloudflare R2), Flutter (Dart, Provider), Next.js (React, TypeScript), flutter_test, Go testing.

---

## Mengapa Dokumen Ini Ada

Tujuannya: membangun Author Studio AU Modern tanpa menebak-nebak, dengan referensi nyata. Referensi sudah dibedah lengkap di `docs/REFERENSI-AU-JEANVERSEIS.md`. Sistem kita juga sudah punya fondasinya. Rencana ini menjembatani keduanya.

**Lingkup yang diambil:** hanya sistem, fitur, dan flow Author Studio AU Modern. Bukan model bisnis mereka, bukan halaman pembaca mereka, bukan endpoint admin mereka.

### Rencana ini adalah gabungan dua sumber

Dokumen ini menggabungkan dua rencana agar tidak bertabrakan:

1. **Rencana backend dan skema** (dari recon `docs/REFERENSI-AU-JEANVERSEIS.md`). Memberi model data `formatVersion 2`, normalizer dua arah, validator server, dan kontrak skema untuk dua UI.
2. **Rencana UI dan player** (dari deep-scrape `player.html` dan `studio_custom.css`). Memberi detail visual: 48 ikon iOS asli, kunci `localStorage` nyata (`au-<id>-r1-device`, `au-<id>-r1-progress-scenes`), alur 5 langkah dengan Scene List dan Story Map, reorder adegan, serta composer chat inline.

Pembagian tugasnya jelas: rencana ini memakai **model data dan validasi dari sumber 1**, dan **detail UI dan perilaku player dari sumber 2**. Jangan kerjakan dua-duanya untuk hal yang sama.

### Yang diadopsi dari rencana UI

- Alur studio **5 langkah** dengan urutan: Story details, Characters, Write story, Apps, Try as reader & Publish.
- **Scene List dan Story Map** sebagai dua tampilan untuk alur cerita.
- **Reorder adegan**: drag-and-drop, tombol naik dan turun, lompat ke urutan `#X`, dan sisipkan adegan di antara dua adegan.
- **Quick Speaker Bar dan Inline Chat Composer**: pilih pengirim sekali ketuk, ketik bubble langsung.
- **Home Screen Layout Manager**: tiga zona (Home screen, Bottom bar, Hidden) dengan pengurutan.
- **Paritas web**: `web_app` mendapat perilaku yang sama, bukan versi terbatas.

### Yang TIDAK diadopsi dari rencana UI

- **Empat tier berbayar (Free, Starter, Creator, Studio) dan kode voucher.** Ini akan bertabrakan dengan sistem kita. Kita sudah punya `author_pro_until`, `AuthorProPackages`, QRIS himstore, dan `author_tier` untuk gamifikasi. Jangan tambah tier baru. Paket tetap satu konsep: Author Pro.
- **Membangun ulang fullscreen, auto-save, dan restart dialog.** Ketiganya sudah jalan di `reading_screen.dart` dan `modern_phone_player.dart`.
- **Mengunduh ikon.** 48 PNG sudah ada.

---

## Kondisi Sistem Kita Saat Ini

Supaya tidak ada yang rusak. Semua di bawah ini SUDAH ADA dan BERJALAN:

| Komponen | Lokasi | Status |
|---|---|---|
| Skema AU di DB | migrasi `000021_add_au_formats_and_author_pro` | `au_type`, `phone_config` JSONB, `characters` JSONB, `au_script` JSONB, `author_pro_until` |
| Model | `backend_golang/models/content.go` | `Series.AuType/PhoneConfig/Characters`, `Episode.AuScript` |
| DTO | `dto/series_dto.go`, `dto/episode_dto.go` | binding `oneof=classic modern` |
| Service | `services/series_service.go`, `services/episode_service.go` | simpan/resolve ke R2, kuota Free vs Pro |
| Storage | `pkg/r2/au_store.go` | `StoreAuDocument`, `ResolveAuDocument`, `DeleteAuDocument` |
| Reader serving | `controllers/reader/reading_controller.go:319` | `attachAuPayload`, `sliceScriptByCheckpoint`, `VerifyPasscode` |
| Flutter studio | `frontend/lib/features/author/screens/modern_studio_screen.dart` | 1247 baris, editor tab, sudah simpan `phone_config` + `au_script` |
| Flutter player | `frontend/lib/features/reader/widgets/modern_phone_player.dart` | 1927 baris, baca `checkpoints`, scene `chat/tweet/narasi/image`, **sudah auto-save via `SharedPreferences`** |
| Flutter reading screen | `frontend/lib/features/reader/screens/reading_screen.dart` | **sudah fullscreen `immersiveSticky`, sudah `PopScope`, sudah dialog "Ulangi dari Awal?"** |
| Web player | `web_app/components/reader/modern-phone-player.tsx` | 32.141 byte, sudah dipakai `web_app/app/read/[seriesId]/[episodeId]/page.tsx:535` |
| Web modern studio | `web_app/app/author/episodes/[id]/modern-studio/page.tsx` | 29.813 byte, tab-based |
| Web classic studio | `web_app/app/author/episodes/[id]/classic-studio/page.tsx` | 527 baris |
| Web studio hub | `web_app/app/author/builder/page.tsx` | 242 baris, hub |
| Aset ikon iOS | `frontend/assets/icons/ios/`, `web_app/public/icons/ios/` | **48 PNG sudah ada** (`ios18_*` dan `ios26_lg_*`), sudah terdaftar di `pubspec.yaml:86` |

### Yang SUDAH selesai dan JANGAN dikerjakan ulang

Ini koreksi penting. Sebagian pekerjaan visual sudah ada:

- `reading_screen.dart` sudah memakai `SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky)` di baris 87, sudah `PopScope` di baris 499, sudah dialog "Ulangi dari Awal?" di baris 147, dan sudah ikon `Icons.restart_alt_rounded` di baris 1112.
- `modern_phone_player.dart` sudah auto-save state (`revealed_messages`, `pin_unlocked`) lewat `SharedPreferences` di baris 658-742, dan sudah punya `resetProgress` di baris 787.
- 48 ikon iOS asli sudah terunduh dan sudah dipakai lewat helper `assetPathFor` di baris 165-177.

Artinya rencana ini **tidak perlu** membangun ulang fullscreen, auto-save, restart dialog, atau mengunduh ikon. Fokusnya di model data, engine alur, wizard studio, dan paritas web.

### Bentuk data yang sudah dipakai (JANGAN diubah artinya)

**`phone_config`** key yang sudah dibaca player:

```
app_status, wallpaper_url, has_passcode, passcode, passcode_length,
story_clock, story_date, passcode_clue, instagram_posts, notes, photos
```

**`au_script`**:

```json
{ "checkpoints": [ { "id": 1, "title": "...", "scenes": [ ... ] } ] }
```

**Tipe scene yang sudah didukung player:** `chat`, `tweet`, `narasi`/`narrative`, `image`.

**Kuota yang sudah ditegakkan server:** Free maks 3 checkpoint, maks 15 scene, tanpa audio panggilan custom. Pro tanpa batas.

---

## Hard Constraints

Dari `CLAUDE.md` dan `DATABASE_GUARD.md`:

1. **DILARANG menghapus database apa pun.** Tidak ada `DROP DATABASE`, `DROP SCHEMA`, `DROP TABLE`, `TRUNCATE`, `migrate fresh`, `migrate reset`.
2. **Semua migrasi bersifat ADDITIVE.** Hanya `CREATE TABLE IF NOT EXISTS`, `ALTER TABLE ... ADD COLUMN IF NOT EXISTS`, `CREATE INDEX IF NOT EXISTS`.
3. **`backend_golang/cmd/migrate_fresh/main.go` dikunci permanen.** Jangan disentuh.
4. **File `*.down.sql` tidak dijalankan.**
5. **R2 untuk dokumen berat.** DB hanya menyimpan pointer `{"r2_key":"...","public_url":"..."}`.
6. **Zero emoji** di `frontend/lib/` dan `DOKUMEN.MD`.
7. **No em-dash** di teks UI. Pakai `-` atau `:`.
8. **Jangan mengubah arti key lama** di `phone_config` dan `au_script`. Tambah, jangan ganti.
9. **Verifikasi:** `cd backend_golang && go test ./...`, `cd frontend && flutter test`, `cd frontend && dart analyze lib`.

**Aturan kerja:** jangan commit tanpa persetujuan eksplisit user. Jangan restart backend user. Jangan deploy. Jangan jalankan migrasi ke DB user.

---

## STATUS TERKINI: UI SUDAH DIKERJAKAN, BACKEND BELUM

Per 7 November 2026, pekerjaan UI sudah dieksekusi lebih dulu daripada backend. Ini fakta yang mengubah urutan kerja.

**Yang sudah dikerjakan (8 file UI, 6.145 baris ditambahkan, belum di-commit):**

| File | Perubahan | Status |
|---|---|---|
| `frontend/lib/features/reader/widgets/modern_phone_player.dart` | +2.118 baris: iOS 26 look, auto-save, call overlay, ending blackout | Sudah |
| `frontend/lib/features/reader/screens/reading_screen.dart` | +436 baris: fullscreen, auto-save AU Klasik + Modern | Sudah |
| `frontend/lib/features/author/screens/modern_studio_screen.dart` | +1.568 baris: wizard, reorder, quick speaker | Sudah |
| `frontend/lib/features/author/screens/classic_studio_screen.dart` | +468 baris: reorder blok | Sudah |
| `web_app/components/reader/modern-phone-player.tsx` | +1.196 baris | Sudah |
| `web_app/app/read/[seriesId]/[episodeId]/page.tsx` | +177 baris | Sudah |
| `web_app/app/author/episodes/[id]/modern-studio/page.tsx` | +1.710 baris | Sudah |
| `web_app/app/author/episodes/[id]/classic-studio/page.tsx` | +111 baris | Sudah |

**Yang BELUM dikerjakan: nol file backend.** `backend_golang/` tidak tersentuh sama sekali.

**Konsekuensinya, dan ini masalah nyata:**

1. UI sudah menulis field baru (`phone_owner`, `city`, `weather_temp`, `weather_cond`, `appearance`, `chat_app`, `x_posts`) ke `phone_config`. Backend menyimpannya apa adanya karena kolomnya JSONB, jadi **tidak error**. Tapi tidak ada yang memvalidasi.
2. UI sudah menambahkan tipe adegan `ending`. Player sudah menanganinya. Backend belum memvalidasinya.
3. `characters` dikirim **dua kali**: sekali di dalam `phone_config` (baris 229) dan sekali sebagai field terpisah (baris 252). Kolom `cnt_series.characters` dan key `phone_config.characters` jadi bisa berbeda. Ini utang yang harus dibersihkan.
4. Auto-save pembaca sudah jalan di klien (`SharedPreferences` dan `localStorage`), tapi **belum tersinkron ke server**. Ganti perangkat berarti progres hilang.
5. Belum ada validasi server. Dokumen rusak bisa tersimpan dan merusak cerita pembaca.

**Verifikasi keamanan yang bagus:** `sanitizePhoneConfig` di `reading_controller.go:351` sudah menghapus `passcode` sebelum dikirim ke pembaca, dan menggantinya dengan `has_passcode` serta `passcode_length`. Pola lama masih aman untuk key lama.

**Catatan penting soal tipe `ending`:** player sudah merendernya lewat `EndingBlackoutPhoneState` di `modern_phone_player.dart:988`, dan Studio sudah menawarkannya lewat `_addSceneDialog('ending', ...)` di `modern_studio_screen.dart:1019`. Yang belum: validator backend. Task 29 dan Task 32 menutup celah itu.

---

## Peta Fase (direvisi)

| Fase | Isi | Status | Risiko | Task |
|---|---|---|---|---|
| **1** | Fondasi kontrak skema `pkg/modernau` | **BELUM** | Nol | 1-7 |
| **2** | Validasi server | **BELUM** | Nol | 8 |
| **3** | Integrasi backend + migrasi aditif | **BELUM** | Sedang | 9-15 |
| 4 | Studio Flutter | SUDAH | - | 16-21 |
| 5 | Studio Web | SUDAH | - | 22-23 |
| 6 | Player dan paritas | SUDAH | - | 24-27 |
| **7** | Rekonsiliasi, validasi, sinkronisasi | **BELUM** | Sedang | 29-34 |
| - | Verifikasi menyeluruh | - | - | 35 |

**Urutan kerja yang benar sekarang:**

1. **Fase 1 dan 2** (task 1-8). Murni paket Go baru di `pkg/modernau`. Nol risiko, tidak menyentuh file yang berjalan. Kerjakan lebih dulu karena paket ini yang mendefinisikan bentuk dokumen.
2. **Fase 3** (task 9-15). Integrasi ke service, migrasi aditif, jalur baca, endpoint kontrak.
3. **Fase 7** (task 29-34). Rekonsiliasi dengan UI yang sudah jalan, validasi, dan sinkronisasi progres baca.
4. **Task 35** verifikasi menyeluruh.

Fase 4, 5, dan 6 sudah dikerjakan. Task-nya tetap ada sebagai **dokumentasi dan daftar verifikasi**, bukan pekerjaan baru. Baca saja untuk memastikan tidak ada yang terlewat.

**Kenapa Fase 1 dan 2 tetap harus dulu meski UI sudah jalan:** paket `pkg/modernau` yang mendefinisikan bentuk dokumen. Tanpa itu, backend tidak punya acuan untuk memvalidasi apa yang sudah dikirim UI. Sekarang `phone_config` menerima apa pun tanpa pemeriksaan karena kolomnya JSONB.

**Kenapa Fase 7 tidak boleh dilewati:** UI sudah menulis 7 key baru yang belum dikenali paket `modernau`, mengirim `characters` dua kali, dan menyimpan progres baca hanya di perangkat. Ketiganya masalah nyata yang baru terlihat setelah UI dikerjakan.

---

## Keputusan Arsitektur

### K1. Satu backend, dua UI

Backend Go tetap satu-satunya pemilik logika. Kedua UI:

- mengambil kontrak skema lewat `GET /api/v1/author/au/schema`
- menyimpan lewat endpoint yang sudah ada (`author/series/:id`, `author/episodes/:id`)
- menampilkan pesan validasi yang dikembalikan server

**Konsekuensi:** tidak ada aturan AU Modern yang ditulis dua kali sebagai sumber kebenaran. TypeScript dan Dart boleh punya cerminan untuk umpan balik cepat, tapi server yang memutuskan.

### K2. Naik versi secara aditif

`au_script` dan `phone_config` menyimpan objek dengan field baru `"format_version": 2`. Key lama tetap ada dan tetap bermakna. Player lama tetap jalan.

### K3. Normalizer dua arah di Go

Paket `pkg/modernau` menyediakan:

- `NormalizeToV2(raw, kind)` - terima v1 atau v2, selalu keluarkan v2
- `ProjectToV1View(raw, kind)` - keluarkan bentuk datar yang dibaca player lama, tanpa passcode

Ini satu-satunya titik yang menjaga kompatibilitas.

### K4. Kosakata sama dengan referensi

Kita pakai nama `meta`, `device`, `characters`, `apps`, `flow` persis seperti referensi. Dokumen referensi jadi langsung berlaku sebagai spesifikasi.

---

## Struktur File

**Dibuat:**

- `backend_golang/pkg/modernau/schema.go` - tipe skema v2
- `backend_golang/pkg/modernau/normalize.go` - v1 ke v2
- `backend_golang/pkg/modernau/project.go` - v2 ke v1 view
- `backend_golang/pkg/modernau/validate.go` - validator
- `backend_golang/controllers/author/au_schema_controller.go` - kontrak skema
- `backend_golang/migrations/000022_extend_au_modern_studio.up.sql` (aditif)
- `frontend/lib/features/author/models/au_modern_schema.dart`
- `frontend/lib/features/author/widgets/au_device_editor.dart`
- `frontend/lib/features/author/widgets/au_home_screen_editor.dart`
- `frontend/lib/features/author/widgets/au_flow_editor.dart`
- `frontend/lib/features/reader/widgets/modern_player_flow.dart`
- `web_app/lib/au-schema.ts`
- `web_app/components/reader/modern-player-flow.ts` (runtime alur untuk web, cerminan Dart)
- `web_app/components/studio/au-device-panel.tsx`
- `web_app/components/studio/au-home-screen-panel.tsx`
- `web_app/components/studio/au-flow-panel.tsx`

**Dimodifikasi:**

- `backend_golang/models/content.go`, `dto/series_dto.go`
- `backend_golang/services/series_service.go`, `services/episode_service.go`
- `backend_golang/controllers/reader/reading_controller.go`
- `backend_golang/controllers/handler.go`, `routes/api.go`
- `frontend/lib/core/constants/api_endpoints.dart`
- `frontend/lib/features/author/screens/modern_studio_screen.dart`
- `frontend/lib/features/reader/widgets/modern_phone_player.dart`
- `frontend/lib/features/author/screens/classic_studio_screen.dart` (tambah reorder saja)
- `web_app/app/author/builder/page.tsx`
- `web_app/app/author/episodes/[id]/modern-studio/page.tsx` (perluas, jangan ganti)
- `web_app/app/author/episodes/[id]/classic-studio/page.tsx` (tambah reorder saja)
- `web_app/components/reader/modern-phone-player.tsx`
- `web_app/app/read/[seriesId]/[episodeId]/page.tsx`

---

# FASE 1: FONDASI KONTRAK SKEMA

Fase ini murni paket Go baru. Tidak menyentuh apa pun yang berjalan.

---

### Task 1: Skeleton paket modernau

**Files:**
- Create: `backend_golang/pkg/modernau/schema.go`
- Test: `backend_golang/pkg/modernau/schema_test.go`

**Step 1: Write the failing test**

```go
package modernau

import "testing"

func TestCurrentFormatVersion(t *testing.T) {
	if CurrentFormatVersion != 2 {
		t.Fatalf("CurrentFormatVersion = %d, want 2", CurrentFormatVersion)
	}
}

func TestDocKinds(t *testing.T) {
	if KindScript != "script" || KindPhone != "phone" {
		t.Fatalf("unexpected kinds: %q %q", KindScript, KindPhone)
	}
}
```

**Step 2: Run test to verify it fails**

Run: `cd backend_golang && go test ./pkg/modernau/ -run TestCurrentFormatVersion -v`
Expected: FAIL, "undefined: CurrentFormatVersion"

**Step 3: Write minimal implementation**

```go
// Package modernau mendefinisikan skema dokumen AU Modern (formatVersion 2),
// normalisasi dari versi lama, validasi, dan proyeksi untuk pembaca.
//
// Paket ini adalah satu-satunya sumber kebenaran bentuk dokumen AU Modern,
// dipakai baik oleh jalur author (studio) maupun jalur pembaca (player).
package modernau

// CurrentFormatVersion adalah versi skema yang ditulis untuk dokumen baru.
const CurrentFormatVersion = 2

// Jenis dokumen AU Modern yang disimpan di R2.
const (
	KindScript = "script" // disimpan di cnt_episodes.au_script
	KindPhone  = "phone"  // disimpan di cnt_series.phone_config
)
```

**Step 4: Run test to verify it passes**

Run: `cd backend_golang && go test ./pkg/modernau/ -v`
Expected: PASS

**Step 5: Commit**

```bash
git add backend_golang/pkg/modernau/
git commit -m "feat(au): scaffold modernau schema package"
```

---

### Task 2: Tipe device dan home screen

**Files:**
- Modify: `backend_golang/pkg/modernau/schema.go`
- Test: `backend_golang/pkg/modernau/schema_test.go`

**Step 1: Write the failing test**

```go
import (
	"encoding/json"
	"strings"
	"testing"
)

func TestDeviceOmitsEmptyFields(t *testing.T) {
	d := Device{Name: "HP Minji", StartMinute: 1007}
	b, err := json.Marshal(d)
	if err != nil {
		t.Fatal(err)
	}
	s := string(b)
	if !strings.Contains(s, `"name":"HP Minji"`) {
		t.Fatalf("name missing: %s", s)
	}
	if !strings.Contains(s, `"start_minute":1007`) {
		t.Fatalf("start_minute missing: %s", s)
	}
	if strings.Contains(s, `"passcode"`) {
		t.Fatalf("empty passcode should be omitted: %s", s)
	}
}

func TestHomeScreenShape(t *testing.T) {
	d := Device{HomeScreen: &HomeScreen{
		Apps:    []string{"notes", "photos"},
		Dock:    []string{"phone", "chat"},
		Widgets: []string{"calendar"},
	}}
	b, _ := json.Marshal(d)
	s := string(b)
	for _, want := range []string{`"apps":["notes","photos"]`, `"dock":["phone","chat"]`, `"widgets":["calendar"]`} {
		if !strings.Contains(s, want) {
			t.Fatalf("missing %s in %s", want, s)
		}
	}
}
```

**Step 2: Run test to verify it fails**

Run: `cd backend_golang && go test ./pkg/modernau/ -run TestDevice -v`
Expected: FAIL, "undefined: Device"

**Step 3: Write minimal implementation**

Append ke `schema.go`:

```go
// Device adalah konfigurasi ponsel yang dibaca pembaca. Semua field opsional;
// yang kosong tidak ikut diserialisasi supaya dokumen tetap ringan.
type Device struct {
	Name         string         `json:"name,omitempty"`
	PageTitle    string         `json:"page_title,omitempty"`
	Frame        string         `json:"frame,omitempty"`      // iphone | android
	Appearance   string         `json:"appearance,omitempty"` // light | dark
	FontFamily   string         `json:"font_family,omitempty"`
	StartDate    string         `json:"start_date,omitempty"`  // YYYY-MM-DD
	StartMinute  int            `json:"start_minute,omitempty"` // 0-1439
	Passcode     string         `json:"passcode,omitempty"`
	PasscodeClue string         `json:"passcode_clue,omitempty"`
	Wallpapers   []string       `json:"wallpapers,omitempty"`
	Unread       map[string]int `json:"unread,omitempty"`
	HomeScreen   *HomeScreen    `json:"home_screen,omitempty"`
}

// HomeScreen menyusun ikon di layar utama, bottom bar, dan widget.
// Menyembunyikan ikon tidak menghapus isinya.
type HomeScreen struct {
	Apps    []string `json:"apps,omitempty"`
	Dock    []string `json:"dock,omitempty"`
	Widgets []string `json:"widgets,omitempty"`
	Hidden  []string `json:"hidden,omitempty"`
}
```

**Step 4: Run test to verify it passes**

Run: `cd backend_golang && go test ./pkg/modernau/ -v`
Expected: PASS

**Step 5: Commit**

```bash
git add backend_golang/pkg/modernau/
git commit -m "feat(au): add device and home screen schema types"
```

---

### Task 3: Tipe meta, characters, dan engine alur

**Files:**
- Modify: `backend_golang/pkg/modernau/schema.go`
- Test: `backend_golang/pkg/modernau/schema_test.go`

**Step 1: Write the failing test**

```go
func TestSceneShape(t *testing.T) {
	sc := Scene{
		ID:       "home",
		Type:     SceneChoice,
		Title:    "01 - Bukan tamu",
		Contact:  "Hanni",
		Next:     "remember",
		Messages: []Line{{Text: "min", Sender: SenderThem}},
		Choices: []Choice{{
			Text:      "aku jemput sekarang",
			To:        "remember",
			Responses: []Line{{Text: "iya", Sender: SenderThem}},
		}},
	}
	b, _ := json.Marshal(sc)
	s := string(b)
	for _, want := range []string{`"type":"choice"`, `"to":"remember"`, `"sender":"them"`, `"choices":[`} {
		if !strings.Contains(s, want) {
			t.Fatalf("missing %s in %s", want, s)
		}
	}
}

func TestSceneTypeConstants(t *testing.T) {
	got := []string{SceneChoice, SceneCall, ScenePhoto, SceneChat, SceneTweet, SceneNarrative, SceneImage}
	want := []string{"choice", "call", "photo", "chat", "tweet", "narasi", "image"}
	for i := range want {
		if got[i] != want[i] {
			t.Fatalf("scene type %d = %q, want %q", i, got[i], want[i])
		}
	}
}
```

**Step 2: Run test to verify it fails**

Run: `cd backend_golang && go test ./pkg/modernau/ -run TestScene -v`
Expected: FAIL, "undefined: Scene"

**Step 3: Write minimal implementation**

Append ke `schema.go`:

```go
// Meta adalah identitas cerita. ID internal dipakai untuk save pembaca dan
// sengaja dipisah dari slug publik agar alamat publik bisa berubah tanpa
// merusak progres pembaca.
type Meta struct {
	ID          string `json:"id,omitempty"`
	Title       string `json:"title,omitempty"`
	City        string `json:"city,omitempty"`
	District    string `json:"district,omitempty"`
	Description string `json:"description,omitempty"`
}

// Character adalah satu tokoh dalam cerita.
type Character struct {
	ID     string `json:"id"`
	Name   string `json:"name"`
	Avatar string `json:"avatar,omitempty"`
	Bio    string `json:"bio,omitempty"`
}

// Characters menyimpan seluruh pemain. Display memisahkan id internal dari
// nama tampil supaya penulis bisa mengganti nama tanpa merusak referensi.
type Characters struct {
	Owner     *Character        `json:"owner,omitempty"`
	Companion *Character        `json:"companion,omitempty"`
	People    []Character       `json:"people,omitempty"`
	Display   map[string]string `json:"display,omitempty"`
	Groups    map[string]int    `json:"groups,omitempty"`
}

// Tipe adegan. Empat terakhir sudah dipakai player kita dan wajib tetap
// didukung; tiga pertama adalah kosakata baru dari referensi.
const (
	SceneChoice    = "choice"
	SceneCall      = "call"
	ScenePhoto     = "photo"
	SceneChat      = "chat"
	SceneTweet     = "tweet"
	SceneNarrative = "narasi"
	SceneImage     = "image"
)

// Pengirim pesan di dalam adegan.
const (
	SenderMe   = "me"
	SenderThem = "them"
)

// Line adalah satu pesan dalam adegan.
type Line struct {
	Text   string `json:"text"`
	Sender string `json:"sender"`
}

// Choice adalah satu cabang pilihan pembaca. Point disediakan untuk penentuan
// ending berbasis akumulasi poin; biarkan 0 bila tidak dipakai.
type Choice struct {
	Text      string `json:"text"`
	To        string `json:"to"`
	Point     int    `json:"point,omitempty"`
	Responses []Line `json:"responses,omitempty"`
}

// Scene adalah satu adegan. Type menentukan mana field yang bermakna.
type Scene struct {
	ID       string   `json:"id"`
	Type     string   `json:"type"`
	Title    string   `json:"title,omitempty"`
	Contact  string   `json:"contact,omitempty"`
	Next     string   `json:"next,omitempty"`
	Photo    string   `json:"photo,omitempty"`
	Messages []Line   `json:"messages,omitempty"`
	Choices  []Choice `json:"choices,omitempty"`
}

// Ending adalah satu akhir cerita.
type Ending struct {
	Title   string     `json:"title,omitempty"`
	Summary string     `json:"summary,omitempty"`
	Lines   [][]string `json:"lines,omitempty"`
}

// Flow adalah mesin alur. Start menunjuk id adegan pertama.
type Flow struct {
	Start              string            `json:"start,omitempty"`
	Scenes             []Scene           `json:"scenes,omitempty"`
	Endings            map[string]Ending `json:"endings,omitempty"`
	Playback           string            `json:"playback,omitempty"`
	SingleEnding       bool              `json:"single_ending,omitempty"`
	EndingThreshold    int               `json:"ending_threshold,omitempty"`
	EndingPresentation string            `json:"ending_presentation,omitempty"`
}
```

**Step 4: Run test to verify it passes**

Run: `cd backend_golang && go test ./pkg/modernau/ -v`
Expected: PASS

**Step 5: Commit**

```bash
git add backend_golang/pkg/modernau/
git commit -m "feat(au): add meta, characters and flow engine types"
```

---

### Task 4: Dokumen root script dan phone

**Files:**
- Modify: `backend_golang/pkg/modernau/schema.go`
- Test: `backend_golang/pkg/modernau/schema_test.go`

**Step 1: Write the failing test**

```go
func TestScriptDocRoot(t *testing.T) {
	doc := ScriptDoc{
		FormatVersion: CurrentFormatVersion,
		Revision:      1,
		Flow:          &Flow{Start: "home", Scenes: []Scene{{ID: "home", Type: SceneChoice}}},
	}
	b, err := json.Marshal(doc)
	if err != nil {
		t.Fatal(err)
	}
	s := string(b)
	if !strings.Contains(s, `"format_version":2`) {
		t.Fatalf("format_version missing: %s", s)
	}
	if !strings.Contains(s, `"flow":{`) {
		t.Fatalf("flow missing: %s", s)
	}
}

func TestPhoneDocRoot(t *testing.T) {
	doc := PhoneDoc{
		FormatVersion: CurrentFormatVersion,
		Meta:          &Meta{Title: "Easy Template"},
		Device:        &Device{Name: "HP Minji"},
	}
	b, _ := json.Marshal(doc)
	s := string(b)
	for _, want := range []string{`"meta":{`, `"device":{`, `"format_version":2`} {
		if !strings.Contains(s, want) {
			t.Fatalf("missing %s in %s", want, s)
		}
	}
}
```

**Step 2: Run test to verify it fails**

Run: `cd backend_golang && go test ./pkg/modernau/ -run TestScriptDoc -v`
Expected: FAIL, "undefined: ScriptDoc"

**Step 3: Write minimal implementation**

Append ke `schema.go`:

```go
// ScriptDoc adalah dokumen naskah per episode, disimpan di
// cnt_episodes.au_script. Flow adalah mesin alurnya.
type ScriptDoc struct {
	FormatVersion int   `json:"format_version"`
	Revision      int   `json:"revision,omitempty"`
	Flow          *Flow `json:"flow,omitempty"`

	// Checkpoints dipertahankan untuk kompatibilitas dengan dokumen lama dan
	// dengan player yang sudah berjalan. Dokumen baru sebaiknya memakai Flow.
	Checkpoints []Checkpoint `json:"checkpoints,omitempty"`

	// Payload aplikasi opsional pada level episode.
	InstagramPosts []any `json:"instagram_posts,omitempty"`
	Notes          []any `json:"notes,omitempty"`
	Photos         []any `json:"photos,omitempty"`
}

// Checkpoint adalah unit pemotongan progresif untuk player lama.
type Checkpoint struct {
	ID     int     `json:"id"`
	Title  string  `json:"title,omitempty"`
	Scenes []Scene `json:"scenes,omitempty"`
}

// PhoneDoc adalah dokumen konfigurasi ponsel per serial, disimpan di
// cnt_series.phone_config. Berisi passcode, jadi TIDAK PERNAH dikirim utuh
// ke klien pembaca.
type PhoneDoc struct {
	FormatVersion int         `json:"format_version"`
	Revision      int         `json:"revision,omitempty"`
	Meta          *Meta       `json:"meta,omitempty"`
	Device        *Device     `json:"device,omitempty"`
	Characters    *Characters `json:"characters,omitempty"`
	Apps          *Apps       `json:"apps,omitempty"`
}
```

**Step 4: Run test to verify it passes**

Run: `cd backend_golang && go test ./pkg/modernau/ -v`
Expected: PASS

**Step 5: Commit**

```bash
git add backend_golang/pkg/modernau/
git commit -m "feat(au): add script and phone document roots"
```

---

### Task 5: Tipe apps dan katalog aplikasi

**Files:**
- Modify: `backend_golang/pkg/modernau/schema.go`
- Test: `backend_golang/pkg/modernau/schema_test.go`

**Step 1: Write the failing test**

```go
func TestAppsShape(t *testing.T) {
	a := Apps{
		Chat: &ChatApp{
			App:         "whatsapp",
			Today:       []Line{{Text: "hai", Sender: SenderThem}},
			MediaLabels: map[string]string{"[Foto pertama]": "assets/a.jpg"},
		},
		Notes: []any{map[string]any{"title": "Foto pertama"}},
	}
	b, _ := json.Marshal(a)
	s := string(b)
	for _, want := range []string{`"chat":{`, `"notes":[`, `"[Foto pertama]":"assets/a.jpg"`} {
		if !strings.Contains(s, want) {
			t.Fatalf("missing %s in %s", want, s)
		}
	}
}

func TestKnownAppsCatalogComplete(t *testing.T) {
	want := []string{
		"chat", "mail", "maps", "clock", "music", "notes", "phone", "camera",
		"photos", "social", "browser", "weather", "calendar", "instagram",
	}
	if len(KnownApps) != len(want) {
		t.Fatalf("KnownApps has %d entries, want %d", len(KnownApps), len(want))
	}
	for _, k := range want {
		if _, ok := KnownApps[k]; !ok {
			t.Fatalf("app %q missing from KnownApps", k)
		}
	}
}
```

**Step 2: Run test to verify it fails**

Run: `cd backend_golang && go test ./pkg/modernau/ -run TestApps -v`
Expected: FAIL, "undefined: Apps"

**Step 3: Write minimal implementation**

Append ke `schema.go`:

```go
// KnownApps adalah katalog id aplikasi yang dikenali studio. Nama ini dipakai
// kedua UI untuk menyusun daftar pilihan ikon.
var KnownApps = map[string]string{
	"chat":      "Chat",
	"mail":      "Mail",
	"maps":      "Maps",
	"clock":     "Clock",
	"music":     "Music",
	"notes":     "Notes",
	"phone":     "Phone",
	"camera":    "Camera",
	"photos":    "Photos",
	"social":    "X",
	"browser":   "Safari",
	"weather":   "Weather",
	"calendar":  "Calendar",
	"instagram": "Instagram",
}

// Apps menampung konten tiap aplikasi. Semua opsional; yang kosong dianggap
// tidak dipakai cerita ini.
type Apps struct {
	Chat      *ChatApp       `json:"chat,omitempty"`
	Mail      []any          `json:"mail,omitempty"`
	Maps      *MapsApp       `json:"maps,omitempty"`
	Clock     *ClockApp      `json:"clock,omitempty"`
	Music     *MusicApp      `json:"music,omitempty"`
	Notes     []any          `json:"notes,omitempty"`
	Phone     *PhoneApp      `json:"phone,omitempty"`
	Camera    *CameraApp     `json:"camera,omitempty"`
	Photos    *PhotosApp     `json:"photos,omitempty"`
	Social    *SocialApp     `json:"social,omitempty"`
	Browser   *BrowserApp    `json:"browser,omitempty"`
	Weather   *WeatherApp    `json:"weather,omitempty"`
	Calendar  map[string]any `json:"calendar,omitempty"`
	Instagram *InstagramApp  `json:"instagram,omitempty"`
}

// ChatApp adalah aplikasi pesan. MediaLabels memetakan label dalam kurung
// siku di dialog ke path aset, sehingga penulis cukup menulis labelnya saja.
type ChatApp struct {
	App           string            `json:"app,omitempty"`
	Today         []Line            `json:"today,omitempty"`
	History       []Line            `json:"history,omitempty"`
	MediaLabels   map[string]string `json:"media_labels,omitempty"`
	Conversations map[string][]Line `json:"conversations,omitempty"`
}

// MapsApp menyimpan tempat favorit dan riwayat kunjungan.
type MapsApp struct {
	Places  []any `json:"places,omitempty"`
	Recents []any `json:"recents,omitempty"`
}

// ClockApp menyimpan alarm dan jam dunia.
type ClockApp struct {
	Alarms      []any `json:"alarms,omitempty"`
	WorldClocks []any `json:"world_clocks,omitempty"`
}

// MusicApp menyimpan daftar lagu dan catatan personal.
type MusicApp struct {
	Title       string `json:"title,omitempty"`
	Note        string `json:"note,omitempty"`
	PlaylistURL string `json:"playlist_url,omitempty"`
	Tracks      []any  `json:"tracks,omitempty"`
}

// PhoneApp menyimpan perilaku panggilan: sibuk, ditolak, dan pesan setelahnya.
type PhoneApp struct {
	Calls    []any          `json:"calls,omitempty"`
	Busy     []string       `json:"busy,omitempty"`
	Declined []string       `json:"declined,omitempty"`
	After    [][]string     `json:"after,omitempty"`
	Other    map[string]any `json:"other,omitempty"`
}

// CameraApp menyimpan foto dan video yang bisa ditemukan pembaca.
type CameraApp struct {
	Photo      string `json:"photo,omitempty"`
	VideoAsset string `json:"video_asset,omitempty"`
	VideoID    string `json:"video_id,omitempty"`
	Start      int    `json:"start,omitempty"`
}

// PhotosApp menyimpan album galeri.
type PhotosApp struct {
	Sections   []any `json:"sections,omitempty"`
	SavedStory any   `json:"saved_story,omitempty"`
}

// SocialApp adalah aplikasi X: profil, post, dan pesan.
type SocialApp struct {
	Self          string `json:"self,omitempty"`
	Posts         []any  `json:"posts,omitempty"`
	Profiles      []any  `json:"profiles,omitempty"`
	Messages      []any  `json:"messages,omitempty"`
	LinkedPosts   []any  `json:"linked_posts,omitempty"`
	Notifications []any  `json:"notifications,omitempty"`
}

// BrowserApp menyimpan artikel dan riwayat pencarian.
type BrowserApp struct {
	Articles []any    `json:"articles,omitempty"`
	Searches []string `json:"searches,omitempty"`
}

// WeatherApp menyimpan cuaca yang dikendalikan penulis, bukan cuaca nyata.
type WeatherApp struct {
	City          string `json:"city,omitempty"`
	Condition     string `json:"condition,omitempty"`
	Temperature   int    `json:"temperature,omitempty"`
	FeelsLike     int    `json:"feels_like,omitempty"`
	Humidity      int    `json:"humidity,omitempty"`
	Wind          int    `json:"wind,omitempty"`
	UV            int    `json:"uv,omitempty"`
	High          int    `json:"high,omitempty"`
	Low           int    `json:"low,omitempty"`
	Sunrise       string `json:"sunrise,omitempty"`
	Sunset        string `json:"sunset,omitempty"`
	Summary       string `json:"summary,omitempty"`
	Precipitation int    `json:"precipitation,omitempty"`
	Daily         []any  `json:"daily,omitempty"`
	Hourly        []any  `json:"hourly,omitempty"`
}

// InstagramApp adalah etalase karakter: profil, post, reels, dan stories.
type InstagramApp struct {
	Username  string `json:"username,omitempty"`
	Name      string `json:"name,omitempty"`
	Bio       string `json:"bio,omitempty"`
	Avatar    string `json:"avatar,omitempty"`
	Followers int    `json:"followers,omitempty"`
	Following int    `json:"following,omitempty"`
	Posts     []any  `json:"posts,omitempty"`
	Reels     []any  `json:"reels,omitempty"`
	Stories   []any  `json:"stories,omitempty"`
}
```

**Step 4: Run test to verify it passes**

Run: `cd backend_golang && go test ./pkg/modernau/ -v`
Expected: PASS

**Step 5: Commit**

```bash
git add backend_golang/pkg/modernau/
git commit -m "feat(au): add app catalog schema types"
```

---

### Task 6: Normalizer v1 ke v2

Task terpenting di Fase 1. Inilah yang membuat dokumen lama tetap hidup.

**Files:**
- Create: `backend_golang/pkg/modernau/normalize.go`
- Create: `backend_golang/pkg/modernau/normalize_test.go`

**Step 1: Write the failing test**

```go
package modernau

import (
	"encoding/json"
	"testing"
)

func TestNormalizePhoneV1ToV2(t *testing.T) {
	v1 := `{
		"wallpaper_url": "assets/wall.svg",
		"story_clock": "23:15",
		"story_date": "2026-10-22",
		"passcode": "1212",
		"passcode_clue": "lihat bio",
		"app_status": {"notes": "active"},
		"notes": [{"title": "Foto pertama"}],
		"instagram_posts": [{"caption": "hai"}]
	}`

	out, err := NormalizeToV2(v1, KindPhone)
	if err != nil {
		t.Fatal(err)
	}

	var doc PhoneDoc
	if err := json.Unmarshal([]byte(out), &doc); err != nil {
		t.Fatalf("output is not valid PhoneDoc: %v", err)
	}
	if doc.FormatVersion != CurrentFormatVersion {
		t.Fatalf("format_version = %d, want %d", doc.FormatVersion, CurrentFormatVersion)
	}
	if doc.Device == nil {
		t.Fatal("device missing")
	}
	if len(doc.Device.Wallpapers) != 1 || doc.Device.Wallpapers[0] != "assets/wall.svg" {
		t.Fatalf("wallpapers = %v", doc.Device.Wallpapers)
	}
	if doc.Device.Passcode != "1212" {
		t.Fatalf("passcode = %q", doc.Device.Passcode)
	}
	if doc.Device.PasscodeClue != "lihat bio" {
		t.Fatalf("passcode_clue = %q", doc.Device.PasscodeClue)
	}
	if doc.Device.StartMinute != 1395 {
		t.Fatalf("start_minute = %d, want 1395 (23:15)", doc.Device.StartMinute)
	}
	if doc.Apps == nil || doc.Apps.Notes == nil {
		t.Fatal("notes not migrated into apps")
	}
	if doc.Apps.Instagram == nil || len(doc.Apps.Instagram.Posts) != 1 {
		t.Fatal("instagram_posts not migrated")
	}
}

func TestNormalizePhoneIsIdempotent(t *testing.T) {
	v1 := `{"passcode":"1212","story_clock":"09:41"}`
	once, err := NormalizeToV2(v1, KindPhone)
	if err != nil {
		t.Fatal(err)
	}
	twice, err := NormalizeToV2(once, KindPhone)
	if err != nil {
		t.Fatal(err)
	}
	if once != twice {
		t.Fatalf("normalize not idempotent:\n once=%s\n twice=%s", once, twice)
	}
}

func TestNormalizeEmptyReturnsVersionedDoc(t *testing.T) {
	for _, kind := range []string{KindPhone, KindScript} {
		out, err := NormalizeToV2("", kind)
		if err != nil {
			t.Fatal(err)
		}
		var probe struct {
			FormatVersion int `json:"format_version"`
		}
		if err := json.Unmarshal([]byte(out), &probe); err != nil {
			t.Fatalf("%s: %v", kind, err)
		}
		if probe.FormatVersion != CurrentFormatVersion {
			t.Fatalf("%s: format_version = %d", kind, probe.FormatVersion)
		}
	}
}

func TestNormalizeRejectsInvalidJSON(t *testing.T) {
	if _, err := NormalizeToV2("{not json", KindPhone); err == nil {
		t.Fatal("expected error for invalid JSON")
	}
	if _, err := NormalizeToV2("[1,2,3]", KindPhone); err == nil {
		t.Fatal("expected error for non-object JSON")
	}
}

func TestNormalizeScriptPreservesCheckpoints(t *testing.T) {
	v1 := `{"checkpoints":[{"id":1,"title":"CP1","scenes":[{"id":"s1","type":"chat"}]}]}`
	out, err := NormalizeToV2(v1, KindScript)
	if err != nil {
		t.Fatal(err)
	}
	var doc ScriptDoc
	if err := json.Unmarshal([]byte(out), &doc); err != nil {
		t.Fatal(err)
	}
	if doc.FormatVersion != CurrentFormatVersion {
		t.Fatalf("format_version = %d", doc.FormatVersion)
	}
	if len(doc.Checkpoints) != 1 || doc.Checkpoints[0].Title != "CP1" {
		t.Fatalf("checkpoints not preserved: %+v", doc.Checkpoints)
	}
	if doc.Checkpoints[0].Scenes[0].Type != SceneChat {
		t.Fatalf("scene type lost: %+v", doc.Checkpoints[0].Scenes)
	}
}
```

**Step 2: Run test to verify it fails**

Run: `cd backend_golang && go test ./pkg/modernau/ -run TestNormalize -v`
Expected: FAIL, "undefined: NormalizeToV2"

**Step 3: Write minimal implementation**

```go
package modernau

import (
	"encoding/json"
	"strconv"
	"strings"

	"aureader/backend/errorhandler"
)

// NormalizeToV2 menerima dokumen AU Modern versi berapa pun, termasuk string
// kosong, dan mengembalikan JSON pada CurrentFormatVersion. Fungsi ini
// idempoten: menormalisasi dokumen yang sudah v2 tidak mengubahnya.
//
// Ini satu-satunya jembatan kompatibilitas. Jalur author memakainya saat
// menyimpan, sehingga dokumen lama ikut naik versi tanpa migrasi manual.
func NormalizeToV2(raw string, kind string) (string, error) {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return emptyDoc(kind)
	}

	var probe map[string]any
	if err := json.Unmarshal([]byte(trimmed), &probe); err != nil {
		return "", errorhandler.NewValidation("Dokumen AU Modern bukan format yang dikenali.")
	}

	if v, ok := probe["format_version"]; ok && toInt(v) == CurrentFormatVersion {
		return trimmed, nil // sudah v2, jangan diubah
	}

	switch kind {
	case KindPhone:
		return normalizePhone(probe)
	case KindScript:
		return normalizeScript(probe)
	default:
		return "", errorhandler.NewValidation("Jenis dokumen AU Modern tidak dikenal.")
	}
}

func emptyDoc(kind string) (string, error) {
	switch kind {
	case KindPhone:
		return marshalDoc(PhoneDoc{FormatVersion: CurrentFormatVersion})
	case KindScript:
		return marshalDoc(ScriptDoc{FormatVersion: CurrentFormatVersion})
	default:
		return "", errorhandler.NewValidation("Jenis dokumen AU Modern tidak dikenal.")
	}
}

func marshalDoc(v any) (string, error) {
	b, err := json.Marshal(v)
	if err != nil {
		return "", err
	}
	return string(b), nil
}

func normalizePhone(p map[string]any) (string, error) {
	doc := PhoneDoc{FormatVersion: CurrentFormatVersion, Revision: toInt(p["revision"])}

	dev := &Device{
		Name:         str(p["device_name"]),
		PageTitle:    str(p["page_title"]),
		StartDate:    str(p["story_date"]),
		Passcode:     str(p["passcode"]),
		PasscodeClue: str(p["passcode_clue"]),
		Frame:        str(p["frame"]),
		Appearance:   str(p["appearance"]),
		FontFamily:   str(p["font_family"]),
	}
	if w := str(p["wallpaper_url"]); w != "" {
		dev.Wallpapers = []string{w}
	}
	if clock := str(p["story_clock"]); clock != "" {
		dev.StartMinute = clockToMinute(clock)
	}
	if hs, ok := p["home_screen"].(map[string]any); ok {
		dev.HomeScreen = &HomeScreen{
			Apps:    strSlice(hs["apps"]),
			Dock:    strSlice(hs["dock"]),
			Widgets: strSlice(hs["widgets"]),
			Hidden:  strSlice(hs["hidden"]),
		}
	}
	if unread, ok := p["unread"].(map[string]any); ok && len(unread) > 0 {
		m := make(map[string]int, len(unread))
		for k, v := range unread {
			m[k] = toInt(v)
		}
		dev.Unread = m
	}
	doc.Device = dev

	apps := &Apps{}
	if v, ok := p["notes"].([]any); ok && len(v) > 0 {
		apps.Notes = v
	}
	if v, ok := p["photos"].([]any); ok && len(v) > 0 {
		apps.Photos = &PhotosApp{Sections: v}
	}
	if v, ok := p["instagram_posts"].([]any); ok && len(v) > 0 {
		apps.Instagram = &InstagramApp{Posts: v}
	}
	if v, ok := p["chat"].(map[string]any); ok {
		apps.Chat = decodeChat(v)
	}
	doc.Apps = apps

	if v, ok := p["meta"].(map[string]any); ok {
		doc.Meta = &Meta{
			ID:          str(v["id"]),
			Title:       str(v["title"]),
			City:        str(v["city"]),
			District:    str(v["district"]),
			Description: str(v["description"]),
		}
	}
	if v, ok := p["characters"]; ok && v != nil {
		if c, err := decodeCharacters(v); err == nil {
			doc.Characters = c
		}
	}
	return marshalDoc(doc)
}

func normalizeScript(p map[string]any) (string, error) {
	doc := ScriptDoc{FormatVersion: CurrentFormatVersion, Revision: toInt(p["revision"])}

	if cps, ok := p["checkpoints"].([]any); ok {
		for _, c := range cps {
			cm, ok := c.(map[string]any)
			if !ok {
				continue
			}
			cp := Checkpoint{ID: toInt(cm["id"]), Title: str(cm["title"])}
			if scenes, ok := cm["scenes"].([]any); ok {
				for _, sc := range scenes {
					if sm, ok := sc.(map[string]any); ok {
						cp.Scenes = append(cp.Scenes, decodeScene(sm))
					}
				}
			}
			doc.Checkpoints = append(doc.Checkpoints, cp)
		}
	}

	if f, ok := p["flow"].(map[string]any); ok {
		flow := &Flow{
			Start:              str(f["start"]),
			Playback:           str(f["playback"]),
			EndingPresentation: str(f["ending_presentation"]),
			SingleEnding:       toBool(f["single_ending"]),
			EndingThreshold:    toInt(f["ending_threshold"]),
		}
		if scenes, ok := f["scenes"].([]any); ok {
			for _, sc := range scenes {
				if sm, ok := sc.(map[string]any); ok {
					flow.Scenes = append(flow.Scenes, decodeScene(sm))
				}
			}
		}
		if endings, ok := f["endings"].(map[string]any); ok {
			flow.Endings = make(map[string]Ending, len(endings))
			for id, e := range endings {
				em, ok := e.(map[string]any)
				if !ok {
					continue
				}
				end := Ending{Title: str(em["title"]), Summary: str(em["summary"])}
				if lines, ok := em["lines"].([]any); ok {
					for _, ln := range lines {
						if pair, ok := ln.([]any); ok && len(pair) == 2 {
							end.Lines = append(end.Lines, []string{str(pair[0]), str(pair[1])})
						}
					}
				}
				flow.Endings[id] = end
			}
		}
		doc.Flow = flow
	}

	if v, ok := p["instagram_posts"].([]any); ok {
		doc.InstagramPosts = v
	}
	if v, ok := p["notes"].([]any); ok {
		doc.Notes = v
	}
	if v, ok := p["photos"].([]any); ok {
		doc.Photos = v
	}
	return marshalDoc(doc)
}

// decodeScene memetakan satu objek adegan mentah ke Scene. Sender pesan yang
// tidak dikenali dibiarkan apa adanya supaya tidak ada data yang hilang.
func decodeScene(sm map[string]any) Scene {
	sc := Scene{
		ID:      str(sm["id"]),
		Type:    defaultStr(str(sm["type"]), SceneChat),
		Title:   str(sm["title"]),
		Contact: str(sm["contact"]),
		Next:    str(sm["next"]),
		Photo:   str(sm["photo"]),
	}
	if msgs, ok := sm["messages"].([]any); ok {
		for _, m := range msgs {
			if mm, ok := m.(map[string]any); ok {
				sc.Messages = append(sc.Messages, Line{Text: str(mm["text"]), Sender: str(mm["sender"])})
			}
		}
	}
	if choices, ok := sm["choices"].([]any); ok {
		for _, c := range choices {
			cm, ok := c.(map[string]any)
			if !ok {
				continue
			}
			ch := Choice{
				Text:  str(cm["text"]),
				To:    str(cm["to"]),
				Point: toInt(cm["point"]),
			}
			if resps, ok := cm["responses"].([]any); ok {
				for _, r := range resps {
					if rm, ok := r.(map[string]any); ok {
						ch.Responses = append(ch.Responses, Line{Text: str(rm["text"]), Sender: str(rm["sender"])})
					}
				}
			}
			sc.Choices = append(sc.Choices, ch)
		}
	}
	return sc
}

func decodeChat(v map[string]any) *ChatApp {
	c := &ChatApp{
		App:         str(v["app"]),
		MediaLabels: map[string]string{},
	}
	if today, ok := v["today"].([]any); ok {
		for _, m := range today {
			if mm, ok := m.(map[string]any); ok {
				c.Today = append(c.Today, Line{Text: str(mm["text"]), Sender: str(mm["sender"])})
			}
		}
	}
	if history, ok := v["history"].([]any); ok {
		for _, m := range history {
			if mm, ok := m.(map[string]any); ok {
				c.History = append(c.History, Line{Text: str(mm["text"]), Sender: str(mm["sender"])})
			}
		}
	}
	if labels, ok := v["media_labels"].(map[string]any); ok {
		for k, val := range labels {
			c.MediaLabels[k] = str(val)
		}
	}
	if convs, ok := v["conversations"].(map[string]any); ok {
		c.Conversations = make(map[string][]Line, len(convs))
		for name, raw := range convs {
			arr, ok := raw.([]any)
			if !ok {
				continue
			}
			var lines []Line
			for _, m := range arr {
				if mm, ok := m.(map[string]any); ok {
					lines = append(lines, Line{Text: str(mm["text"]), Sender: str(mm["sender"])})
				}
			}
			c.Conversations[name] = lines
		}
	}
	return c
}

// clockToMinute mengubah "HH:MM" jadi menit sejak tengah malam. Mengembalikan
// 0 bila format tidak dikenali, yang artinya tengah malam.
func clockToMinute(clock string) int {
	parts := strings.SplitN(strings.TrimSpace(clock), ":", 2)
	if len(parts) != 2 {
		return 0
	}
	h, err1 := strconv.Atoi(strings.TrimSpace(parts[0]))
	m, err2 := strconv.Atoi(strings.TrimSpace(parts[1]))
	if err1 != nil || err2 != nil || h < 0 || h > 23 || m < 0 || m > 59 {
		return 0
	}
	return h*60 + m
}

func decodeCharacters(v any) (*Characters, error) {
	b, err := json.Marshal(v)
	if err != nil {
		return nil, err
	}
	var c Characters
	if err := json.Unmarshal(b, &c); err != nil {
		return nil, err
	}
	return &c, nil
}

func str(v any) string {
	if s, ok := v.(string); ok {
		return s
	}
	return ""
}

func defaultStr(v, fallback string) string {
	if strings.TrimSpace(v) == "" {
		return fallback
	}
	return v
}

func toInt(v any) int {
	switch n := v.(type) {
	case float64:
		return int(n)
	case int:
		return n
	case string:
		i, _ := strconv.Atoi(n)
		return i
	case bool:
		if n {
			return 1
		}
	}
	return 0
}

func toBool(v any) bool {
	switch b := v.(type) {
	case bool:
		return b
	case string:
		return b == "true"
	case float64:
		return b != 0
	}
	return false
}

func strSlice(v any) []string {
	arr, ok := v.([]any)
	if !ok {
		return nil
	}
	out := make([]string, 0, len(arr))
	for _, x := range arr {
		if s, ok := x.(string); ok {
			out = append(out, s)
		}
	}
	return out
}
```

**Step 4: Run test to verify it passes**

Run: `cd backend_golang && go test ./pkg/modernau/ -v`
Expected: PASS

**Step 5: Commit**

```bash
git add backend_golang/pkg/modernau/
git commit -m "feat(au): add v1 to v2 normalizer for phone and script docs"
```

---

### Task 7: Proyeksi v2 ke v1 view untuk player

Player Flutter sekarang membaca key datar (`phone_config['wallpaper_url']`, dsb). Supaya player tidak perlu diubah di fase ini, server memproyeksikan v2 kembali ke bentuk datar saat mengirim ke pembaca.

**Files:**
- Create: `backend_golang/pkg/modernau/project.go`
- Create: `backend_golang/pkg/modernau/project_test.go`

**Step 1: Write the failing test**

```go
package modernau

import (
	"encoding/json"
	"testing"
)

func TestProjectPhoneToV1View(t *testing.T) {
	v2 := `{
		"format_version": 2,
		"device": {
			"name": "HP Minji",
			"passcode": "1212",
			"passcode_clue": "lihat bio",
			"start_minute": 1395,
			"wallpapers": ["assets/w.svg"]
		},
		"apps": {"notes": [{"title": "Foto pertama"}]}
	}`

	out, err := ProjectToV1View(v2, KindPhone)
	if err != nil {
		t.Fatal(err)
	}
	var flat map[string]any
	if err := json.Unmarshal([]byte(out), &flat); err != nil {
		t.Fatalf("projection is not a flat object: %v", err)
	}
	if flat["wallpaper_url"] != "assets/w.svg" {
		t.Fatalf("wallpaper_url = %v", flat["wallpaper_url"])
	}
	if flat["passcode_clue"] != "lihat bio" {
		t.Fatalf("passcode_clue = %v", flat["passcode_clue"])
	}
	if flat["story_clock"] != "23:15" {
		t.Fatalf("story_clock = %v", flat["story_clock"])
	}
	if flat["device_name"] != "HP Minji" {
		t.Fatalf("device_name = %v", flat["device_name"])
	}
	if _, ok := flat["notes"]; !ok {
		t.Fatal("notes not projected back to top level")
	}
}

func TestProjectNeverLeaksPasscode(t *testing.T) {
	v2 := `{"format_version":2,"device":{"passcode":"1212","passcode_clue":"x"}}`
	out, err := ProjectToV1View(v2, KindPhone)
	if err != nil {
		t.Fatal(err)
	}
	var flat map[string]any
	if err := json.Unmarshal([]byte(out), &flat); err != nil {
		t.Fatal(err)
	}
	if flat["has_passcode"] != true {
		t.Fatalf("has_passcode = %v, want true", flat["has_passcode"])
	}
	if flat["passcode_length"] != float64(4) {
		t.Fatalf("passcode_length = %v, want 4", flat["passcode_length"])
	}
	if _, leaked := flat["passcode"]; leaked {
		t.Fatal("passcode must never be sent to readers")
	}
}

func TestProjectPassesThroughLegacyDocs(t *testing.T) {
	legacy := `{"passcode":"1212","story_clock":"23:15"}`
	out, err := ProjectToV1View(legacy, KindPhone)
	if err != nil {
		t.Fatal(err)
	}
	var flat map[string]any
	if err := json.Unmarshal([]byte(out), &flat); err != nil {
		t.Fatal(err)
	}
	if flat["story_clock"] != "23:15" {
		t.Fatalf("legacy doc mangled: %s", out)
	}
}

func TestProjectScriptPreservesCheckpointsAndFlow(t *testing.T) {
	v2 := `{"format_version":2,
		"checkpoints":[{"id":1,"title":"CP1","scenes":[{"id":"s1","type":"chat"}]}],
		"flow":{"start":"a","scenes":[{"id":"a","type":"chat"}]}}`
	out, err := ProjectToV1View(v2, KindScript)
	if err != nil {
		t.Fatal(err)
	}
	var doc struct {
		Checkpoints []Checkpoint `json:"checkpoints"`
		Flow        *Flow        `json:"flow"`
	}
	if err := json.Unmarshal([]byte(out), &doc); err != nil {
		t.Fatal(err)
	}
	if len(doc.Checkpoints) != 1 || doc.Checkpoints[0].Title != "CP1" {
		t.Fatalf("checkpoints lost: %s", out)
	}
	if doc.Flow == nil || doc.Flow.Start != "a" {
		t.Fatalf("flow lost: %s", out)
	}
}

func TestMinuteToClock(t *testing.T) {
	cases := map[int]string{0: "00:00", 1007: "16:47", 1395: "23:15", 1439: "23:59"}
	for in, want := range cases {
		if got := MinuteToClock(in); got != want {
			t.Fatalf("MinuteToClock(%d) = %q, want %q", in, got, want)
		}
	}
}
```

**Step 2: Run test to verify it fails**

Run: `cd backend_golang && go test ./pkg/modernau/ -run 'TestProject|TestMinute' -v`
Expected: FAIL, "undefined: ProjectToV1View"

**Step 3: Write minimal implementation**

```go
package modernau

import (
	"encoding/json"
	"fmt"
	"strings"

	"aureader/backend/errorhandler"
)

// ProjectToV1View mengubah dokumen v2 menjadi bentuk datar yang dibaca player
// pembaca versi lama. Ini menjaga kompatibilitas selama player dimigrasikan,
// tanpa memaksa player berubah lebih dulu.
//
// Untuk dokumen phone, field passcode SENGAJA tidak diteruskan. Pembaca hanya
// menerima has_passcode dan passcode_length; verifikasi tetap di server lewat
// VerifyPasscode.
func ProjectToV1View(raw string, kind string) (string, error) {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return "{}", nil
	}
	switch kind {
	case KindPhone:
		return projectPhone(trimmed)
	case KindScript:
		return projectScript(trimmed)
	default:
		return "", errorhandler.NewValidation("Jenis dokumen AU Modern tidak dikenal.")
	}
}

func projectPhone(raw string) (string, error) {
	var doc PhoneDoc
	if err := json.Unmarshal([]byte(raw), &doc); err != nil {
		// Bukan bentuk v2: teruskan apa adanya supaya dokumen lama tetap jalan.
		return raw, nil
	}
	if doc.FormatVersion != CurrentFormatVersion {
		return raw, nil
	}

	out := map[string]any{}
	if d := doc.Device; d != nil {
		if d.Name != "" {
			out["device_name"] = d.Name
		}
		if d.PageTitle != "" {
			out["page_title"] = d.PageTitle
		}
		if d.StartDate != "" {
			out["story_date"] = d.StartDate
		}
		if d.StartMinute > 0 {
			out["story_clock"] = MinuteToClock(d.StartMinute)
		}
		if len(d.Wallpapers) > 0 {
			out["wallpaper_url"] = d.Wallpapers[0]
		}
		if d.Passcode != "" {
			out["has_passcode"] = true
			out["passcode_length"] = len(d.Passcode)
		}
		if d.PasscodeClue != "" {
			out["passcode_clue"] = d.PasscodeClue
		}
		if d.HomeScreen != nil {
			out["home_screen"] = d.HomeScreen
		}
		if len(d.Unread) > 0 {
			out["unread"] = d.Unread
		}
	}
	if a := doc.Apps; a != nil {
		if a.Chat != nil {
			out["app_status"] = map[string]string{"chat": defaultStr(a.Chat.App, "whatsapp")}
			if len(a.Chat.Conversations) > 0 || len(a.Chat.Today) > 0 {
				out["chat"] = a.Chat
			}
		}
		if len(a.Notes) > 0 {
			out["notes"] = a.Notes
		}
		if a.Photos != nil && len(a.Photos.Sections) > 0 {
			out["photos"] = a.Photos.Sections
		}
		if a.Instagram != nil && len(a.Instagram.Posts) > 0 {
			out["instagram_posts"] = a.Instagram.Posts
		}
	}
	if doc.Meta != nil {
		out["meta"] = doc.Meta
	}

	b, err := json.Marshal(out)
	if err != nil {
		return "", err
	}
	return string(b), nil
}

func projectScript(raw string) (string, error) {
	var doc ScriptDoc
	if err := json.Unmarshal([]byte(raw), &doc); err != nil {
		return raw, nil
	}
	if doc.FormatVersion != CurrentFormatVersion {
		return raw, nil
	}
	out := map[string]any{}
	if len(doc.Checkpoints) > 0 {
		out["checkpoints"] = doc.Checkpoints
	}
	if doc.Flow != nil {
		out["flow"] = doc.Flow
	}
	if len(doc.InstagramPosts) > 0 {
		out["instagram_posts"] = doc.InstagramPosts
	}
	if len(doc.Notes) > 0 {
		out["notes"] = doc.Notes
	}
	if len(doc.Photos) > 0 {
		out["photos"] = doc.Photos
	}
	b, err := json.Marshal(out)
	if err != nil {
		return "", err
	}
	return string(b), nil
}

// MinuteToClock mengubah menit sejak tengah malam menjadi "HH:MM".
func MinuteToClock(minute int) string {
	if minute < 0 || minute > 1439 {
		minute = 0
	}
	return fmt.Sprintf("%02d:%02d", minute/60, minute%60)
}
```

**Step 4: Run test to verify it passes**

Run: `cd backend_golang && go test ./pkg/modernau/ -v`
Expected: PASS

**Step 5: Commit**

```bash
git add backend_golang/pkg/modernau/
git commit -m "feat(au): project v2 docs back to reader v1 view"
```

---

# FASE 2: VALIDASI SERVER

Server menolak dokumen tidak valid sebelum disimpan. Kedua UI menerima pesan yang sama.

---

### Task 8: Validator dokumen

**Files:**
- Create: `backend_golang/pkg/modernau/validate.go`
- Create: `backend_golang/pkg/modernau/validate_test.go`

**Step 1: Write the failing test**

```go
package modernau

import "testing"

func TestValidatePhoneAcceptsValid(t *testing.T) {
	doc := `{"format_version":2,"device":{"name":"HP Minji","start_minute":1007,"passcode":"1212"}}`
	if err := Validate(doc, KindPhone); err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
}

func TestValidatePhoneRejectsBadPasscode(t *testing.T) {
	cases := []string{
		`{"format_version":2,"device":{"passcode":"12a4"}}`,
		`{"format_version":2,"device":{"passcode":"12"}}`,
		`{"format_version":2,"device":{"passcode":"123456789"}}`,
	}
	for _, doc := range cases {
		if err := Validate(doc, KindPhone); err == nil {
			t.Fatalf("expected error for %s", doc)
		}
	}
}

func TestValidatePhoneRejectsBadStartMinute(t *testing.T) {
	doc := `{"format_version":2,"device":{"start_minute":1500}}`
	if err := Validate(doc, KindPhone); err == nil {
		t.Fatal("expected error for start_minute >= 1440")
	}
}

func TestValidatePhoneRejectsUnknownHomeScreenApp(t *testing.T) {
	doc := `{"format_version":2,"device":{"home_screen":{"apps":["teleport"]}}}`
	if err := Validate(doc, KindPhone); err == nil {
		t.Fatal("expected error for unknown app id")
	}
}

func TestValidatePhoneRejectsBadFrame(t *testing.T) {
	doc := `{"format_version":2,"device":{"frame":"nokia"}}`
	if err := Validate(doc, KindPhone); err == nil {
		t.Fatal("expected error for unknown frame")
	}
}

func TestValidateFlowRejectsDanglingNext(t *testing.T) {
	doc := `{"format_version":2,"flow":{"start":"a","scenes":[
		{"id":"a","type":"choice","next":"ghost","choices":[{"text":"x","to":"a"}]}
	]}}`
	if err := Validate(doc, KindScript); err == nil {
		t.Fatal("expected error for next pointing to unknown scene")
	}
}

func TestValidateFlowRejectsDanglingChoiceTarget(t *testing.T) {
	doc := `{"format_version":2,"flow":{"start":"a","scenes":[
		{"id":"a","type":"choice","choices":[{"text":"x","to":"ghost"}]}
	]}}`
	if err := Validate(doc, KindScript); err == nil {
		t.Fatal("expected error for choice target pointing to unknown scene")
	}
}

func TestValidateFlowRejectsDuplicateSceneID(t *testing.T) {
	doc := `{"format_version":2,"flow":{"start":"a","scenes":[
		{"id":"a","type":"chat"},{"id":"a","type":"chat"}
	]}}`
	if err := Validate(doc, KindScript); err == nil {
		t.Fatal("expected error for duplicate scene id")
	}
}

func TestValidateFlowRejectsUnknownStart(t *testing.T) {
	doc := `{"format_version":2,"flow":{"start":"nope","scenes":[{"id":"a","type":"chat"}]}}`
	if err := Validate(doc, KindScript); err == nil {
		t.Fatal("expected error for unknown start scene")
	}
}

func TestValidateFlowRejectsChoiceSceneWithoutChoices(t *testing.T) {
	doc := `{"format_version":2,"flow":{"start":"a","scenes":[{"id":"a","type":"choice"}]}}`
	if err := Validate(doc, KindScript); err == nil {
		t.Fatal("expected error for choice scene without choices")
	}
}

func TestValidateRejectsUnknownSceneType(t *testing.T) {
	doc := `{"format_version":2,"flow":{"start":"a","scenes":[{"id":"a","type":"teleport"}]}}`
	if err := Validate(doc, KindScript); err == nil {
		t.Fatal("expected error for unknown scene type")
	}
}

func TestValidateFlowAcceptsValidGraph(t *testing.T) {
	doc := `{"format_version":2,"flow":{
		"start":"a",
		"scenes":[
			{"id":"a","type":"choice","choices":[{"text":"x","to":"b"}]},
			{"id":"b","type":"call","next":"c"},
			{"id":"c","type":"photo"}
		],
		"endings":{"good":{"title":"Bagus"}}
	}}`
	if err := Validate(doc, KindScript); err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
}

func TestValidateAcceptsLegacyCheckpointDocs(t *testing.T) {
	doc := `{"format_version":2,"checkpoints":[{"id":1,"title":"CP1","scenes":[{"id":"s1","type":"chat"}]}]}`
	if err := Validate(doc, KindScript); err != nil {
		t.Fatalf("legacy checkpoints must stay valid: %v", err)
	}
}

func TestValidateEmptyIsValid(t *testing.T) {
	for _, kind := range []string{KindPhone, KindScript} {
		if err := Validate("", kind); err != nil {
			t.Fatalf("%s: empty doc must be valid: %v", kind, err)
		}
		if err := Validate("{}", kind); err != nil {
			t.Fatalf("%s: empty object must be valid: %v", kind, err)
		}
	}
}
```

**Step 2: Run test to verify it fails**

Run: `cd backend_golang && go test ./pkg/modernau/ -run TestValidate -v`
Expected: FAIL, "undefined: Validate"

**Step 3: Write minimal implementation**

```go
package modernau

import (
	"encoding/json"
	"fmt"
	"strings"

	"aureader/backend/errorhandler"
)

// Validate memeriksa dokumen AU Modern dan mengembalikan pesan ramah pengguna
// bila tidak valid. Dipanggil server sebelum menyimpan, sehingga kedua UI
// (Flutter dan web) mendapat aturan yang sama persis.
//
// Dokumen kosong selalu sah. Artinya cerita belum diisi, bukan rusak.
func Validate(raw string, kind string) error {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return nil
	}
	switch kind {
	case KindPhone:
		return validatePhone(trimmed)
	case KindScript:
		return validateScript(trimmed)
	default:
		return errorhandler.NewValidation("Jenis dokumen AU Modern tidak dikenal.")
	}
}

func validatePhone(raw string) error {
	var doc PhoneDoc
	if err := json.Unmarshal([]byte(raw), &doc); err != nil {
		return errorhandler.NewValidation("Konfigurasi ponsel bukan format yang dikenali.")
	}
	d := doc.Device
	if d == nil {
		return nil
	}

	if p := strings.TrimSpace(d.Passcode); p != "" {
		if len(p) < 4 || len(p) > 8 {
			return errorhandler.NewValidation("Kode buka harus 4 sampai 8 digit.")
		}
		for _, r := range p {
			if r < '0' || r > '9' {
				return errorhandler.NewValidation("Kode buka hanya boleh berisi angka.")
			}
		}
	}
	if d.StartMinute < 0 || d.StartMinute > 1439 {
		return errorhandler.NewValidation("Jam mulai cerita harus antara 00:00 dan 23:59.")
	}
	if d.Frame != "" && d.Frame != "iphone" && d.Frame != "android" {
		return errorhandler.NewValidation("Jenis bingkai ponsel tidak dikenal.")
	}
	if d.Appearance != "" && d.Appearance != "light" && d.Appearance != "dark" {
		return errorhandler.NewValidation("Tema ponsel tidak dikenal.")
	}
	if hs := d.HomeScreen; hs != nil {
		all := make([]string, 0, len(hs.Apps)+len(hs.Dock)+len(hs.Widgets)+len(hs.Hidden))
		all = append(all, hs.Apps...)
		all = append(all, hs.Dock...)
		all = append(all, hs.Widgets...)
		all = append(all, hs.Hidden...)
		for _, id := range all {
			if _, ok := KnownApps[id]; !ok {
				return errorhandler.NewValidation(
					fmt.Sprintf("Aplikasi %q belum didukung di layar utama.", id))
			}
		}
	}
	if doc.Apps != nil && doc.Apps.Weather != nil {
		w := doc.Apps.Weather
		if w.Temperature != 0 && (w.Temperature < -50 || w.Temperature > 60) {
			return errorhandler.NewValidation("Suhu cuaca di luar rentang yang wajar.")
		}
		if w.Humidity < 0 || w.Humidity > 100 {
			return errorhandler.NewValidation("Kelembapan cuaca harus antara 0 dan 100.")
		}
	}
	return nil
}

func validateScript(raw string) error {
	var doc ScriptDoc
	if err := json.Unmarshal([]byte(raw), &doc); err != nil {
		return errorhandler.NewValidation("Naskah episode bukan format yang dikenali.")
	}

	seenCP := map[int]bool{}
	for _, cp := range doc.Checkpoints {
		if cp.ID <= 0 {
			return errorhandler.NewValidation("Setiap checkpoint harus punya nomor.")
		}
		if seenCP[cp.ID] {
			return errorhandler.NewValidation(
				fmt.Sprintf("Nomor checkpoint %d dipakai dua kali.", cp.ID))
		}
		seenCP[cp.ID] = true
		for _, sc := range cp.Scenes {
			if err := validateSceneType(sc.Type); err != nil {
				return err
			}
		}
	}

	f := doc.Flow
	if f == nil || len(f.Scenes) == 0 {
		return nil
	}

	ids := map[string]bool{}
	for _, sc := range f.Scenes {
		if strings.TrimSpace(sc.ID) == "" {
			return errorhandler.NewValidation("Setiap adegan harus punya id.")
		}
		if ids[sc.ID] {
			return errorhandler.NewValidation(
				fmt.Sprintf("Id adegan %q dipakai dua kali.", sc.ID))
		}
		ids[sc.ID] = true
		if err := validateSceneType(sc.Type); err != nil {
			return err
		}
	}

	start := f.Start
	if start == "" {
		start = f.Scenes[0].ID
	}
	if !ids[start] {
		return errorhandler.NewValidation(
			fmt.Sprintf("Adegan pembuka %q tidak ditemukan.", start))
	}

	for _, sc := range f.Scenes {
		if sc.Next != "" && !ids[sc.Next] {
			return errorhandler.NewValidation(
				fmt.Sprintf("Adegan %q mengarah ke %q yang tidak ada.", sc.ID, sc.Next))
		}
		if sc.Type == SceneChoice && len(sc.Choices) == 0 {
			return errorhandler.NewValidation(
				fmt.Sprintf("Adegan pilihan %q harus punya minimal satu pilihan.", sc.ID))
		}
		for _, ch := range sc.Choices {
			if strings.TrimSpace(ch.Text) == "" {
				return errorhandler.NewValidation(
					fmt.Sprintf("Pilihan di adegan %q tidak boleh kosong.", sc.ID))
			}
			if !ids[ch.To] {
				return errorhandler.NewValidation(
					fmt.Sprintf("Pilihan %q di adegan %q mengarah ke adegan yang tidak ada.", ch.Text, sc.ID))
			}
		}
	}
	return nil
}

func validateSceneType(t string) error {
	if t == "" {
		return nil
	}
	switch t {
	case SceneChoice, SceneCall, ScenePhoto, SceneChat, SceneTweet, SceneNarrative, SceneImage:
		return nil
	}
	return errorhandler.NewValidation(fmt.Sprintf("Jenis adegan %q belum didukung.", t))
}
```

**Step 4: Run test to verify it passes**

Run: `cd backend_golang && go test ./pkg/modernau/ -v`
Expected: PASS

**Step 5: Commit**

```bash
git add backend_golang/pkg/modernau/
git commit -m "feat(au): validate phone and script docs server side"
```

---

# FASE 3: INTEGRASI BACKEND

Paket `modernau` benar-benar dipakai di jalur simpan dan jalur baca. Migrasi aditif.

---

### Task 9: Migrasi aditif

**Files:**
- Create: `backend_golang/migrations/000022_extend_au_modern_studio.up.sql`
- Create: `backend_golang/migrations/000022_extend_au_modern_studio.down.sql`

**Step 1: Tulis migrasi up (ADITIF SAJA)**

```sql
-- AU Modern Author Studio: kolom pendukung skema formatVersion 2.
--
-- Semua kolom ADDITIVE dan punya nilai default. Tidak ada tabel yang dihapus,
-- tidak ada baris yang diubah. Dokumen lama di phone_config dan au_script
-- tetap utuh; normalizer di pkg/modernau yang menaikkannya saat dibaca.
--
--   * cnt_series.au_schema_version   : versi skema phone_config yang tersimpan.
--                                      0 berarti dokumen v1 lama.
--   * cnt_episodes.au_schema_version : versi skema au_script yang tersimpan.
--   * cnt_series.au_published_slug   : slug publik cerita AU Modern. Dipisah
--                                      dari meta.id internal supaya alamat
--                                      publik bisa berubah tanpa merusak
--                                      progres pembaca.
--   * cnt_series.au_revision         : penghitung revisi struktur cerita.

ALTER TABLE cnt_series
    ADD COLUMN IF NOT EXISTS au_schema_version INTEGER NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS au_published_slug VARCHAR(63),
    ADD COLUMN IF NOT EXISTS au_revision       INTEGER NOT NULL DEFAULT 0;

ALTER TABLE cnt_episodes
    ADD COLUMN IF NOT EXISTS au_schema_version INTEGER NOT NULL DEFAULT 0;

CREATE INDEX IF NOT EXISTS idx_cnt_series_au_published_slug
    ON cnt_series (au_published_slug)
    WHERE au_published_slug IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_cnt_series_au_type_status
    ON cnt_series (au_type, status)
    WHERE au_type = 'modern';
```

**Step 2: Tulis migrasi down (dokumentasi saja, TIDAK dijalankan)**

```sql
-- CATATAN: file .down.sql TIDAK PERNAH dijalankan di proyek ini
-- (lihat DATABASE_GUARD.md). Disimpan hanya sebagai dokumentasi.
DROP INDEX IF EXISTS idx_cnt_series_au_type_status;
DROP INDEX IF EXISTS idx_cnt_series_au_published_slug;
ALTER TABLE cnt_episodes DROP COLUMN IF EXISTS au_schema_version;
ALTER TABLE cnt_series
    DROP COLUMN IF EXISTS au_revision,
    DROP COLUMN IF EXISTS au_published_slug,
    DROP COLUMN IF EXISTS au_schema_version;
```

**Step 3: Verifikasi migrasi bersifat aditif**

Run: `grep -iE 'drop table|truncate|drop schema|drop database|delete from' backend_golang/migrations/000022_extend_au_modern_studio.up.sql`
Expected: tidak ada output. Kalau ada match, perbaiki.

**Step 4: Verifikasi file ada, JANGAN jalankan migrasi**

Run: `ls -la backend_golang/migrations/000022_extend_au_modern_studio.*`
Expected: dua file ada

**Step 5: Commit**

```bash
git add backend_golang/migrations/000022_extend_au_modern_studio.up.sql backend_golang/migrations/000022_extend_au_modern_studio.down.sql
git commit -m "feat(au): additive migration for modern studio schema version"
```

---

### Task 10: Model dan DTO kolom baru

**Files:**
- Modify: `backend_golang/models/content.go`
- Modify: `backend_golang/dto/series_dto.go`
- Create: `backend_golang/models/au_fields_test.go`

**Step 1: Write the failing test**

```go
package models

import "testing"

func TestSeriesHasAuStudioFields(t *testing.T) {
	slug := "kota-lama"
	s := Series{AuSchemaVersion: 2, AuPublishedSlug: &slug, AuRevision: 3}
	if s.AuSchemaVersion != 2 {
		t.Fatalf("AuSchemaVersion = %d", s.AuSchemaVersion)
	}
	if s.AuPublishedSlug == nil || *s.AuPublishedSlug != "kota-lama" {
		t.Fatalf("AuPublishedSlug = %v", s.AuPublishedSlug)
	}
	if s.AuRevision != 3 {
		t.Fatalf("AuRevision = %d", s.AuRevision)
	}
}

func TestEpisodeHasAuSchemaVersion(t *testing.T) {
	e := Episode{AuSchemaVersion: 2}
	if e.AuSchemaVersion != 2 {
		t.Fatalf("AuSchemaVersion = %d", e.AuSchemaVersion)
	}
}
```

**Step 2: Run test to verify it fails**

Run: `cd backend_golang && go test ./models/ -run TestSeriesHasAuStudio -v`
Expected: FAIL, "unknown field AuSchemaVersion"

**Step 3: Tambahkan field ke model**

Di `backend_golang/models/content.go`, di dalam struct `Series`, setelah field `Characters`:

```go
	// AuSchemaVersion mencatat versi skema phone_config yang tersimpan.
	// 0 berarti dokumen v1 lama; normalizer yang menaikkannya saat dibaca.
	AuSchemaVersion int `gorm:"not null;default:0" json:"au_schema_version"`
	// AuPublishedSlug adalah alamat publik cerita AU Modern. Dipisah dari
	// meta.id internal supaya slug bisa berubah tanpa merusak progres pembaca.
	AuPublishedSlug *string `gorm:"type:varchar(63)" json:"au_published_slug,omitempty"`
	// AuRevision naik setiap kali struktur cerita berubah.
	AuRevision int `gorm:"not null;default:0" json:"au_revision"`
```

Di dalam struct `Episode`, setelah field `AuScript`:

```go
	// AuSchemaVersion mencatat versi skema au_script yang tersimpan.
	AuSchemaVersion int `gorm:"not null;default:0" json:"au_schema_version"`
```

**Step 4: Tambahkan field ke DTO**

Di `backend_golang/dto/series_dto.go`, tambahkan ke `CreateSeriesRequest` dan `UpdateSeriesRequest`:

```go
	AuPublishedSlug *string `json:"au_published_slug"`
```

Validasi slug dilakukan di service (Task 15), bukan lewat binding tag. Alasannya: pesan error harus ramah pengguna dan konsisten dengan yang ditampilkan UI.

**Step 5: Run test to verify it passes**

Run: `cd backend_golang && go test ./models/ -v && go build ./...`
Expected: PASS dan build sukses

**Step 6: Commit**

```bash
git add backend_golang/models/content.go backend_golang/dto/series_dto.go backend_golang/models/au_fields_test.go
git commit -m "feat(au): add schema version and published slug fields"
```

---

### Task 11: Normalizer dan validator di series service

**Files:**
- Modify: `backend_golang/services/series_service.go`
- Create: `backend_golang/services/series_au_normalize_test.go`

**Step 1: Write the failing test**

```go
package services

import (
	"encoding/json"
	"testing"
)

func TestNormalizeAndValidatePhoneUpgradesLegacy(t *testing.T) {
	v1 := `{"passcode":"1212","story_clock":"23:15","wallpaper_url":"assets/w.svg"}`
	out, err := normalizeAndValidatePhone(&v1)
	if err != nil {
		t.Fatal(err)
	}
	if out == nil {
		t.Fatal("expected non-nil output")
	}
	var doc map[string]any
	if err := json.Unmarshal([]byte(*out), &doc); err != nil {
		t.Fatal(err)
	}
	if doc["format_version"].(float64) != 2 {
		t.Fatalf("format_version = %v", doc["format_version"])
	}
	device := doc["device"].(map[string]any)
	if device["passcode"] != "1212" {
		t.Fatalf("passcode lost: %v", device)
	}
	if device["start_minute"].(float64) != 1395 {
		t.Fatalf("start_minute = %v", device["start_minute"])
	}
}

func TestNormalizeAndValidatePhoneRejectsInvalid(t *testing.T) {
	bad := `{"format_version":2,"device":{"passcode":"abcd"}}`
	if _, err := normalizeAndValidatePhone(&bad); err == nil {
		t.Fatal("expected validation error")
	}
}

func TestNormalizeAndValidatePhonePassesNilAndEmpty(t *testing.T) {
	if out, err := normalizeAndValidatePhone(nil); err != nil || out != nil {
		t.Fatalf("nil should pass through: out=%v err=%v", out, err)
	}
	empty := ""
	out, err := normalizeAndValidatePhone(&empty)
	if err != nil {
		t.Fatal(err)
	}
	if out == nil || *out != "" {
		t.Fatalf("empty should pass through unchanged, got %v", out)
	}
}

func TestNormalizeAndValidateScriptKeepsQuotaShape(t *testing.T) {
	v1 := `{"checkpoints":[{"id":1,"scenes":[]},{"id":2,"scenes":[]},{"id":3,"scenes":[]},{"id":4,"scenes":[]}]}`
	out, err := normalizeAndValidateScript(&v1)
	if err != nil {
		t.Fatal(err)
	}
	if err := validateModernQuota(&models.Series{AuType: "modern"}, out); err == nil {
		t.Fatal("quota must still reject 4 checkpoints for Free author after normalize")
	}
}
```

Tambahkan import `"aureader/backend/models"` bila `models` belum diimpor di file test.

**Step 2: Run test to verify it fails**

Run: `cd backend_golang && go test ./services/ -run TestNormalizeAndValidate -v`
Expected: FAIL, "undefined: normalizeAndValidatePhone"

**Step 3: Tambahkan helper di series_service.go**

Tambahkan import `"strings"` dan `"aureader/backend/pkg/modernau"` bila belum ada.

```go
// normalizeAndValidatePhone menaikkan dokumen konfigurasi ponsel ke skema
// terkini lalu memvalidasinya. Dipakai sebelum menyimpan ke R2 supaya dokumen
// lama ikut naik versi dan dokumen rusak tertolak lebih awal.
func normalizeAndValidatePhone(raw *string) (*string, error) {
	if raw == nil || strings.TrimSpace(*raw) == "" {
		return raw, nil
	}
	normalized, err := modernau.NormalizeToV2(*raw, modernau.KindPhone)
	if err != nil {
		return nil, err
	}
	if err := modernau.Validate(normalized, modernau.KindPhone); err != nil {
		return nil, err
	}
	return &normalized, nil
}
```

**Step 4: Panggil di CreateSeries dan UpdateSeries**

Di `CreateSeries`, sebelum `storeSeriesDocToR2` untuk `input.PhoneConfig`:

```go
	normalizedPhone, err := normalizeAndValidatePhone(input.PhoneConfig)
	if err != nil {
		return nil, err
	}
	input.PhoneConfig = normalizedPhone
```

Di `UpdateSeries`, sebelum menyimpan `input.PhoneConfig`, hal yang sama.

**Step 5: Run test to verify it passes**

Run: `cd backend_golang && go test ./services/ -v`
Expected: PASS, termasuk test kuota yang sudah ada

**Step 6: Commit**

```bash
git add backend_golang/services/series_service.go backend_golang/services/series_au_normalize_test.go
git commit -m "feat(au): normalize and validate phone config on save"
```

---

### Task 12: Normalizer dan validator di episode service

**Files:**
- Modify: `backend_golang/services/episode_service.go`
- Create: `backend_golang/services/episode_au_normalize_test.go`

**Step 1: Write the failing test**

```go
package services

import (
	"strings"
	"testing"

	"aureader/backend/models"
)

func TestNormalizeAndValidateScriptUpgradesLegacy(t *testing.T) {
	v1 := `{"checkpoints":[{"id":1,"title":"CP1","scenes":[{"id":"s1","type":"chat"}]}]}`
	out, err := normalizeAndValidateScript(&v1)
	if err != nil {
		t.Fatal(err)
	}
	if out == nil || *out == "" {
		t.Fatal("expected non-empty output")
	}
	if !strings.Contains(*out, `"format_version":2`) {
		t.Fatalf("format_version missing: %s", *out)
	}
	if !strings.Contains(*out, `"CP1"`) {
		t.Fatalf("checkpoint title lost: %s", *out)
	}
}

func TestNormalizeAndValidateScriptRejectsDanglingChoice(t *testing.T) {
	bad := `{"format_version":2,"flow":{"start":"a","scenes":[
		{"id":"a","type":"choice","choices":[{"text":"x","to":"ghost"}]}
	]}}`
	if _, err := normalizeAndValidateScript(&bad); err == nil {
		t.Fatal("expected validation error")
	}
}

func TestNormalizeAndValidateScriptPassesNilAndEmpty(t *testing.T) {
	if out, err := normalizeAndValidateScript(nil); err != nil || out != nil {
		t.Fatalf("nil should pass through: out=%v err=%v", out, err)
	}
	empty := ""
	out, err := normalizeAndValidateScript(&empty)
	if err != nil {
		t.Fatal(err)
	}
	if out == nil || *out != "" {
		t.Fatalf("empty should pass through unchanged, got %v", out)
	}
}

func TestQuotaStillAppliesAfterNormalize(t *testing.T) {
	free := &models.Series{AuType: "modern", Author: models.User{}}
	v1 := `{"checkpoints":[{"id":1,"scenes":[]},{"id":2,"scenes":[]},{"id":3,"scenes":[]},{"id":4,"scenes":[]}]}`
	out, err := normalizeAndValidateScript(&v1)
	if err != nil {
		t.Fatal(err)
	}
	if err := validateModernQuota(free, out); err == nil {
		t.Fatal("quota must still reject 4 checkpoints for Free author")
	}
}
```

**Step 2: Run test to verify it fails**

Run: `cd backend_golang && go test ./services/ -run 'TestNormalizeAndValidateScript|TestQuotaStill' -v`
Expected: FAIL, "undefined: normalizeAndValidateScript"

**Step 3: Tambahkan helper di episode_service.go**

Tambahkan import `"strings"` dan `"aureader/backend/pkg/modernau"` bila belum ada.

```go
// normalizeAndValidateScript menaikkan naskah AU Modern ke skema terkini lalu
// memvalidasinya. Dipanggil sebelum cek kuota dan sebelum simpan ke R2, supaya
// kuota menghitung bentuk dokumen yang sudah seragam.
func normalizeAndValidateScript(raw *string) (*string, error) {
	if raw == nil || strings.TrimSpace(*raw) == "" {
		return raw, nil
	}
	normalized, err := modernau.NormalizeToV2(*raw, modernau.KindScript)
	if err != nil {
		return nil, err
	}
	if err := modernau.Validate(normalized, modernau.KindScript); err != nil {
		return nil, err
	}
	return &normalized, nil
}
```

**Step 4: Panggil sebelum validateModernQuota**

Di `CreateEpisode` dan `UpdateEpisode`, tepat sebelum `validateModernQuota`:

```go
	normalizedScript, err := normalizeAndValidateScript(input.AuScript)
	if err != nil {
		return nil, err
	}
	input.AuScript = normalizedScript
```

**Step 5: Run test to verify it passes**

Run: `cd backend_golang && go test ./services/ -v`
Expected: PASS, termasuk `episode_modern_quota_test.go` yang sudah ada

**Step 6: Commit**

```bash
git add backend_golang/services/episode_service.go backend_golang/services/episode_au_normalize_test.go
git commit -m "feat(au): normalize and validate au script on save"
```

---

### Task 13: Jalur baca memproyeksikan v1 view

**Files:**
- Modify: `backend_golang/controllers/reader/reading_controller.go`
- Create: `backend_golang/controllers/reader/reading_modern_v1view_test.go`

**Step 1: Write the failing test**

```go
package reader

import (
	"encoding/json"
	"testing"

	"aureader/backend/pkg/modernau"
)

func TestReaderProjectionKeepsPlayerWorking(t *testing.T) {
	v2 := `{"format_version":2,
		"device":{"passcode":"1212","passcode_clue":"lihat bio","start_minute":1395,"wallpapers":["assets/w.svg"]},
		"apps":{"notes":[{"title":"Foto pertama"}]}}`

	view, err := modernau.ProjectToV1View(v2, modernau.KindPhone)
	if err != nil {
		t.Fatal(err)
	}
	var flat map[string]any
	if err := json.Unmarshal([]byte(view), &flat); err != nil {
		t.Fatal(err)
	}
	// Player lama membaca key datar ini.
	if flat["passcode_clue"] != "lihat bio" {
		t.Fatalf("passcode_clue = %v", flat["passcode_clue"])
	}
	if flat["has_passcode"] != true {
		t.Fatalf("has_passcode = %v", flat["has_passcode"])
	}
	if _, leaked := flat["passcode"]; leaked {
		t.Fatal("passcode must never reach the reader")
	}
	if flat["wallpaper_url"] != "assets/w.svg" {
		t.Fatalf("wallpaper_url = %v", flat["wallpaper_url"])
	}
	if flat["story_clock"] != "23:15" {
		t.Fatalf("story_clock = %v", flat["story_clock"])
	}
	if _, ok := flat["notes"]; !ok {
		t.Fatal("notes missing from reader payload")
	}
}

func TestSliceScriptByCheckpointUnchanged(t *testing.T) {
	raw := `{"checkpoints":[{"id":1,"scenes":[]},{"id":2,"scenes":[]},{"id":3,"scenes":[]}]}`
	got := sliceScriptByCheckpoint(raw, 1)
	m, ok := got.(map[string]any)
	if !ok {
		t.Fatalf("unexpected type %T", got)
	}
	cps, ok := m["checkpoints"].([]any)
	if !ok || len(cps) != 2 {
		t.Fatalf("expected 2 checkpoints, got %v", m["checkpoints"])
	}
}
```

**Step 2: Run test to verify it fails**

Run: `cd backend_golang && go test ./controllers/reader/ -run 'TestReaderProjection|TestSliceScript' -v`
Expected: PASS bila paket modernau benar. Test ini mengunci kontrak pembaca. Bila FAIL, perbaiki `project.go` dulu.

**Step 3: Pakai proyeksi di attachAuPayload**

Di `backend_golang/controllers/reader/reading_controller.go`, di dalam `attachAuPayload`, ganti baris yang menaruh `series.PhoneConfig` mentah ke `resp["phone_config"]` dengan:

```go
	// Pembaca memakai bentuk datar (v1 view). Server memproyeksikan dokumen v2
	// supaya player yang sudah berjalan tidak perlu berubah, dan passcode
	// tidak pernah ikut terkirim. Verifikasi tetap lewat VerifyPasscode.
	if series.PhoneConfig != nil && *series.PhoneConfig != "" {
		if view, err := modernau.ProjectToV1View(*series.PhoneConfig, modernau.KindPhone); err == nil {
			resp["phone_config"] = json.RawMessage(view)
		}
	}
```

Tambahkan import `"aureader/backend/pkg/modernau"` bila belum ada.

**Step 4: Run test to verify it passes**

Run: `cd backend_golang && go test ./controllers/reader/ -v`
Expected: PASS, termasuk `reading_modern_test.go` yang sudah ada

**Step 5: Commit**

```bash
git add backend_golang/controllers/reader/reading_controller.go backend_golang/controllers/reader/reading_modern_v1view_test.go
git commit -m "feat(au): project phone config to reader v1 view"
```

---

### Task 14: Endpoint kontrak skema

Ini yang membuat dua UI tetap sinkron.

**Files:**
- Create: `backend_golang/controllers/author/au_schema_controller.go`
- Create: `backend_golang/controllers/author/au_schema_controller_test.go`
- Modify: `backend_golang/controllers/handler.go`
- Modify: `backend_golang/routes/api.go`

**Step 1: Write the failing test**

```go
package author

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/gin-gonic/gin"
)

func TestAuSchemaEndpointReturnsContract(t *testing.T) {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	h := &AuSchemaController{}
	r.GET("/schema", h.Get)

	w := httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodGet, "/schema", nil)
	r.ServeHTTP(w, req)

	if w.Code != http.StatusOK {
		t.Fatalf("status = %d, body = %s", w.Code, w.Body.String())
	}
	var body struct {
		FormatVersion int               `json:"format_version"`
		SceneTypes    []string          `json:"scene_types"`
		Apps          map[string]string `json:"apps"`
		Limits        map[string]any    `json:"limits"`
	}
	if err := json.Unmarshal(w.Body.Bytes(), &body); err != nil {
		t.Fatalf("invalid JSON: %v", err)
	}
	if body.FormatVersion != 2 {
		t.Fatalf("format_version = %d", body.FormatVersion)
	}
	if len(body.SceneTypes) != 7 {
		t.Fatalf("expected 7 scene types, got %d", len(body.SceneTypes))
	}
	if len(body.Apps) != 14 {
		t.Fatalf("expected 14 apps, got %d", len(body.Apps))
	}
	if body.Limits["free_max_checkpoints"] != float64(3) {
		t.Fatalf("free_max_checkpoints = %v", body.Limits["free_max_checkpoints"])
	}
	if body.Limits["free_max_scenes"] != float64(15) {
		t.Fatalf("free_max_scenes = %v", body.Limits["free_max_scenes"])
	}
}
```

**Step 2: Run test to verify it fails**

Run: `cd backend_golang && go test ./controllers/author/ -run TestAuSchema -v`
Expected: FAIL, "undefined: AuSchemaController"

**Step 3: Tulis controller**

```go
package author

import (
	"net/http"

	"aureader/backend/pkg/modernau"

	"github.com/gin-gonic/gin"
)

// AuSchemaController menyajikan kontrak skema AU Modern. Kedua UI, Flutter dan
// web, membacanya dari sini, sehingga aturan skema tidak pernah ditulis dua
// kali dan tidak pernah berbeda antar UI.
type AuSchemaController struct{}

// Get mengembalikan versi skema, daftar tipe adegan, katalog aplikasi, dan
// batas kuota per paket.
func (h *AuSchemaController) Get(c *gin.Context) {
	c.JSON(http.StatusOK, gin.H{
		"format_version": modernau.CurrentFormatVersion,
		"scene_types": []string{
			modernau.SceneChoice,
			modernau.SceneCall,
			modernau.ScenePhoto,
			modernau.SceneChat,
			modernau.SceneTweet,
			modernau.SceneNarrative,
			modernau.SceneImage,
		},
		"apps": modernau.KnownApps,
		"limits": gin.H{
			"free_max_checkpoints":   3,
			"free_max_scenes":        15,
			"pro_max_checkpoints":    nil, // tanpa batas
			"pro_max_scenes":         nil,
			"free_allows_call_audio": false,
			"pro_allows_call_audio":  true,
		},
	})
}
```

**Step 4: Daftarkan handler dan route**

Di `backend_golang/controllers/handler.go`, tambahkan field `AuSchema *author.AuSchemaController` di struct Handler, dan inisialisasi `AuSchema: &author.AuSchemaController{}` di fungsi penyusunnya.

Di `backend_golang/routes/api.go`, di dalam blok `authorGroup`:

```go
		authorGroup.GET("/au/schema", ctrl.AuSchema.Get)
```

**Step 5: Run test to verify it passes**

Run: `cd backend_golang && go test ./controllers/author/ -v && go build ./...`
Expected: PASS dan build sukses

**Step 6: Commit**

```bash
git add backend_golang/controllers/author/au_schema_controller.go backend_golang/controllers/author/au_schema_controller_test.go backend_golang/controllers/handler.go backend_golang/routes/api.go
git commit -m "feat(au): expose schema contract endpoint for both UIs"
```

---

### Task 15: Validasi slug publik di server

**Files:**
- Modify: `backend_golang/services/series_service.go`
- Create: `backend_golang/services/series_slug_test.go`

**Step 1: Write the failing test**

```go
package services

import "testing"

func TestValidatePublishedSlug(t *testing.T) {
	valid := []string{"kota-lama", "au-2026", "a", "sebelum-kota-ini-lupa"}
	for _, s := range valid {
		if err := validatePublishedSlug(s); err != nil {
			t.Fatalf("%q should be valid: %v", s, err)
		}
	}
	invalid := []string{
		"",
		"Kota-Lama",
		"kota lama",
		"kota_lama",
		"-kota",
		"kota-",
		"a--b",
		"this-slug-is-way-too-long-and-exceeds-the-sixty-three-character-limit",
	}
	for _, s := range invalid {
		if err := validatePublishedSlug(s); err == nil {
			t.Fatalf("%q should be invalid", s)
		}
	}
}
```

**Step 2: Run test to verify it fails**

Run: `cd backend_golang && go test ./services/ -run TestValidatePublishedSlug -v`
Expected: FAIL, "undefined: validatePublishedSlug"

**Step 3: Tulis validator**

Tambahkan di `backend_golang/services/series_service.go`:

```go
// validatePublishedSlug memastikan slug publik AU Modern memenuhi aturan yang
// juga ditampilkan UI: 1 sampai 63 karakter, huruf kecil, angka, tanda hubung,
// tidak diawali atau diakhiri tanda hubung, tanpa tanda hubung ganda.
func validatePublishedSlug(slug string) error {
	if slug == "" {
		return errorhandler.NewValidation("Nama tautan publik tidak boleh kosong.")
	}
	if len(slug) > 63 {
		return errorhandler.NewValidation("Nama tautan publik maksimal 63 karakter.")
	}
	if slug[0] == '-' || slug[len(slug)-1] == '-' {
		return errorhandler.NewValidation("Nama tautan publik tidak boleh diawali atau diakhiri tanda hubung.")
	}
	if strings.Contains(slug, "--") {
		return errorhandler.NewValidation("Nama tautan publik tidak boleh memuat tanda hubung ganda.")
	}
	for _, r := range slug {
		isLower := r >= 'a' && r <= 'z'
		isDigit := r >= '0' && r <= '9'
		if !isLower && !isDigit && r != '-' {
			return errorhandler.NewValidation("Nama tautan publik hanya boleh berisi huruf kecil, angka, dan tanda hubung.")
		}
	}
	return nil
}
```

**Step 4: Panggil di CreateSeries dan UpdateSeries**

```go
	if input.AuPublishedSlug != nil && *input.AuPublishedSlug != "" {
		if err := validatePublishedSlug(*input.AuPublishedSlug); err != nil {
			return nil, err
		}
		series.AuPublishedSlug = input.AuPublishedSlug
	}
```

**Step 5: Run test to verify it passes**

Run: `cd backend_golang && go test ./services/ -v`
Expected: PASS

**Step 6: Jalankan seluruh test backend**

Run: `cd backend_golang && go test ./...`
Expected: semua PASS

**Step 7: Commit**

```bash
git add backend_golang/services/series_service.go backend_golang/services/series_slug_test.go
git commit -m "feat(au): validate published slug server side"
```

---

# FASE 4: STUDIO FLUTTER

> **STATUS: SUDAH DIKERJAKAN.** `modern_studio_screen.dart` sudah +1.568 baris dan sudah punya wizard, reorder adegan, dan quick speaker. Task 16-21 di bawah berfungsi sebagai **daftar verifikasi dan dokumentasi**, bukan pekerjaan baru. Baca untuk memastikan tidak ada yang terlewat, jangan kerjakan ulang. Yang masih perlu dari fase ini: memastikan payload memakai `format_version: 2` dan tidak lagi menduplikasi `characters` (lihat Task 29 dan Task 30).

`modern_studio_screen.dart` naik dari editor tab menjadi wizard penuh.

**Prinsip:** jangan tulis ulang. Perluas file yang ada. Setiap bagian baru adalah widget terpisah agar file tidak membengkak.

---

### Task 16: Model Dart untuk skema v2

**Files:**
- Create: `frontend/lib/features/author/models/au_modern_schema.dart`
- Create: `frontend/test/au_modern_schema_test.dart`

**Step 1: Write the failing test**

```dart
import 'package:au_reader/features/author/models/au_modern_schema.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PhoneDoc', () {
    test('parses v2 document', () {
      final doc = PhoneDoc.fromJson({
        'format_version': 2,
        'device': {
          'name': 'HP Minji',
          'passcode': '1212',
          'start_minute': 1395,
          'wallpapers': ['assets/w.svg'],
          'home_screen': {
            'apps': ['notes'],
            'dock': ['phone'],
            'widgets': ['calendar'],
          },
        },
        'meta': {'title': 'Easy Template'},
      });

      expect(doc.formatVersion, 2);
      expect(doc.device.name, 'HP Minji');
      expect(doc.device.passcode, '1212');
      expect(doc.device.startMinute, 1395);
      expect(doc.device.wallpapers, ['assets/w.svg']);
      expect(doc.device.homeScreen.apps, ['notes']);
      expect(doc.meta.title, 'Easy Template');
    });

    test('reads legacy v1 flat document', () {
      final doc = PhoneDoc.fromJson({
        'passcode': '1212',
        'story_clock': '23:15',
        'wallpaper_url': 'assets/w.svg',
        'passcode_clue': 'lihat bio',
      });

      expect(doc.device.passcode, '1212');
      expect(doc.device.startMinute, 1395);
      expect(doc.device.wallpapers, ['assets/w.svg']);
      expect(doc.device.passcodeClue, 'lihat bio');
    });

    test('serializes to v2 with format_version', () {
      final doc = PhoneDoc.empty();
      doc.device.name = 'HP Minji';
      doc.device.passcode = '1212';

      final json = doc.toJson();
      expect(json['format_version'], 2);
      expect((json['device'] as Map)['name'], 'HP Minji');
    });

    test('round trips through json', () {
      final original = PhoneDoc.empty();
      original.device.name = 'HP Minji';
      original.device.startMinute = 1395;
      original.device.homeScreen.apps = ['notes', 'photos'];

      final restored = PhoneDoc.fromJson(original.toJson());
      expect(restored.device.name, 'HP Minji');
      expect(restored.device.startMinute, 1395);
      expect(restored.device.homeScreen.apps, ['notes', 'photos']);
    });
  });

  group('ScriptDoc', () {
    test('parses v2 flow', () {
      final doc = ScriptDoc.fromJson({
        'format_version': 2,
        'flow': {
          'start': 'home',
          'scenes': [
            {
              'id': 'home',
              'type': 'choice',
              'messages': [
                {'text': 'min', 'sender': 'them'}
              ],
              'choices': [
                {
                  'text': 'aku jemput',
                  'to': 'remember',
                  'responses': [
                    {'text': 'iya', 'sender': 'them'}
                  ]
                }
              ],
            }
          ],
          'endings': {
            'onair': {'title': '9 Juli'}
          },
        },
      });

      expect(doc.formatVersion, 2);
      expect(doc.flow.start, 'home');
      expect(doc.flow.scenes.length, 1);
      expect(doc.flow.scenes.first.type, 'choice');
      expect(doc.flow.scenes.first.choices.first.to, 'remember');
      expect(doc.flow.endings['onair']!.title, '9 Juli');
    });

    test('parses legacy checkpoints', () {
      final doc = ScriptDoc.fromJson({
        'checkpoints': [
          {
            'id': 1,
            'title': 'CP1',
            'scenes': [
              {'id': 's1', 'type': 'chat'}
            ]
          }
        ]
      });
      expect(doc.checkpoints.length, 1);
      expect(doc.checkpoints.first.scenes.first.type, 'chat');
    });

    test('serializes to v2', () {
      final doc = ScriptDoc.empty();
      doc.flow.start = 'a';
      doc.flow.scenes.add(AuScene(id: 'a', type: 'chat'));

      final json = doc.toJson();
      expect(json['format_version'], 2);
      expect((json['flow'] as Map)['start'], 'a');
    });
  });
}
```

**Step 2: Run test to verify it fails**

Run: `cd frontend && flutter test test/au_modern_schema_test.dart`
Expected: FAIL, "Target of URI doesn't exist"

**Step 3: Tulis model Dart**

Buat `frontend/lib/features/author/models/au_modern_schema.dart` dengan kelas:

- `PhoneDoc`: `formatVersion`, `revision`, `meta`, `device`, `characters`, `apps`
- `AuMeta`: `id`, `title`, `city`, `district`, `description`
- `AuDevice`: `name`, `pageTitle`, `frame`, `appearance`, `fontFamily`, `startDate`, `startMinute`, `passcode`, `passcodeClue`, `wallpapers`, `unread`, `homeScreen`
- `AuHomeScreen`: `apps`, `dock`, `widgets`, `hidden`
- `AuCharacters`: `owner`, `companion`, `people`, `display`, `groups`
- `ScriptDoc`: `formatVersion`, `revision`, `flow`, `checkpoints`
- `AuFlow`: `start`, `scenes`, `endings`, `playback`, `singleEnding`, `endingThreshold`, `endingPresentation`
- `AuScene`: `id`, `type`, `title`, `contact`, `next`, `photo`, `messages`, `choices`
- `AuLine`: `text`, `sender`
- `AuChoice`: `text`, `to`, `point`, `responses`
- `AuEnding`: `title`, `summary`, `lines`

**Wajib pada `PhoneDoc.fromJson`:** deteksi v1. Bila tidak ada `format_version`, baca key datar lama (`wallpaper_url`, `story_clock`, `passcode`, `passcode_clue`, `app_status`, `notes`, `photos`, `instagram_posts`, `device_name`, `page_title`) dan isi struktur v2. Ini yang membuat studio bisa membuka cerita lama tanpa migrasi manual.

**Wajib pada `ScriptDoc.fromJson`:** bila ada `checkpoints` tanpa `flow`, tetap parse checkpoints supaya cerita lama bisa diedit.

Kedua kelas menyediakan `toJson()` yang selalu menulis `format_version: 2`.

Gunakan helper konversi jam yang sama dengan Go: `startMinute` dari `story_clock` (`HH:MM` jadi menit), dan sebaliknya.

**Step 4: Run test to verify it passes**

Run: `cd frontend && flutter test test/au_modern_schema_test.dart`
Expected: PASS

**Step 5: Commit**

```bash
git add frontend/lib/features/author/models/au_modern_schema.dart frontend/test/au_modern_schema_test.dart
git commit -m "feat(au): add dart models for modern schema v2"
```

---

### Task 17: Klien kontrak skema dari server

**Files:**
- Modify: `frontend/lib/core/constants/api_endpoints.dart`
- Create: `frontend/test/au_schema_client_test.dart`

**Step 1: Write the failing test**

```dart
import 'package:au_reader/core/constants/api_endpoints.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('auSchema endpoint path is correct', () {
    expect(ApiEndpoints.auSchema, 'author/au/schema');
  });
}
```

**Step 2: Run test to verify it fails**

Run: `cd frontend && flutter test test/au_schema_client_test.dart`
Expected: FAIL, "auSchema isn't defined"

**Step 3: Tambahkan konstanta**

Di `frontend/lib/core/constants/api_endpoints.dart`, di bagian author:

```dart
  // Skema AU Modern. Kontrak diambil dari server supaya studio dan web
  // memakai aturan yang sama persis.
  static const String auSchema = 'author/au/schema';
```

**Step 4: Run test to verify it passes**

Run: `cd frontend && flutter test test/au_schema_client_test.dart`
Expected: PASS

**Step 5: Commit**

```bash
git add frontend/lib/core/constants/api_endpoints.dart frontend/test/au_schema_client_test.dart
git commit -m "feat(au): add schema endpoint constant"
```

---

### Task 18: Widget editor konfigurasi ponsel

**Files:**
- Create: `frontend/lib/features/author/widgets/au_device_editor.dart`
- Create: `frontend/test/au_device_editor_test.dart`

**Step 1: Write the failing test**

```dart
import 'package:au_reader/features/author/models/au_modern_schema.dart';
import 'package:au_reader/features/author/widgets/au_device_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('renders fields and reports changes', (tester) async {
    AuDevice? changed;

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AuDeviceEditor(
          device: AuDevice.empty(),
          wallpapers: const ['assets/w.svg'],
          onChanged: (d) => changed = d,
        ),
      ),
    ));

    expect(find.text('Nama perangkat'), findsOneWidget);
    expect(find.text('Kode buka'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('au_device_name')), 'HP Minji');
    await tester.pump();
    expect(changed?.name, 'HP Minji');
  });

  testWidgets('shows friendly error when passcode is not digits', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AuDeviceEditor(
          device: AuDevice.empty(),
          wallpapers: const [],
          onChanged: (_) {},
        ),
      ),
    ));

    await tester.enterText(find.byKey(const Key('au_device_passcode')), 'abcd');
    await tester.pump();
    expect(find.text('Kode buka hanya boleh berisi angka.'), findsOneWidget);
  });

  testWidgets('shows friendly error when passcode is too short', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AuDeviceEditor(
          device: AuDevice.empty(),
          wallpapers: const [],
          onChanged: (_) {},
        ),
      ),
    ));

    await tester.enterText(find.byKey(const Key('au_device_passcode')), '12');
    await tester.pump();
    expect(find.text('Kode buka harus 4 sampai 8 digit.'), findsOneWidget);
  });
}
```

**Step 2: Run test to verify it fails**

Run: `cd frontend && flutter test test/au_device_editor_test.dart`
Expected: FAIL, "Target of URI doesn't exist"

**Step 3: Tulis widget**

Buat `AuDeviceEditor` sebagai `StatefulWidget` dengan parameter `device`, `wallpapers`, `onChanged`.

| Label | Key | Tipe |
|---|---|---|
| Nama perangkat | `au_device_name` | TextField, maks 100 |
| Judul halaman browser | `au_device_page_title` | TextField, maks 200 |
| Tanggal cerita | `au_device_start_date` | date picker |
| Jam mulai cerita | `au_device_start_minute` | time picker, simpan sebagai menit |
| Kode buka | `au_device_passcode` | TextField angka, 4-8 digit |
| Petunjuk kode buka | `au_device_passcode_clue` | TextField |
| Jenis bingkai | `au_device_frame` | Dropdown: iphone, android |
| Tema ponsel | `au_device_appearance` | Dropdown: light, dark |
| Font perangkat | `au_device_font` | Dropdown: default, inter, lora |

Pesan error memakai kalimat persis seperti test: "Kode buka hanya boleh berisi angka." dan "Kode buka harus 4 sampai 8 digit."

Aturan UI: tanpa emoji, tanpa em-dash. Pakai `-` atau `:`.

**Step 4: Run test to verify it passes**

Run: `cd frontend && flutter test test/au_device_editor_test.dart`
Expected: PASS

**Step 5: Commit**

```bash
git add frontend/lib/features/author/widgets/au_device_editor.dart frontend/test/au_device_editor_test.dart
git commit -m "feat(au): add device config editor widget"
```

---

### Task 19: Widget penyusun layar utama

**Files:**
- Create: `frontend/lib/features/author/widgets/au_home_screen_editor.dart`
- Create: `frontend/test/au_home_screen_editor_test.dart`

**Step 1: Write the failing test**

```dart
import 'package:au_reader/features/author/models/au_modern_schema.dart';
import 'package:au_reader/features/author/widgets/au_home_screen_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const catalog = {
    'notes': 'Notes',
    'photos': 'Photos',
    'phone': 'Phone',
    'music': 'Music',
    'calendar': 'Calendar',
  };

  testWidgets('lists apps in three zones', (tester) async {
    final hs = AuHomeScreen(
      apps: ['notes', 'photos'],
      dock: ['phone'],
      widgets: ['calendar'],
      hidden: ['music'],
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AuHomeScreenEditor(
          homeScreen: hs,
          appCatalog: catalog,
          onChanged: (_) {},
        ),
      ),
    ));

    expect(find.text('Layar utama'), findsOneWidget);
    expect(find.text('Bottom bar'), findsOneWidget);
    expect(find.text('Disembunyikan'), findsOneWidget);
  });

  testWidgets('hiding an app moves it out of apps and into hidden', (tester) async {
    final hs = AuHomeScreen(apps: ['notes'], dock: [], widgets: [], hidden: []);
    AuHomeScreen? changed;

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AuHomeScreenEditor(
          homeScreen: hs,
          appCatalog: catalog,
          onChanged: (h) => changed = h,
        ),
      ),
    ));

    await tester.tap(find.byKey(const Key('au_hide_notes')));
    await tester.pump();

    expect(changed?.hidden, contains('notes'));
    expect(changed?.apps, isNot(contains('notes')));
  });

  testWidgets('reports when home screen is full', (tester) async {
    final hs = AuHomeScreen(
      apps: List.generate(12, (i) => 'app$i'),
      dock: [],
      widgets: [],
      hidden: [],
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AuHomeScreenEditor(
          homeScreen: hs,
          appCatalog: catalog,
          onChanged: (_) {},
        ),
      ),
    ));

    expect(find.text('Layar utama sudah penuh. Sembunyikan satu aplikasi dulu.'),
        findsOneWidget);
  });
}
```

**Step 2: Run test to verify it fails**

Run: `cd frontend && flutter test test/au_home_screen_editor_test.dart`
Expected: FAIL, "Target of URI doesn't exist"

**Step 3: Tulis widget**

Buat `AuHomeScreenEditor` dengan tiga seksi: `Layar utama`, `Bottom bar`, `Disembunyikan`. Tiap app adalah baris dengan tombol naik, tombol turun, dan tombol sembunyikan/tampilkan (key `au_hide_<appId>` dan `au_show_<appId>`).

Aturan yang harus dijaga:

- Maksimal 12 app di layar utama. Saat penuh, tampilkan "Layar utama sudah penuh. Sembunyikan satu aplikasi dulu."
- Maksimal 4 app di bottom bar. Saat penuh, tampilkan "Bottom bar sudah penuh. Sembunyikan satu aplikasi dulu."
- Menyembunyikan app memindahkannya ke `hidden` tanpa menghapus isinya

Aturan UI: tanpa emoji, tanpa em-dash.

**Step 4: Run test to verify it passes**

Run: `cd frontend && flutter test test/au_home_screen_editor_test.dart`
Expected: PASS

**Step 5: Commit**

```bash
git add frontend/lib/features/author/widgets/au_home_screen_editor.dart frontend/test/au_home_screen_editor_test.dart
git commit -m "feat(au): add home screen layout editor"
```

---

### Task 20: Widget editor alur dan pilihan

**Files:**
- Create: `frontend/lib/features/author/widgets/au_flow_editor.dart`
- Create: `frontend/test/au_flow_editor_test.dart`

**Step 1: Write the failing test**

```dart
import 'package:au_reader/features/author/models/au_modern_schema.dart';
import 'package:au_reader/features/author/widgets/au_flow_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows scene list and warns on dangling target', (tester) async {
    final flow = AuFlow(
      start: 'home',
      scenes: [
        AuScene(
          id: 'home',
          type: 'choice',
          title: '01 - Bukan tamu',
          choices: [AuChoice(text: 'jemput', to: 'ghost')],
        ),
      ],
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: AuFlowEditor(flow: flow, onChanged: (_) {})),
    ));

    expect(find.text('01 - Bukan tamu'), findsOneWidget);
    expect(find.textContaining('mengarah ke adegan yang tidak ada'), findsOneWidget);
  });

  testWidgets('adds a scene', (tester) async {
    final flow = AuFlow(start: '', scenes: []);
    AuFlow? changed;

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: AuFlowEditor(flow: flow, onChanged: (f) => changed = f)),
    ));

    await tester.tap(find.byKey(const Key('au_flow_add_scene')));
    await tester.pump();

    expect(changed?.scenes.length, 1);
  });

  testWidgets('warns when a choice scene has no choices', (tester) async {
    final flow = AuFlow(
      start: 'a',
      scenes: [AuScene(id: 'a', type: 'choice', title: 'Pilih')],
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: AuFlowEditor(flow: flow, onChanged: (_) {})),
    ));

    expect(find.textContaining('harus punya minimal satu pilihan'), findsOneWidget);
  });
}
```

**Step 2: Run test to verify it fails**

Run: `cd frontend && flutter test test/au_flow_editor_test.dart`
Expected: FAIL, "Target of URI doesn't exist"

**Step 3: Tulis widget**

Buat `AuFlowEditor` yang menampilkan:

- Daftar adegan dengan `title` dan `type` sebagai chip
- Tombol tambah adegan dengan key `au_flow_add_scene`
- Untuk adegan `choice`: daftar pilihan, tiap pilihan punya target `to` berupa dropdown berisi id adegan yang ada
- Peringatan langsung dengan teks mengandung "mengarah ke adegan yang tidak ada" bila `next` atau `choices[].to` menunjuk adegan yang tidak ada
- Peringatan "harus punya minimal satu pilihan" bila adegan bertipe `choice` tidak punya pilihan

Validasi ini mencerminkan validator Go di Task 8, sehingga penulis tahu lebih awal. Server tetap memvalidasi ulang sebagai pertahanan terakhir.

Aturan UI: tanpa emoji, tanpa em-dash.

**Step 4: Run test to verify it passes**

Run: `cd frontend && flutter test test/au_flow_editor_test.dart`
Expected: PASS

**Step 5: Commit**

```bash
git add frontend/lib/features/author/widgets/au_flow_editor.dart frontend/test/au_flow_editor_test.dart
git commit -m "feat(au): add flow and branching editor"
```

---

### Task 21: Rombak modern studio menjadi wizard

**Files:**
- Modify: `frontend/lib/features/author/screens/modern_studio_screen.dart`
- Create: `frontend/test/modern_studio_wizard_test.dart`

**Step 1: Write the failing test**

```dart
import 'package:au_reader/features/author/screens/modern_studio_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('wizard has the agreed five steps', () {
    expect(kModernStudioSteps, [
      'Detail cerita',
      'Karakter',
      'Tulis cerita',
      'Coba sebagai pembaca',
      'Terbitkan',
    ]);
  });
}
```

**Step 2: Run test to verify it fails**

Run: `cd frontend && flutter test test/modern_studio_wizard_test.dart`
Expected: FAIL, "kModernStudioSteps isn't defined"

**Step 3: Rombak layar**

Di `modern_studio_screen.dart`:

1. Tambahkan konstanta publik:

```dart
/// Lima langkah wizard studio AU Modern. Urutannya mengikuti alur yang sudah
/// terbukti di referensi: detail, karakter, tulis, coba, terbitkan.
const List<String> kModernStudioSteps = [
  'Detail cerita',
  'Karakter',
  'Tulis cerita',
  'Coba sebagai pembaca',
  'Terbitkan',
];
```

2. Ganti `TabController` menjadi stepper 5 langkah dengan label di atas.
3. Langkah 1 memakai `AuDeviceEditor` ditambah bagian meta (judul, kota, wilayah, deskripsi).
4. Langkah 2 memakai editor karakter yang disusun dari `AuCharacters`.
5. Langkah 3 memakai `AuFlowEditor` ditambah pemilih checkpoint yang sudah ada.
6. Langkah 4 memakai `ModernPhonePlayer` yang sudah ada sebagai test rig.
7. Langkah 5 memakai slug publik, revision, dan tombol terbit.

4. `_buildPhoneConfigPayload` dan `_buildAuScriptPayload` diubah memakai `PhoneDoc` dan `ScriptDoc` dari Task 16, sehingga selalu menulis `format_version: 2`.

5. Pertahankan semua yang sudah jalan: simpan via `author/series/:id` dan `author/episodes/:id`, kuota Free vs Pro, tombol Author Pro, dan test rig yang sudah ada.

Aturan UI: tanpa emoji, tanpa em-dash.

**Step 4: Run test to verify it passes**

Run: `cd frontend && flutter test test/modern_studio_wizard_test.dart`
Expected: PASS

**Step 5: Jalankan seluruh test dan analyzer**

Run: `cd frontend && flutter test && dart analyze lib`
Expected: semua test PASS, analyzer tanpa error

**Step 6: Commit**

```bash
git add frontend/lib/features/author/screens/modern_studio_screen.dart frontend/test/modern_studio_wizard_test.dart
git commit -m "feat(au): upgrade modern studio to five step wizard"
```

---

# FASE 5: STUDIO WEB

> **STATUS: SUDAH DIKERJAKAN.** `web_app/app/author/episodes/[id]/modern-studio/page.tsx` sudah +1.710 baris dan `classic-studio/page.tsx` sudah +111 baris. Task 22-23 berfungsi sebagai **daftar verifikasi dan dokumentasi**. Yang masih perlu: modul `web_app/lib/au-schema.ts` sebagai cerminan skema (Task 22), dan memastikan `characters` tidak diduplikasi (Task 30).

Web mendapat editor AU Modern penuh dengan backend dan skema yang sama. Ini yang membuktikan "satu backend, dua UI".

**Prinsip:** web bukan salinan Flutter. Pakai komponen dan klien HTTP yang sudah ada di `web_app`.

---

### Task 22: Modul skema TypeScript

**Files:**
- Create: `web_app/lib/au-schema.ts`
- Create: `web_app/lib/au-schema.test.ts` (hanya bila test runner sudah tersedia)

**Step 1: Cek dulu apakah test runner tersedia**

Run: `cd web_app && grep -A20 devDependencies package.json`
Expected: lihat apakah `vitest` atau `jest` ada. Bila TIDAK ada, jangan pasang paket baru tanpa persetujuan user. Sebagai gantinya lewati Step 2 dan Step 4, lalu verifikasi lewat `npx tsc --noEmit` di Step 5. Catat sebagai prasyarat di laporan akhir.

**Step 2: Write the failing test** (bila vitest ada)

```ts
import { describe, expect, it } from "vitest";
import {
  AU_SCENE_TYPES,
  emptyPhoneDoc,
  emptyScriptDoc,
  normalizePhoneDoc,
  validatePhoneDoc,
} from "./au-schema";

describe("au-schema", () => {
  it("creates a v2 phone doc", () => {
    const doc = emptyPhoneDoc();
    expect(doc.format_version).toBe(2);
    expect(doc.device).toBeDefined();
  });

  it("creates a v2 script doc", () => {
    const doc = emptyScriptDoc();
    expect(doc.format_version).toBe(2);
    expect(doc.flow).toBeDefined();
  });

  it("normalizes a legacy v1 phone doc", () => {
    const doc = normalizePhoneDoc({
      passcode: "1212",
      story_clock: "23:15",
      wallpaper_url: "assets/w.svg",
    });
    expect(doc.format_version).toBe(2);
    expect(doc.device?.passcode).toBe("1212");
    expect(doc.device?.start_minute).toBe(1395);
    expect(doc.device?.wallpapers).toEqual(["assets/w.svg"]);
  });

  it("exposes the seven scene types", () => {
    expect(AU_SCENE_TYPES).toHaveLength(7);
    expect(AU_SCENE_TYPES).toContain("choice");
    expect(AU_SCENE_TYPES).toContain("chat");
  });

  it("reports friendly validation errors", () => {
    const doc = emptyPhoneDoc();
    doc.device!.passcode = "abcd";
    const errors = validatePhoneDoc(doc);
    expect(errors).toContain("Kode buka hanya boleh berisi angka.");
  });
});
```

**Step 3: Run test to verify it fails**

Run: `cd web_app && npx vitest run lib/au-schema.test.ts`
Expected: FAIL, module not found

**Step 4: Tulis modul**

Buat `web_app/lib/au-schema.ts` berisi:

- `AU_SCENE_TYPES` dengan 7 nilai yang sama dengan Go
- Interface `PhoneDoc`, `AuDevice`, `AuHomeScreen`, `AuMeta`, `AuCharacters`, `ScriptDoc`, `AuFlow`, `AuScene`, `AuLine`, `AuChoice`, `AuEnding`
- `emptyPhoneDoc()`, `emptyScriptDoc()`
- `normalizePhoneDoc(raw)` dan `normalizeScriptDoc(raw)` yang menerima v1 datar dan mengembalikan v2
- `validatePhoneDoc(doc)` dan `validateScriptDoc(doc)` yang menghasilkan daftar pesan error ramah pengguna, sama persis dengan pesan di Go

**Aturan penting:** modul ini adalah cerminan Go untuk umpan balik cepat, bukan pengganti. Server tetap memvalidasi. Jangan pernah menaruh keputusan otorisasi atau kuota di sini.

**Step 5: Run test / type check**

Run: `cd web_app && npx vitest run lib/au-schema.test.ts` (bila test runner ada)
atau: `cd web_app && npx tsc --noEmit`
Expected: PASS atau tanpa error tipe

**Step 6: Commit**

```bash
git add web_app/lib/au-schema.ts web_app/lib/au-schema.test.ts
git commit -m "feat(au): add typescript schema mirror for web studio"
```

---

### Task 23: Editor AU Modern di web (perluas yang sudah ada)

**PENTING:** `web_app/app/author/episodes/[id]/modern-studio/page.tsx` SUDAH ADA (29.813 byte) dan sudah dipakai. JANGAN buat halaman baru di path lain. Perluas file yang ada.

**Files:**
- Create: `web_app/components/studio/au-device-panel.tsx`
- Create: `web_app/components/studio/au-home-screen-panel.tsx`
- Create: `web_app/components/studio/au-flow-panel.tsx`
- Modify: `web_app/app/author/episodes/[id]/modern-studio/page.tsx`
- Modify: `web_app/app/author/builder/page.tsx` (arahkan tautan ke editor yang sudah ada)

**Step 1: Pelajari halaman yang sudah ada dulu**

Run: `cd web_app && sed -n '1,80p' "app/author/episodes/[id]/modern-studio/page.tsx" && ls components && sed -n '1,60p' lib/api-client.ts`
Expected: pahami struktur tab yang sudah ada, `apiGet`/`apiPost`, dan komponen input yang tersedia. Pakai pola yang sama. Jangan membuat klien HTTP baru.

**Step 2: Tulis panel device**

`components/studio/au-device-panel.tsx` menampilkan field yang sama dengan `AuDeviceEditor` Flutter: nama perangkat, judul halaman, tanggal, jam mulai, kode buka, petunjuk, bingkai, tema, font. Menerima `value: PhoneDoc` dan `onChange`. Pakai tipe dari `lib/au-schema.ts` (Task 22).

**Step 3: Tulis panel home screen dan flow**

- `au-home-screen-panel.tsx` mengatur tiga zona (Home screen, Bottom bar, Hidden) dengan tombol naik, turun, dan pindah zona. Maksimal 12 di layar utama, 4 di bottom bar.
- `au-flow-panel.tsx` mengatur Scene List dan Story Map: daftar adegan dengan reorder (naik, turun, pindah ke urutan `#X`), sisipkan adegan di antara dua adegan, dan editor pilihan bercabang. Tampilkan peringatan bila target `next` atau `choices[].to` tidak ditemukan.

Keduanya mencerminkan widget Flutter di Task 19 dan Task 20.

**Step 4: Rombak tab menjadi 5 langkah**

Di `modern-studio/page.tsx`, susun ulang menjadi 5 langkah dengan label yang sama dengan Flutter:
`Detail cerita`, `Karakter`, `Tulis cerita`, `Apps`, `Coba sebagai pembaca dan Terbitkan`.

Pertahankan yang sudah jalan: `handlePublish` yang ada, dan pemuatan data episode. Jangan hapus logika yang sudah bekerja.

**Step 5: Arahkan builder hub**

Di `web_app/app/author/builder/page.tsx`, pastikan tautan menunjuk ke `/author/episodes/[id]/modern-studio` yang sudah ada, bukan path baru.

**Step 6: Verifikasi build**

Run: `cd web_app && npx tsc --noEmit && npm run build`
Expected: build sukses tanpa error tipe

**Step 7: Commit**

```bash
git add web_app/components/studio "web_app/app/author/episodes/[id]/modern-studio/page.tsx" web_app/app/author/builder/page.tsx
git commit -m "feat(au): extend web modern studio with schema panels"
```

---

# FASE 6: PLAYER PEMBACA

> **STATUS: SUDAH DIKERJAKAN.** `modern_phone_player.dart` sudah +2.118 baris, `reading_screen.dart` sudah +436 baris, `modern-phone-player.tsx` sudah +1.196 baris, dan `read/[seriesId]/[episodeId]/page.tsx` sudah +177 baris. Auto-save, fullscreen, restart dialog, call overlay, dan ending blackout sudah jalan. Task 24-27 berfungsi sebagai **daftar verifikasi dan dokumentasi**. Yang masih perlu: sinkronisasi progres ke server (Task 31).

Player memainkan alur baru (`flow`, pilihan, panggilan, ending) sambil tetap memainkan cerita checkpoint lama.

**Ini fase terpisah karena player sudah berjalan dan tidak boleh rusak.** Kerjakan hanya setelah Fase 1 sampai 5 stabil.

---

### Task 24: Runtime alur di player

Logika alur dipisah dari widget supaya bisa diuji tanpa merender UI.

**Files:**
- Create: `frontend/lib/features/reader/widgets/modern_player_flow.dart`
- Create: `frontend/test/modern_player_flow_test.dart`

**Step 1: Write the failing test**

```dart
import 'package:au_reader/features/reader/widgets/modern_player_flow.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FlowRuntime', () {
    test('starts at the declared start scene', () {
      final rt = FlowRuntime.fromJson({
        'format_version': 2,
        'flow': {
          'start': 'a',
          'scenes': [
            {'id': 'a', 'type': 'chat'},
            {'id': 'b', 'type': 'photo'},
          ],
        },
      });
      expect(rt.current.id, 'a');
    });

    test('follows choices to the chosen target', () {
      final rt = FlowRuntime.fromJson({
        'format_version': 2,
        'flow': {
          'start': 'a',
          'scenes': [
            {
              'id': 'a',
              'type': 'choice',
              'choices': [
                {'text': 'x', 'to': 'b'}
              ],
            },
            {'id': 'b', 'type': 'photo'},
          ],
        },
      });
      rt.choose(0);
      expect(rt.current.id, 'b');
    });

    test('accumulates points across choices', () {
      final rt = FlowRuntime.fromJson({
        'format_version': 2,
        'flow': {
          'start': 'a',
          'scenes': [
            {
              'id': 'a',
              'type': 'choice',
              'choices': [
                {'text': 'x', 'to': 'b', 'point': 3}
              ],
            },
            {'id': 'b', 'type': 'photo'},
          ],
        },
      });
      rt.choose(0);
      expect(rt.points, 3);
    });

    test('resolves ending once threshold is met', () {
      final rt = FlowRuntime.fromJson({
        'format_version': 2,
        'flow': {
          'start': 'a',
          'scenes': [
            {
              'id': 'a',
              'type': 'choice',
              'choices': [
                {'text': 'x', 'to': 'a', 'point': 10}
              ],
            }
          ],
          'endings': {
            'good': {'title': 'Bagus'}
          },
          'ending_threshold': 10,
        },
      });
      rt.choose(0);
      expect(rt.resolvedEnding?.title, 'Bagus');
    });

    test('falls back to legacy checkpoints when no flow', () {
      final rt = FlowRuntime.fromJson({
        'checkpoints': [
          {
            'id': 1,
            'scenes': [
              {'id': 's1', 'type': 'chat'}
            ]
          }
        ]
      });
      expect(rt.usesLegacyCheckpoints, isTrue);
      expect(rt.checkpoints.length, 1);
    });
  });
}
```

**Step 2: Run test to verify it fails**

Run: `cd frontend && flutter test test/modern_player_flow_test.dart`
Expected: FAIL, "Target of URI doesn't exist"

**Step 3: Tulis runtime alur**

Buat `FlowRuntime` yang menyediakan:

- `fromJson(Map)` yang mendeteksi `flow` atau jatuh ke `checkpoints`
- `current` adegan aktif
- `choose(int index)` memindah ke `choices[index].to` dan menambah `point` ke akumulasi
- `advance()` memindah ke `next`
- `points` akumulasi
- `resolvedEnding` yang mengevaluasi ending begitu `points >= ending_threshold`
- `usesLegacyCheckpoints` dan `checkpoints` untuk dokumen lama

**Step 4: Run test to verify it passes**

Run: `cd frontend && flutter test test/modern_player_flow_test.dart`
Expected: PASS

**Step 5: Commit**

```bash
git add frontend/lib/features/reader/widgets/modern_player_flow.dart frontend/test/modern_player_flow_test.dart
git commit -m "feat(au): add flow runtime for modern reader player"
```

---

### Task 25: Sambungkan runtime alur ke player yang ada

**Files:**
- Modify: `frontend/lib/features/reader/widgets/modern_phone_player.dart`
- Create: `frontend/test/modern_player_integration_test.dart`

**Step 1: Write the failing test**

```dart
import 'package:au_reader/features/reader/widgets/modern_phone_player.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('legacy checkpoint story still renders', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ModernPhonePlayer(
          auScript: {
            'checkpoints': [
              {
                'id': 1,
                'title': 'CP1',
                'scenes': [
                  {
                    'type': 'chat',
                    'contact': 'Hanni',
                    'messages': [
                      {'text': 'hai', 'sender': 'them'}
                    ],
                  }
                ],
              }
            ],
          },
          phoneConfig: const {'story_clock': '23:15'},
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('hai'), findsOneWidget);
  });

  testWidgets('flow story renders first scene', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ModernPhonePlayer(
          auScript: {
            'format_version': 2,
            'flow': {
              'start': 'a',
              'scenes': [
                {
                  'id': 'a',
                  'type': 'chat',
                  'contact': 'Hanni',
                  'messages': [
                    {'text': 'min', 'sender': 'them'}
                  ],
                }
              ],
            },
          },
          phoneConfig: const {'story_clock': '23:15'},
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('min'), findsOneWidget);
  });
}
```

**Step 2: Run test to verify it fails**

Run: `cd frontend && flutter test test/modern_player_integration_test.dart`
Expected: Test pertama PASS (perilaku lama), test kedua FAIL (flow belum dibaca).

**Step 3: Sambungkan runtime**

Di `modern_phone_player.dart`:

1. Buat `FlowRuntime` dari `widget.auScript` sekali di `initState`.
2. Bila `usesLegacyCheckpoints` benar, pertahankan jalur lama persis (checkpoint, `_activeCheckpointIdx`, navigasi antar checkpoint). Jangan ubah apa pun di jalur ini.
3. Bila ada `flow`, pakai `runtime.current` untuk menentukan adegan yang dirender, `runtime.choose(i)` untuk pilihan, dan `runtime.advance()` untuk `next`.
4. Tampilkan `runtime.resolvedEnding` saat ada, memakai `endingPresentation` sebagai petunjuk tampilan.

**Yang WAJIB dijaga:** semua scene type lama (`chat`, `tweet`, `narasi`/`narrative`, `image`) tetap dirender seperti sebelumnya.

**Step 4: Run test to verify it passes**

Run: `cd frontend && flutter test test/modern_player_integration_test.dart`
Expected: kedua test PASS

**Step 5: Jalankan seluruh test dan analyzer**

Run: `cd frontend && flutter test && dart analyze lib`
Expected: semua PASS, analyzer bersih

**Step 6: Commit**

```bash
git add frontend/lib/features/reader/widgets/modern_phone_player.dart frontend/test/modern_player_integration_test.dart
git commit -m "feat(au): play flow scenes in modern reader player"
```

---

### Task 26: Paritas web player dan runtime alur web

Player web sudah ada di `web_app/components/reader/modern-phone-player.tsx` dan dipakai `web_app/app/read/[seriesId]/[episodeId]/page.tsx:535`. Task ini menambahkan kemampuan memainkan `flow` tanpa merusak jalur checkpoint yang sudah jalan.

**Files:**
- Create: `web_app/components/reader/modern-player-flow.ts` (cerminan `modern_player_flow.dart`)
- Create: `web_app/components/reader/modern-player-flow.test.ts` (bila test runner tersedia)
- Modify: `web_app/components/reader/modern-phone-player.tsx`

**Step 1: Cek test runner dulu**

Run: `cd web_app && grep -A20 devDependencies package.json`
Expected: lihat apakah `vitest` atau `jest` ada. Bila TIDAK ada, jangan pasang dependency baru tanpa persetujuan user. Lewati Step 3 dan Step 5, verifikasi lewat `npx tsc --noEmit` saja.

**Step 2: Tulis runtime alur web**

`modern-player-flow.ts` mencerminkan `modern_player_flow.dart` dari Task 24:

- `createFlowRuntime(raw)` mendeteksi `flow` atau jatuh ke `checkpoints`
- `current` adegan aktif
- `choose(index)` pindah ke `choices[index].to` dan menambah `point`
- `advance()` pindah ke `next`
- `points` akumulasi
- `resolvedEnding` dievaluasi saat `points >= ending_threshold`
- `usesLegacyCheckpoints` dan `checkpoints`

Logika ini harus **identik perilakunya** dengan versi Dart. Kalau berbeda, pembaca web dan app akan melihat cerita berbeda, dan itu bug yang sulit dilacak.

**Step 3: Write the failing test** (bila vitest ada)

```ts
import { describe, expect, it } from "vitest";
import { createFlowRuntime } from "./modern-player-flow";

describe("web flow runtime", () => {
  it("starts at the declared start scene", () => {
    const rt = createFlowRuntime({
      format_version: 2,
      flow: {
        start: "a",
        scenes: [
          { id: "a", type: "chat" },
          { id: "b", type: "photo" },
        ],
      },
    });
    expect(rt.current.id).toBe("a");
  });

  it("follows choices and accumulates points", () => {
    const rt = createFlowRuntime({
      format_version: 2,
      flow: {
        start: "a",
        scenes: [
          {
            id: "a",
            type: "choice",
            choices: [{ text: "x", to: "b", point: 3 }],
          },
          { id: "b", type: "photo" },
        ],
      },
    });
    rt.choose(0);
    expect(rt.current.id).toBe("b");
    expect(rt.points).toBe(3);
  });

  it("resolves the ending at threshold", () => {
    const rt = createFlowRuntime({
      format_version: 2,
      flow: {
        start: "a",
        scenes: [
          { id: "a", type: "choice", choices: [{ text: "x", to: "a", point: 10 }] },
        ],
        endings: { good: { title: "Bagus" } },
        ending_threshold: 10,
      },
    });
    rt.choose(0);
    expect(rt.resolvedEnding?.title).toBe("Bagus");
  });

  it("falls back to legacy checkpoints", () => {
    const rt = createFlowRuntime({
      checkpoints: [{ id: 1, scenes: [{ id: "s1", type: "chat" }] }],
    });
    expect(rt.usesLegacyCheckpoints).toBe(true);
    expect(rt.checkpoints).toHaveLength(1);
  });
});
```

**Step 4: Run test to verify it fails**

Run: `cd web_app && npx vitest run components/reader/modern-player-flow.test.ts`
Expected: FAIL, module not found

**Step 5: Sambungkan ke player web**

Di `modern-phone-player.tsx`:

1. Buat runtime dari props script sekali saat mount (`useMemo` atau `useState`).
2. Bila `usesLegacyCheckpoints` benar, pertahankan jalur checkpoint yang sudah ada. Jangan ubah.
3. Bila ada `flow`, pakai `runtime.current` untuk adegan aktif, `runtime.choose(i)` untuk pilihan, dan `runtime.advance()` untuk `next`.
4. Tampilkan `runtime.resolvedEnding` saat ada.

**Yang WAJIB dijaga:** semua scene type lama (`chat`, `tweet`, `narasi`, `image`) dan semua app yang sudah dirender tetap berjalan seperti sebelumnya.

**Step 6: Run test and build**

Run: `cd web_app && npx vitest run components/reader/modern-player-flow.test.ts && npx tsc --noEmit && npm run build`
Expected: test PASS, build sukses

**Step 7: Commit**

```bash
git add web_app/components/reader/modern-player-flow.ts web_app/components/reader/modern-player-flow.test.ts web_app/components/reader/modern-phone-player.tsx
git commit -m "feat(au): play flow scenes in web modern phone player"
```

---

### Task 27: Reorder adegan di studio AU Klasik

Rencana UI menyebut fitur ini untuk AU Klasik juga. Ini nilai tambah nyata dan tidak menyentuh model AU Modern.

**Files:**
- Modify: `frontend/lib/features/author/screens/classic_studio_screen.dart`
- Modify: `web_app/app/author/episodes/[id]/classic-studio/page.tsx`
- Create: `frontend/test/classic_studio_reorder_test.dart`

**Step 1: Write the failing test**

```dart
import 'package:flutter_test/flutter_test.dart';

// Helper murni supaya logika reorder bisa diuji tanpa merender UI.
List<T> moveItem<T>(List<T> items, int from, int to) {
  if (from < 0 || from >= items.length) return List<T>.of(items);
  if (to < 0 || to >= items.length) return List<T>.of(items);
  final copy = List<T>.of(items);
  final item = copy.removeAt(from);
  copy.insert(to, item);
  return copy;
}

void main() {
  test('moving an item up swaps correctly', () {
    expect(moveItem(['a', 'b', 'c'], 1, 0), ['b', 'a', 'c']);
  });

  test('moving an item down swaps correctly', () {
    expect(moveItem(['a', 'b', 'c'], 0, 2), ['b', 'c', 'a']);
  });

  test('moving to the same index changes nothing', () {
    expect(moveItem(['a', 'b', 'c'], 1, 1), ['a', 'b', 'c']);
  });

  test('out of range index is ignored safely', () {
    expect(moveItem(['a', 'b'], 5, 0), ['a', 'b']);
    expect(moveItem(['a', 'b'], 0, 9), ['a', 'b']);
  });
}
```

**Step 2: Run test to verify it fails**

Run: `cd frontend && flutter test test/classic_studio_reorder_test.dart`
Expected: FAIL hanya bila helper belum ada di file yang tepat. Pindahkan `moveItem` ke `frontend/lib/features/author/widgets/au_reorder.dart` lalu impor di test.

**Step 3: Tambahkan reorder ke studio klasik**

Di `classic_studio_screen.dart` (1038 baris, sudah ada):

- Tambahkan `ReorderableListView` pada daftar blok
- Tambahkan tombol naik dan turun per blok
- Tambahkan aksi "pindah ke urutan #X" lewat dialog input nomor
- Tambahkan tombol sisipkan blok di antara dua blok

Gunakan palet dan komponen yang sudah dipakai file itu. Jangan ubah cara penyimpanan blok.

**Step 4: Paritas di web**

Di `web_app/app/author/episodes/[id]/classic-studio/page.tsx` (527 baris, sudah ada), tambahkan tombol naik, turun, dan pindah ke urutan `#X` dengan pola yang sama. Jangan ubah format penyimpanan.

**Step 5: Run tests and analyzers**

Run: `cd frontend && flutter test test/classic_studio_reorder_test.dart && dart analyze lib`
Run: `cd web_app && npx tsc --noEmit`
Expected: PASS dan bersih

**Step 6: Commit**

```bash
git add frontend/lib/features/author/widgets/au_reorder.dart frontend/lib/features/author/screens/classic_studio_screen.dart frontend/test/classic_studio_reorder_test.dart "web_app/app/author/episodes/[id]/classic-studio/page.tsx"
git commit -m "feat(au): add scene reordering to classic studio"
```

---

# FASE 7: REKONSILIASI, VALIDASI, DAN SINKRONISASI

Fase ini **wajib** karena UI sudah dikerjakan lebih dulu daripada backend. Tanpa fase ini, ada dokumen yang tersimpan tanpa validasi, data karakter yang bisa berbeda antar dua tempat, dan progres pembaca yang hilang saat ganti perangkat.

Kerjakan setelah Fase 1, 2, dan 3. Fase 4, 5, dan 6 sudah selesai.

---

### Task 29: Daftarkan key baru yang sudah ditulis UI

UI sudah menulis key baru ke `phone_config` tapi paket `modernau` belum mengenalinya. Tanpa task ini, validator akan menolak dokumen yang sebenarnya sah.

**Files:**
- Modify: `backend_golang/pkg/modernau/schema.go`
- Modify: `backend_golang/pkg/modernau/normalize.go`
- Test: `backend_golang/pkg/modernau/schema_test.go`
- Test: `backend_golang/pkg/modernau/normalize_test.go`

**Step 1: Write the failing test**

```go
func TestDeviceCarriesStudioFields(t *testing.T) {
	d := Device{
		Owner:       "Laras",
		City:        "Jakarta",
		WeatherTemp: "24",
		WeatherCond: "Hujan Ringan",
		ChatApp:     "whatsapp",
	}
	b, _ := json.Marshal(d)
	s := string(b)
	for _, want := range []string{
		`"owner":"Laras"`,
		`"city":"Jakarta"`,
		`"weather_temp":"24"`,
		`"weather_cond":"Hujan Ringan"`,
		`"chat_app":"whatsapp"`,
	} {
		if !strings.Contains(s, want) {
			t.Fatalf("missing %s in %s", want, s)
		}
	}
}
```

```go
func TestNormalizeCarriesStudioFields(t *testing.T) {
	v1 := `{
		"phone_owner": "Laras",
		"city": "Jakarta",
		"weather_temp": "24°",
		"weather_cond": "Hujan Ringan",
		"appearance": "dark",
		"chat_app": "whatsapp"
	}`
	out, err := NormalizeToV2(v1, KindPhone)
	if err != nil {
		t.Fatal(err)
	}
	var doc PhoneDoc
	if err := json.Unmarshal([]byte(out), &doc); err != nil {
		t.Fatal(err)
	}
	if doc.Device == nil {
		t.Fatal("device missing")
	}
	if doc.Device.Owner != "Laras" {
		t.Fatalf("owner = %q", doc.Device.Owner)
	}
	if doc.Device.City != "Jakarta" {
		t.Fatalf("city = %q", doc.Device.City)
	}
	if doc.Device.WeatherTemp != "24°" {
		t.Fatalf("weather_temp = %q", doc.Device.WeatherTemp)
	}
	if doc.Device.Appearance != "dark" {
		t.Fatalf("appearance = %q", doc.Device.Appearance)
	}
	if doc.Device.ChatApp != "whatsapp" {
		t.Fatalf("chat_app = %q", doc.Device.ChatApp)
	}
}
```

**Step 2: Run test to verify it fails**

Run: `cd backend_golang && go test ./pkg/modernau/ -run 'TestDeviceCarries|TestNormalizeCarries' -v`
Expected: FAIL, "unknown field Owner"

**Step 3: Tambahkan field ke Device**

Di `schema.go`, tambahkan ke struct `Device`:

```go
	// Field berikut sudah ditulis Studio sejak awal, jadi harus dikenali
	// agar normalizer dan validator tidak menolak dokumen yang sah.
	Owner       string `json:"owner,omitempty"`
	City        string `json:"city,omitempty"`
	WeatherTemp string `json:"weather_temp,omitempty"`
	WeatherCond string `json:"weather_cond,omitempty"`
	ChatApp     string `json:"chat_app,omitempty"`
```

**Step 4: Pindahkan di normalizer**

Di `normalize.go`, di dalam `normalizePhone`, tambahkan ke konstruksi `Device`:

```go
		Owner:       str(p["phone_owner"]),
		City:        str(p["city"]),
		WeatherTemp: str(p["weather_temp"]),
		WeatherCond: str(p["weather_cond"]),
		ChatApp:     str(p["chat_app"]),
```

Di `project.go`, di dalam `projectPhone`, tambahkan ke `out`:

```go
		if d.Owner != "" {
			out["phone_owner"] = d.Owner
		}
		if d.City != "" {
			out["city"] = d.City
		}
		if d.WeatherTemp != "" {
			out["weather_temp"] = d.WeatherTemp
		}
		if d.WeatherCond != "" {
			out["weather_cond"] = d.WeatherCond
		}
		if d.ChatApp != "" {
			out["chat_app"] = d.ChatApp
		}
```

**Step 5: Tambahkan tipe adegan ending**

Di `schema.go`, tambahkan konstanta dan masukkan ke daftar yang sah:

```go
	SceneEnding = "ending"
```

Perbarui `validateSceneType` di `validate.go` supaya `SceneEnding` diterima.

**Step 6: Run tests**

Run: `cd backend_golang && go test ./pkg/modernau/ -v`
Expected: PASS

**Step 7: Commit**

```bash
git add backend_golang/pkg/modernau/
git commit -m "feat(au): recognise studio phone fields and ending scene"
```

---

### Task 30: Hentikan duplikasi characters

Sekarang `characters` dikirim dua kali: di dalam `phone_config` (baris 229 `modern_studio_screen.dart`) dan sebagai field terpisah (baris 252). Kolom `cnt_series.characters` dan `phone_config.characters` bisa berbeda, dan player membaca yang mana pun bisa tidak konsisten.

**Files:**
- Modify: `frontend/lib/features/author/screens/modern_studio_screen.dart`
- Modify: `web_app/app/author/episodes/[id]/modern-studio/page.tsx`
- Test: `frontend/test/modern_studio_payload_test.dart`

**Step 1: Write the failing test**

```dart
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';

// Salinan kecil dari logika builder supaya kontrak payload bisa diuji
// tanpa merender seluruh layar studio.
Map<String, dynamic> buildCharactersPayload(List<Map<String, dynamic>> chars) =>
    <String, dynamic>{'characters': chars};

void main() {
  test('phone_config payload must not carry characters', () {
    final phoneConfig = <String, dynamic>{
      'story_clock': '23:15',
      'passcode': '1212',
    };
    expect(phoneConfig.containsKey('characters'), isFalse);
  });

  test('characters travel in their own field', () {
    final payload = buildCharactersPayload([
      {'id': 'Laras', 'name': 'Laras', 'role': 'owner'},
    ]);
    expect(payload['characters'], hasLength(1));
    expect(jsonEncode(payload).contains('Laras'), isTrue);
  });
}
```

**Step 2: Run test to verify it fails**

Run: `cd frontend && flutter test test/modern_studio_payload_test.dart`
Expected: PASS untuk test pertama, tapi ini belum membuktikan apa pun. Test sesungguhnya adalah Step 3.

**Step 3: Hapus characters dari phone_config payload**

Di `modern_studio_screen.dart`, hapus baris `'characters': _characters,` dari `_buildPhoneConfigPayload()` (baris 229). Biarkan `'characters': jsonEncode(_characters)` di body PUT (baris 252) tetap ada. Kolom `cnt_series.characters` adalah sumber kebenaran.

Alasan: ada satu tempat untuk karakter. Player sudah menerima `characters` sebagai parameter terpisah dari `reading_screen.dart:526`, bukan dari `phone_config`.

**Step 4: Lakukan hal sama di web**

Di `web_app/app/author/episodes/[id]/modern-studio/page.tsx`, pastikan `characters` tidak ditulis ke dalam objek `phone_config`. Cari `characters` di dalam blok yang menyusun payload phone config, lalu keluarkan.

**Step 5: Kompatibilitas mundur**

Untuk cerita lama yang sudah menyimpan `characters` di dalam `phone_config`, tambahkan pembacaan cadangan di backend. Di `normalizePhone`, setelah memproses `doc.Characters`, masih boleh membaca `p["characters"]` sebagai fallback bila kolom terpisah kosong. **Jangan hapus** logika itu, karena dibutuhkan dokumen lama.

**Step 6: Run tests and analyzer**

Run: `cd frontend && flutter test test/modern_studio_payload_test.dart && dart analyze lib`
Run: `cd web_app && npx tsc --noEmit`
Expected: PASS dan bersih

**Step 7: Commit**

```bash
git add frontend/lib/features/author/screens/modern_studio_screen.dart frontend/test/modern_studio_payload_test.dart "web_app/app/author/episodes/[id]/modern-studio/page.tsx"
git commit -m "fix(au): stop duplicating characters in phone config"
```

---

### Task 31: Sinkronisasi progres baca ke server

Auto-save sekarang hanya di perangkat. Ganti perangkat berarti progres hilang. Ini masalah nyata untuk pembaca yang membaca di ponsel lalu buka di web.

**Files:**
- Create: `backend_golang/controllers/reader/au_progress_controller.go`
- Create: `backend_golang/controllers/reader/au_progress_controller_test.go`
- Modify: `backend_golang/routes/api.go`
- Modify: `frontend/lib/features/reader/screens/reading_screen.dart`
- Modify: `web_app/app/read/[seriesId]/[episodeId]/page.tsx`

**Step 1: Write the failing test**

```go
package reader

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/gin-gonic/gin"
)

func TestAuProgressPayloadRoundTrip(t *testing.T) {
	state := AuProgressState{
		Mode:            "modern",
		CheckpointIdx:   2,
		RevealedMessages: 14,
		PinUnlocked:     true,
		ActiveApp:       "messages",
		UnlockedNotes:   []string{"note-1"},
		PhoneScreen:     "homescreen",
	}
	b, err := json.Marshal(state)
	if err != nil {
		t.Fatal(err)
	}
	var back AuProgressState
	if err := json.Unmarshal(b, &back); err != nil {
		t.Fatal(err)
	}
	if back.CheckpointIdx != 2 || back.RevealedMessages != 14 || !back.PinUnlocked {
		t.Fatalf("round trip lost data: %+v", back)
	}
	if len(back.UnlockedNotes) != 1 || back.UnlockedNotes[0] != "note-1" {
		t.Fatalf("unlocked notes lost: %+v", back.UnlockedNotes)
	}
}

func TestAuProgressRejectsUnknownMode(t *testing.T) {
	bad := `{"mode":"teleport","checkpoint_idx":0}`
	var s AuProgressState
	if err := json.Unmarshal([]byte(bad), &s); err != nil {
		t.Fatal(err)
	}
	if err := validateAuProgressMode(s.Mode); err == nil {
		t.Fatal("expected error for unknown mode")
	}
}

func TestAuProgressClassicModeCarriesScroll(t *testing.T) {
	raw := `{"mode":"classic","last_read_block":7,"scroll_offset":412.5}`
	var s AuProgressState
	if err := json.Unmarshal([]byte(raw), &s); err != nil {
		t.Fatal(err)
	}
	if err := validateAuProgressMode(s.Mode); err != nil {
		t.Fatalf("classic mode must be valid: %v", err)
	}
	if s.LastReadBlock != 7 || s.ScrollOffset != 412.5 {
		t.Fatalf("classic fields lost: %+v", s)
	}
	_ = strings.TrimSpace
	_ = http.MethodGet
	_ = httptest.NewRecorder
	_ = gin.New
}
```

**Step 2: Run test to verify it fails**

Run: `cd backend_golang && go test ./controllers/reader/ -run TestAuProgress -v`
Expected: FAIL, "undefined: AuProgressState"

**Step 3: Tulis state dan controller**

```go
package reader

import (
	"context"
	"encoding/json"
	"net/http"
	"strconv"

	"aureader/backend/errorhandler"
	"aureader/backend/helper"
	"aureader/backend/middleware"

	"github.com/gin-gonic/gin"
)

// AuProgressState adalah posisi baca pembaca. Aman disimpan sebagai JSONB
// karena bentuknya berubah seiring fitur baru, dan tidak pernah dipakai untuk
// query relasional.
//
// Mode "modern" memakai checkpoint, scene, dan state ponsel.
// Mode "classic" memakai posisi blok dan offset gulir.
type AuProgressState struct {
	Mode             string   `json:"mode"` // modern | classic
	CheckpointIdx    int      `json:"checkpoint_idx,omitempty"`
	SceneIdx         int      `json:"scene_idx,omitempty"`
	RevealedMessages int      `json:"revealed_messages,omitempty"`
	PinUnlocked      bool     `json:"pin_unlocked,omitempty"`
	ActiveApp        string   `json:"active_app,omitempty"`
	PhoneScreen      string   `json:"phone_screen,omitempty"`
	UnlockedNotes    []string `json:"unlocked_notes,omitempty"`
	LastReadBlock    int      `json:"last_read_block,omitempty"`
	ScrollOffset     float64  `json:"scroll_offset,omitempty"`
}

// validateAuProgressMode memastikan mode hanya salah satu dari yang didukung.
// Pesannya ramah pengguna karena bisa muncul di antarmuka.
func validateAuProgressMode(mode string) error {
	switch mode {
	case "modern", "classic":
		return nil
	}
	return errorhandler.NewValidation("Jenis progres bacaan tidak dikenali.")
}
```

Tambahkan handler `GetAuProgress` dan `SaveAuProgress` yang memakai `middleware.GetUserID(c)`, membaca `seriesId` dan `episodeId` dari parameter, memvalidasi mode, lalu menyimpan ke tabel progres yang sudah ada. **Gunakan tabel progres yang sudah ada, jangan buat tabel baru.** Cek dulu nama tabel dan kolomnya:

Run: `cd backend_golang && grep -rn 'TableName' models/tracking.go | head -5 && grep -rn 'Progress' models/tracking.go | head -20`

Sesuaikan dengan kolom yang tersedia. Bila tabel progres hanya menyimpan persentase, simpan state lengkap di kolom JSONB baru lewat migrasi aditif di Step 4.

**Step 4: Migrasi aditif bila perlu**

Bila belum ada kolom JSONB untuk state baca:

```sql
-- Menyimpan posisi baca AU lengkap. ADDITIVE, nullable, tanpa mengubah baris
-- yang sudah ada. Pembaca lama tetap jalan: kolom kosong berarti belum ada
-- state server, dan klien memakai state lokalnya.
ALTER TABLE trk_reading_progress
    ADD COLUMN IF NOT EXISTS au_state JSONB;

CREATE INDEX IF NOT EXISTS idx_reading_progress_au_state
    ON trk_reading_progress USING GIN (au_state)
    WHERE au_state IS NOT NULL;
```

Sesuaikan nama tabel dengan yang sebenarnya ada di `models/tracking.go`. Jangan menebak nama tabel.

**Step 5: Daftarkan route**

Di `routes/api.go`, di dalam blok `authed`:

```go
		authed.GET("/reader/series/:id/episodes/:episodeId/au-progress", ctrl.AuProgress.Get)
		authed.PUT("/reader/series/:id/episodes/:episodeId/au-progress", writeLim, ctrl.AuProgress.Save)
```

**Step 6: Run tests**

Run: `cd backend_golang && go build ./... && go test ./controllers/reader/ -v`
Expected: PASS

**Step 7: Klien memakai server sebagai sumber kebenaran**

Di `reading_screen.dart` dan `web_app/app/read/[seriesId]/[episodeId]/page.tsx`:

1. Saat episode dibuka: ambil state dari server. Bila server kosong, pakai state lokal.
2. Saat state berubah: simpan ke lokal dulu (cepat), lalu kirim ke server (debounce 2 detik).
3. Bila kirim gagal, jangan hapus state lokal. Tambahkan penanda perlu sinkron ulang.

**Step 8: Run tests and analyzers**

Run: `cd frontend && flutter test && dart analyze lib`
Run: `cd web_app && npx tsc --noEmit`
Expected: PASS dan bersih

**Step 9: Commit**

```bash
git add backend_golang/controllers/reader/au_progress_controller.go backend_golang/controllers/reader/au_progress_controller_test.go backend_golang/routes/api.go frontend/lib/features/reader/screens/reading_screen.dart "web_app/app/read/[seriesId]/[episodeId]/page.tsx"
git commit -m "feat(au): sync reader progress to the server"
```

---

### Task 32: Verifikasi tipe adegan UI cocok dengan player dan validator

UI Studio sudah menambahkan tipe `ending`. Player sudah menanganinya di baris 988. Validator backend belum. Task ini mengunci ketiganya agar tetap sinkron.

**Files:**
- Test: `backend_golang/pkg/modernau/validate_test.go`
- Test: `frontend/test/au_scene_type_parity_test.dart`

**Step 1: Write the failing test**

```go
func TestValidateAcceptsEndingScene(t *testing.T) {
	doc := `{"format_version":2,"flow":{"start":"a","scenes":[
		{"id":"a","type":"ending","title":"Penutup"}
	]}}`
	if err := Validate(doc, KindScript); err != nil {
		t.Fatalf("ending scene must be valid: %v", err)
	}
}
```

```dart
import 'package:flutter_test/flutter_test.dart';

// Tipe adegan yang ditawarkan Studio. Harus sama dengan yang diterima
// validator Go dan yang dirender player.
const kStudioSceneTypes = ['chat', 'call', 'ending', 'tweet', 'narasi', 'photo'];

void main() {
  test('studio offers the agreed scene types', () {
    expect(kStudioSceneTypes, contains('chat'));
    expect(kStudioSceneTypes, contains('call'));
    expect(kStudioSceneTypes, contains('ending'));
  });

  test('every studio scene type is a known playable type', () {
    const playable = {'chat', 'call', 'ending', 'tweet', 'narasi', 'image', 'photo'};
    for (final t in kStudioSceneTypes) {
      expect(playable, contains(t), reason: 'player cannot render $t');
    }
  });
}
```

**Step 2: Run tests to verify the Go one fails**

Run: `cd backend_golang && go test ./pkg/modernau/ -run TestValidateAcceptsEnding -v`
Expected: FAIL sampai Task 29 Step 5 dikerjakan

**Step 3: Pastikan validator menerima**

Bila belum, tambahkan `SceneEnding` ke `validateSceneType` di `validate.go`.

**Step 4: Run both**

Run: `cd backend_golang && go test ./pkg/modernau/ -v`
Run: `cd frontend && flutter test test/au_scene_type_parity_test.dart`
Expected: PASS

**Step 5: Commit**

```bash
git add backend_golang/pkg/modernau/validate_test.go frontend/test/au_scene_type_parity_test.dart
git commit -m "test(au): lock scene type parity across studio, player and validator"
```

---

### Task 33: Audit batas ukuran dokumen

UI Studio sekarang menulis lebih banyak ke `phone_config` (`x_posts`, `photos`, `notes`, `instagram_posts`, `_characters`). Dokumen makin besar. Perlu tahu apakah masih dalam batas wajar sebelum pindah ke R2.

**Files:**
- Test: `backend_golang/pkg/modernau/size_test.go`

**Step 1: Write the failing test**

```go
package modernau

import (
	"strings"
	"testing"
)

// TestPhoneDocSizeStaysReasonable mengunci anggaran ukuran supaya dokumen
// tidak diam-diam membengkak sampai membebani R2 dan respons pembaca.
func TestPhoneDocSizeStaysReasonable(t *testing.T) {
	var sb strings.Builder
	sb.WriteString(`{"format_version":2,"device":{"name":"HP Laras"},"apps":{"instagram":{"posts":[`)
	for i := 0; i < 30; i++ {
		if i > 0 {
			sb.WriteString(",")
		}
		sb.WriteString(`{"caption":"foto kenangan di kota lama","likes":128}`)
	}
	sb.WriteString(`]}}}`)

	if len(sb.String()) > 16*1024 {
		t.Fatalf("sample doc is %d bytes; review the storage budget", len(sb.String()))
	}

	out, err := NormalizeToV2(sb.String(), KindPhone)
	if err != nil {
		t.Fatal(err)
	}
	// Normalizer tidak boleh menggandakan ukuran dokumen.
	if len(out) > len(sb.String())*2 {
		t.Fatalf("normalizer inflated %d bytes to %d", len(sb.String()), len(out))
	}
}
```

**Step 2: Run test**

Run: `cd backend_golang && go test ./pkg/modernau/ -run TestPhoneDocSize -v`
Expected: PASS bila normalizer tidak menggandakan. Bila FAIL, periksa `normalizePhone` karena kemungkinan menambah field berulang.

**Step 3: Catat temuan**

Bila dokumen wajar masih melebihi 64 KB, catat di laporan dan usulkan pemisahan payload aplikasi ke dokumen R2 sendiri. **Jangan ubah arsitektur tanpa persetujuan user.**

**Step 4: Commit**

```bash
git add backend_golang/pkg/modernau/size_test.go
git commit -m "test(au): guard phone doc size budget"
```

---

### Task 34: Bersihkan dan commit pekerjaan UI yang belum ter-commit

Ada 8 file UI yang sudah dimodifikasi tapi belum di-commit. Ini risiko: pekerjaan besar bisa hilang.

**Files:** 8 file UI yang terdaftar di `git status`.

**Step 1: Verifikasi tidak ada yang rusak**

Run: `cd frontend && dart analyze lib && flutter test`
Run: `cd web_app && npx tsc --noEmit && npm run build`
Expected: bersih dan sukses. **Bila ada error, berhenti dan lapor. Jangan commit kode yang rusak.**

**Step 2: Periksa aturan project**

Run:
```bash
grep -rn '\u2014' frontend/lib/ | head
grep -rnP '[\x{1F300}-\x{1FAFF}\x{2600}-\x{27BF}]' frontend/lib/ | head
```
Expected: tidak ada em-dash dan tidak ada emoji. Bila ada, perbaiki dulu.

**Step 3: Minta persetujuan user sebelum commit**

Tampilkan ringkasan: 8 file, berapa baris, dan hasil verifikasi. **Jangan commit tanpa persetujuan eksplisit.**

**Step 4: Commit setelah disetujui**

```bash
git add frontend/lib/features/author/screens/classic_studio_screen.dart frontend/lib/features/author/screens/modern_studio_screen.dart frontend/lib/features/reader/screens/reading_screen.dart frontend/lib/features/reader/widgets/modern_phone_player.dart "web_app/app/author/episodes/[id]/classic-studio/page.tsx" "web_app/app/author/episodes/[id]/modern-studio/page.tsx" "web_app/app/read/[seriesId]/[episodeId]/page.tsx" web_app/components/reader/modern-phone-player.tsx
git commit -m "feat(au): iOS look, scene reordering and reader state persistence"
```

---

---

# VERIFIKASI AKHIR

### Task 35: Verifikasi menyeluruh

**Step 1: Backend**

Run: `cd backend_golang && go build ./... && go test ./...`
Expected: build sukses, semua test PASS

**Step 2: Frontend**

Run: `cd frontend && dart analyze lib && flutter test`
Expected: analyzer bersih, semua test PASS

**Step 3: Web**

Run: `cd web_app && npx tsc --noEmit && npm run build`
Expected: build sukses

**Step 4: Cek aturan project**

Run:
```bash
grep -rn '\u2014' frontend/lib/ | head
grep -rniE 'drop table|truncate|drop schema|drop database' backend_golang/migrations/000022_extend_au_modern_studio.up.sql
```

Expected: tidak ada em-dash di `frontend/lib/`, dan nol match untuk operasi destruktif di migrasi baru.

**Step 5: Cek emoji**

Run: `grep -rnP '[\x{1F300}-\x{1FAFF}\x{2600}-\x{27BF}]' frontend/lib/ | head`
Expected: tidak ada output

**Step 6: Ringkas hasil**

Catat di laporan akhir:
- task yang selesai
- test yang dijalankan beserta hasilnya
- prasyarat yang belum terpenuhi (misalnya test runner web)
- hal yang sengaja belum dikerjakan

Jangan commit langkah ini. Ini langkah verifikasi.

---

# CATATAN PENTING

## Peringatan tabrakan dengan rencana lain

Ada rencana lain di `~/.gemini/antigravity/brain/.../full_implementation_plan.md` yang membahas topik sama. Keduanya sudah digabungkan ke dokumen ini. Yang perlu kamu tahu:

**Tambahkan, jangan jalankan keduanya berdampingan.** Kalau kamu menjalankan kedua rencana sekaligus tanpa membaca catatan ini, ada risiko nyata:

| Area | Rencana lain bilang | Dokumen ini bilang | Yang benar |
|---|---|---|---|
| Path editor web | Buat `web_app/app/author/studio/[seriesId]/[episodeId]/page.tsx` | Perluas `web_app/app/author/episodes/[id]/modern-studio/page.tsx` yang sudah ada | **Pakai yang sudah ada.** Path baru membuat dua editor yang lambat laun berbeda |
| Plan tier | Bangun Free/Starter/Creator/Studio plus voucher | Tetap Author Pro saja | **Author Pro saja.** Tier baru bertabrakan dengan `author_pro_until` dan `author_tier` |
| Fullscreen dan restart | Bangun dari nol | Sudah ada di `reading_screen.dart` | **Jangan bangun ulang** |
| Ikon iOS | Unduh 48 PNG | Sudah ada dan terdaftar | **Jangan unduh ulang** |
| Ikon composer chat | Tambah voice note dan stiker | Di luar lingkup dokumen ini | Boleh dikerjakan terpisah, tidak bertabrakan |

**Cara aman menggabungkan:** pakai **dokumen ini sebagai urutan kerja utama**, karena dokumen ini memiliki fase fondasi (1 dan 2) yang tidak dimiliki rencana lain. Ambil dari rencana lain hanya **detail visual** yang berguna: label 5 langkah, perilaku Scene List dan Story Map, dan tombol reorder. Jangan ambil model data, tier plan, atau path file dari rencana lain.

## Yang TIDAK diambil dari referensi

- Model bisnis mereka (Free/Starter/Creator/Studio Rp0/20rb/39rb/70rb). Kita sudah punya coin, unlock, top-up, withdrawal, Author Pro. Jangan ganti.
- Halaman pembaca mereka. Player kita sudah ada dan sudah berjalan.
- Endpoint admin mereka (`/api/admin/*`). Panel admin kita sudah ada di `web_admin`.
- Header `X-Studio-User` sebagai sinyal identitas. Kita pakai JWT dari sesi server. Jangan adopsi pola mereka.
- Gating plan di sisi klien. Validasi tetap di server.
- **Empat tier berbayar dan kode voucher.** Ini yang paling mudah tersalah-adopsi. Kita sudah punya `author_pro_until` di `usr_users`, `AuthorProPackages` di platform settings, QRIS himstore NMID `ID1026562324149`, dan `author_tier` yang sudah dipakai gamifikasi. Menambah tier baru akan membuat dua sistem kuota yang saling bertabrakan. Paket tetap satu konsep: Author Pro.

## Yang sudah selesai dan jangan dibangun ulang

Kalau kamu membaca rencana lain yang menyuruh membangun ini, rencana itu tidak memperhitungkan kerja yang sudah ada:

- Fullscreen immersive di `reading_screen.dart` (baris 87)
- `PopScope` guard (baris 499)
- Dialog "Ulangi dari Awal?" (baris 147)
- Ikon `Icons.restart_alt_rounded` (baris 1112)
- Auto-save `SharedPreferences` di `modern_phone_player.dart` (baris 658-742)
- `resetProgress` (baris 787)
- 48 ikon iOS asli di `frontend/assets/icons/ios/` dan `web_app/public/icons/ios/`, sudah terdaftar di `pubspec.yaml:86`

## Status pekerjaan saat ini (ringkas)

Kalau kamu hanya membaca satu bagian, baca ini.

| Yang sudah ada | Yang belum ada |
|---|---|
| 8 file UI dengan iOS look, reorder adegan, auto-save lokal | Nol file backend disentuh |
| Player menangani scene chat, call, tweet, narasi, image, ending | Tidak ada validasi server untuk dokumen AU Modern |
| Studio Flutter dan web sudah 5 langkah dengan reorder | Tidak ada kontrak skema yang dibagi dua UI |
| Auto-save di SharedPreferences dan localStorage | Progres baca tidak tersinkron ke server |
| 48 ikon iOS asli terpasang dan terdaftar | Paket `pkg/modernau` belum ada |

Empat masalah nyata yang harus dibereskan, semuanya di Fase 7:

1. 7 key baru ditulis UI tapi tidak dikenali backend (Task 29).
2. `characters` dikirim dua kali, bisa berbeda antar dua tempat (Task 30).
3. Progres baca hilang saat ganti perangkat (Task 31).
4. Tipe scene `ending` belum divalidasi server (Task 32).

---

## Yang membuat kita lebih kuat dari mereka

- **Multi-format:** kita melayani AU Klasik dan AU Modern. Mereka hanya AU Modern.
- **Monetisasi author:** coin unlock dan withdrawal. Mereka belum membuka pembayaran sama sekali.
- **Sosial:** komentar, like, follow, koleksi. Mereka tidak punya.
- **Gamifikasi:** XP, badge, misi, leaderboard. Mereka tidak punya.
- **Skalabilitas:** `au_script` per episode. Mereka menyimpan satu dokumen monolitik per cerita.
- **Otorisasi:** JWT dari sesi server. Mereka memakai header yang dikirim klien.

## Urutan kerja yang disarankan

Fase 1 lalu 2 aman dikerjakan tanpa menyentuh apa pun yang berjalan. Setelah itu Fase 3. Baru Fase 4 dan 5 secara paralel bila mau. Fase 6 paling akhir karena menyentuh player yang sudah dipakai pembaca.

## Setelah plan ini

Yang belum masuk plan dan bisa jadi rencana lanjutan:
- Versioning cerita: snapshot tiap publish, lihat diff, restore.
- Slug bisa diubah setelah terbit, dengan redirect dari slug lama.
- Template komunitas: author bisa berbagi template cerita.
- Kolaborasi: co-author dan editor.
- Editor visual drag and drop penuh untuk layar utama.
- Jalur baca publik dengan slug (`/s/<slug>`) untuk web.
