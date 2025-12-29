package modernau

import (
	"errors"
	"strings"
	"testing"

	"aureader/backend/errorhandler"
)

// validateTestValid memastikan dokumen diterima tanpa error.
func validateTestValid(t *testing.T, kind, raw string) {
	t.Helper()
	if err := Validate(raw, kind); err != nil {
		t.Fatalf("expected valid %s doc, got error: %v (message: %q)", kind, err, validateTestMessage(err))
	}
}

// validateTestInvalid memastikan dokumen ditolak lewat error validasi 422 dan
// mengembalikan pesannya untuk diperiksa.
func validateTestInvalid(t *testing.T, kind, raw string) string {
	t.Helper()
	err := Validate(raw, kind)
	if err == nil {
		t.Fatalf("expected error for %s doc: %s", kind, raw)
	}
	var appErr *errorhandler.AppError
	if !errors.As(err, &appErr) {
		t.Fatalf("error must be *errorhandler.AppError, got %T", err)
	}
	if appErr.Code != 422 {
		t.Fatalf("status code = %d, want 422", appErr.Code)
	}
	if strings.TrimSpace(appErr.Message) == "" {
		t.Fatal("validation message must not be empty")
	}
	return appErr.Message
}

func validateTestMessage(err error) string {
	var appErr *errorhandler.AppError
	if errors.As(err, &appErr) {
		return appErr.Message
	}
	return err.Error()
}

// --- Dokumen ponsel ---

func TestValidatePhoneAcceptsCompleteDoc(t *testing.T) {
	raw := `{
		"format_version": 2,
		"meta": {"id": "m1", "title": "Easy Template", "city": "Jakarta"},
		"device": {
			"name": "HP Minji",
			"owner": "Laras",
			"frame": "iphone",
			"appearance": "dark",
			"chat_app": "whatsapp",
			"start_minute": 970,
			"passcode": "1234",
			"home_screen": {
				"apps": ["notes", "photos"],
				"dock": ["phone", "chat"],
				"widgets": ["calendar"],
				"hidden": ["music"]
			}
		},
		"apps": {
			"weather": {"city": "Jakarta", "temperature": 31, "humidity": 80}
		}
	}`
	validateTestValid(t, KindPhone, raw)
}

// TestValidatePhoneWithoutDevice mengunci bahwa cerita yang belum diisi tetap
// boleh disimpan.
func TestValidatePhoneWithoutDevice(t *testing.T) {
	for _, raw := range []string{
		`{}`,
		`{"format_version": 2}`,
		`{"device": null}`,
		`{"device": {}}`,
		`{"meta": {"title": "Kosong"}}`,
	} {
		validateTestValid(t, KindPhone, raw)
	}
}

func TestValidatePhonePasscode(t *testing.T) {
	for _, passcode := range []string{"1234", "0000", "12345678"} {
		validateTestValid(t, KindPhone, `{"device":{"passcode":"`+passcode+`"}}`)
	}
	cases := []struct {
		passcode string
		want     string
	}{
		{"12a4", "Kode buka hanya boleh berisi angka."},
		{"12", "Kode buka harus 4 sampai 8 digit."},
		{"123456789", "Kode buka harus 4 sampai 8 digit."},
	}
	for _, tc := range cases {
		got := validateTestInvalid(t, KindPhone, `{"device":{"passcode":"`+tc.passcode+`"}}`)
		if got != tc.want {
			t.Fatalf("passcode %q message = %q, want %q", tc.passcode, got, tc.want)
		}
	}
}

func TestValidatePhoneStartMinute(t *testing.T) {
	for _, minute := range []int{0, 1, 970, 1439} {
		validateTestValid(t, KindPhone, `{"device":{"start_minute":`+itoa(minute)+`}}`)
	}
	for _, minute := range []int{-1, 1440, 1500} {
		got := validateTestInvalid(t, KindPhone, `{"device":{"start_minute":`+itoa(minute)+`}}`)
		if got != "Jam mulai cerita harus antara 00:00 dan 23:59." {
			t.Fatalf("start_minute %d message = %q", minute, got)
		}
	}
}

func TestValidatePhoneFrameAndAppearance(t *testing.T) {
	for _, frame := range []string{"iphone", "android"} {
		validateTestValid(t, KindPhone, `{"device":{"frame":"`+frame+`"}}`)
	}
	if got := validateTestInvalid(t, KindPhone, `{"device":{"frame":"nokia"}}`); got != "Jenis bingkai ponsel tidak dikenal." {
		t.Fatalf("unexpected frame message: %q", got)
	}

	for _, appearance := range []string{"light", "dark"} {
		validateTestValid(t, KindPhone, `{"device":{"appearance":"`+appearance+`"}}`)
	}
	if got := validateTestInvalid(t, KindPhone, `{"device":{"appearance":"sepia"}}`); got != "Tema ponsel tidak dikenal." {
		t.Fatalf("unexpected appearance message: %q", got)
	}
}

func TestValidatePhoneChatApp(t *testing.T) {
	for _, app := range []string{"whatsapp", "line", "kakao", "imessage"} {
		validateTestValid(t, KindPhone, `{"device":{"chat_app":"`+app+`"}}`)
	}
	if got := validateTestInvalid(t, KindPhone, `{"device":{"chat_app":"telegram"}}`); got != "Aplikasi chat belum didukung." {
		t.Fatalf("unexpected chat app message: %q", got)
	}
}

func TestValidatePhoneHomeScreenApps(t *testing.T) {
	valid := `{"device":{"home_screen":{
		"apps": ["notes", "photos"],
		"dock": ["phone", "chat"],
		"widgets": ["calendar", "weather"],
		"hidden": ["music"]
	}}}`
	validateTestValid(t, KindPhone, valid)

	got := validateTestInvalid(t, KindPhone, `{"device":{"home_screen":{"apps":["teleport"]}}}`)
	want := `Aplikasi "teleport" belum didukung di layar utama.`
	if got != want {
		t.Fatalf("message = %q, want %q", got, want)
	}
}

func TestValidatePhoneWeatherRanges(t *testing.T) {
	validateTestValid(t, KindPhone, `{"device":{},"apps":{"weather":{"temperature":-50,"humidity":0}}}`)
	validateTestValid(t, KindPhone, `{"device":{},"apps":{"weather":{"temperature":60,"humidity":100}}}`)
	validateTestValid(t, KindPhone, `{"device":{},"apps":{"weather":{"temperature":0,"humidity":50}}}`)

	if got := validateTestInvalid(t, KindPhone, `{"device":{},"apps":{"weather":{"temperature":99}}}`); got != "Suhu cuaca di luar rentang yang wajar." {
		t.Fatalf("unexpected temperature message: %q", got)
	}
	if got := validateTestInvalid(t, KindPhone, `{"device":{},"apps":{"weather":{"humidity":150}}}`); got != "Kelembapan cuaca harus antara 0 dan 100." {
		t.Fatalf("unexpected humidity message: %q", got)
	}
}

func TestValidatePhoneRejectsMalformedJSON(t *testing.T) {
	got := validateTestInvalid(t, KindPhone, `{"device":`)
	if got != "Konfigurasi ponsel bukan format yang dikenali." {
		t.Fatalf("message = %q", got)
	}
}

// --- Dokumen naskah ---

func TestValidateScriptAcceptsCompleteFlow(t *testing.T) {
	raw := `{
		"format_version": 2,
		"revision": 4,
		"flow": {
			"start": "home",
			"scenes": [
				{
					"id": "home",
					"type": "choice",
					"title": "01 - Bukan tamu",
					"messages": [{"text": "min", "sender": "them"}],
					"choices": [
						{"text": "aku jemput sekarang", "to": "telepon"},
						{"text": "tunggu di sana", "to": "foto"}
					]
				},
				{"id": "telepon", "type": "call", "contact": "Hanni", "next": "foto"},
				{"id": "foto", "type": "photo", "photo": "assets/a.jpg", "next": "akhir"},
				{"id": "akhir", "type": "ending", "text": "Tamat."}
			],
			"endings": {"good": {"title": "Pulang"}}
		}
	}`
	validateTestValid(t, KindScript, raw)
}

// TestValidateScriptEndingNeedsNoNextOrChoices adalah aturan yang paling mudah
// salah: adegan ending memang menutup cerita, jadi tidak butuh tujuan.
func TestValidateScriptEndingNeedsNoNextOrChoices(t *testing.T) {
	raw := `{"flow":{"scenes":[
		{"id":"pembuka","type":"narasi","text":"Hujan turun.","next":"akhir"},
		{"id":"akhir","type":"ending","text":"Tamat."}
	]}}`
	validateTestValid(t, KindScript, raw)
}

func TestValidateScriptAcceptsLegacyCheckpoints(t *testing.T) {
	raw := `{
		"format_version": 2,
		"revision": 3,
		"checkpoints": [
			{
				"id": 1,
				"title": "Bagian 1",
				"scenes": [{"id": "a", "type": "chat", "messages": [{"text": "hai", "sender": "them"}]}]
			},
			{"id": 2, "title": "Bagian 2"}
		]
	}`
	validateTestValid(t, KindScript, raw)
}

func TestValidateScriptWithoutFlowIsValid(t *testing.T) {
	for _, raw := range []string{
		`{}`,
		`{"format_version": 2}`,
		`{"flow": null}`,
		`{"flow": {}}`,
		`{"flow": {"scenes": []}}`,
	} {
		validateTestValid(t, KindScript, raw)
	}
}

func TestValidateScriptRejectsMalformedJSON(t *testing.T) {
	got := validateTestInvalid(t, KindScript, `bukan json`)
	if got != "Naskah episode bukan format yang dikenali." {
		t.Fatalf("message = %q", got)
	}
}

func TestValidateScriptCheckpoints(t *testing.T) {
	if got := validateTestInvalid(t, KindScript, `{"checkpoints":[{"id":0}]}`); got != "Checkpoint urutan ke-1 (field id) harus punya nomor lebih dari 0." {
		t.Fatalf("unexpected checkpoint id message: %q", got)
	}
	if got := validateTestInvalid(t, KindScript, `{"checkpoints":[{"id":2},{"id":2}]}`); got != "Nomor checkpoint 2 dipakai dua kali." {
		t.Fatalf("unexpected checkpoint duplicate message: %q", got)
	}
	got := validateTestInvalid(t, KindScript, `{"checkpoints":[{"id":1,"scenes":[{"id":"a","type":"teleport"}]}]}`)
	if got != `Jenis adegan "teleport" belum didukung.` {
		t.Fatalf("unexpected checkpoint scene type message: %q", got)
	}
}

func TestValidateScriptSceneIDs(t *testing.T) {
	if got := validateTestInvalid(t, KindScript, `{"flow":{"scenes":[{"type":"ending"}]}}`); got != "Setiap adegan harus punya id." {
		t.Fatalf("unexpected missing id message: %q", got)
	}
	dup := `{"flow":{"scenes":[
		{"id":"a","type":"call","next":"b"},
		{"id":"a","type":"ending"}
	]}}`
	if got := validateTestInvalid(t, KindScript, dup); got != `Id adegan "a" dipakai dua kali.` {
		t.Fatalf("unexpected duplicate id message: %q", got)
	}
}

func TestValidateScriptUnknownSceneType(t *testing.T) {
	got := validateTestInvalid(t, KindScript, `{"flow":{"scenes":[{"id":"a","type":"teleport"}]}}`)
	if got != `Jenis adegan "teleport" belum didukung.` {
		t.Fatalf("message = %q", got)
	}
}

func TestValidateScriptStartScene(t *testing.T) {
	raw := `{"flow":{"start":"hilang","scenes":[{"id":"a","type":"ending"}]}}`
	if got := validateTestInvalid(t, KindScript, raw); got != `Adegan pembuka "hilang" tidak ditemukan.` {
		t.Fatalf("message = %q", got)
	}
	// Tanpa start, adegan pertama otomatis jadi pembuka.
	validateTestValid(t, KindScript, `{"flow":{"scenes":[{"id":"a","type":"ending"}]}}`)
}

func TestValidateScriptDanglingNext(t *testing.T) {
	raw := `{"flow":{"scenes":[
		{"id":"a","type":"call","next":"hilang"},
		{"id":"b","type":"ending"}
	]}}`
	want := `Adegan "a" mengarah ke "hilang" yang tidak ada.`
	if got := validateTestInvalid(t, KindScript, raw); got != want {
		t.Fatalf("message = %q, want %q", got, want)
	}
}

func TestValidateScriptDanglingChoiceTarget(t *testing.T) {
	raw := `{"flow":{"scenes":[
		{"id":"home","type":"choice","choices":[{"text":"pergi","to":"hilang"}]},
		{"id":"akhir","type":"ending"}
	]}}`
	want := `Pilihan "pergi" di adegan "home" mengarah ke adegan yang tidak ada.`
	if got := validateTestInvalid(t, KindScript, raw); got != want {
		t.Fatalf("message = %q, want %q", got, want)
	}
}

func TestValidateScriptChoiceSceneWithoutChoices(t *testing.T) {
	raw := `{"flow":{"scenes":[{"id":"home","type":"choice"}]}}`
	want := `Adegan pilihan "home" harus punya minimal satu pilihan.`
	if got := validateTestInvalid(t, KindScript, raw); got != want {
		t.Fatalf("message = %q, want %q", got, want)
	}
}

func TestValidateScriptChoiceTextNotEmpty(t *testing.T) {
	raw := `{"flow":{"scenes":[
		{"id":"home","type":"choice","choices":[{"text":"   ","to":"home"}]}
	]}}`
	want := `Pilihan di adegan "home" tidak boleh kosong.`
	if got := validateTestInvalid(t, KindScript, raw); got != want {
		t.Fatalf("message = %q, want %q", got, want)
	}
}

// --- Umum ---

// TestValidateEmptyInputIsValid mengunci aturan terpenting: dokumen kosong
// berarti cerita belum diisi, bukan rusak.
func TestValidateEmptyInputIsValid(t *testing.T) {
	for _, kind := range []string{KindPhone, KindScript} {
		for _, raw := range []string{"", "   ", "\n\t"} {
			validateTestValid(t, kind, raw)
		}
		validateTestValid(t, kind, `{}`)
	}
}

// TestValidateMessagesAreUserFriendly memastikan pesan tidak membocorkan nama
// tipe Go, nama field JSON, atau istilah teknis ke penulis.
func TestValidateMessagesAreUserFriendly(t *testing.T) {
	messages := []string{
		validateTestInvalid(t, KindPhone, `{"device":{"frame":"nokia"}}`),
		validateTestInvalid(t, KindPhone, `{"device":{"passcode":"12"}}`),
		validateTestInvalid(t, KindScript, `{"flow":{"scenes":[{"id":"a","type":"teleport"}]}}`),
		validateTestInvalid(t, KindScript, `{"flow":{"scenes":[{"id":"a","type":"choice"}]}}`),
	}
	forbidden := []string{
		"json", "JSON", "field", "Field", "device", "Device", "frame",
		"unmarshal", "Unmarshal", "nil", "_", "<", ">", "invalid", "Invalid",
	}
	for _, msg := range messages {
		for _, bad := range forbidden {
			if strings.Contains(msg, bad) {
				t.Fatalf("message %q leaks technical term %q", msg, bad)
			}
		}
	}
}

// itoa menghindari impor strconv hanya untuk menyusun angka di JSON uji.
func itoa(n int) string {
	if n == 0 {
		return "0"
	}
	negative := n < 0
	if negative {
		n = -n
	}
	var buf []byte
	for n > 0 {
		buf = append([]byte{byte('0' + n%10)}, buf...)
		n /= 10
	}
	if negative {
		buf = append([]byte{'-'}, buf...)
	}
	return string(buf)
}

func TestValidateRejectsUnsafeMediaURLsAndOversizedArrays(t *testing.T) {
	validateTestInvalid(t, KindPhone, `{"device":{"wallpapers":["javascript:alert(1)"]}}`)
	validateTestInvalid(t, KindPhone, `{"characters":{"owner":{"id":"o","name":"S","avatar":"data:text/html,<script>"}}}`)
	validateTestInvalid(t, KindPhone, `{"apps":{"instagram":{"avatar":"//evil.com/x.png"}}}`)
	validateTestInvalid(t, KindScript, `{"flow":{"scenes":[{"id":"s1","type":"photo","photo":"javascript:alert(1)"}]}}`)
	validateTestInvalid(t, KindScript, `{"flow":{"scenes":[{"id":"s1","type":"photo","avatar":"r2://proofs/secret.png"}]}}`)
}

func TestValidateRejectsNestedAppMediaURLsAndDocumentLimits(t *testing.T) {
	// Nested media URLs inside apps and script arrays must also be validated
	validateTestInvalid(t, KindPhone, `{"apps":{"instagram":{"posts":[{"image_url":"javascript:alert(1)"}]}}}`)
	validateTestInvalid(t, KindPhone, `{"apps":{"social":{"posts":[{"avatar":"data:text/html,<script>"}]}}}`)
	validateTestInvalid(t, KindPhone, `{"apps":{"music":{"playlist_url":"javascript:evil()"}}}`)
	validateTestInvalid(t, KindPhone, `{"apps":{"camera":{"video_asset":"r2://proofs/secret.mp4"}}}`)
	validateTestInvalid(t, KindScript, `{"flow":{"scenes":[{"id":"s1","type":"call","audio_url":"javascript:alert(1)"}]}}`)
	validateTestInvalid(t, KindScript, `{"instagram_posts":[{"image_url":"javascript:alert(1)"}]}`)

	// Document limits from contracts/au-modern-contract.json
	validateTestInvalid(t, KindPhone, `{"meta":{"title":"`+strings.Repeat("A", 121)+`"}}`)
	validateTestInvalid(t, KindPhone, `{"meta":{"city":"`+strings.Repeat("B", 2001)+`"}}`)
	validateTestInvalid(t, KindPhone, `{"meta":{"description":"`+strings.Repeat("C", 10001)+`"}}`)
	validateTestInvalid(t, KindPhone, `{"device":{"name":"`+strings.Repeat("D", 101)+`"}}`)
	validateTestInvalid(t, KindPhone, `{"device":{"owner":"`+strings.Repeat("E", 101)+`"}}`)
	validateTestInvalid(t, KindPhone, `{"device":{"home_screen":{"apps":["chat","mail","maps","clock","music","notes","phone","camera","photos","social","browser","weather","calendar"]}}}`)
	validateTestInvalid(t, KindPhone, `{"device":{"home_screen":{"dock":["phone","chat","music","notes","photos"]}}}`)
	validateTestInvalid(t, KindScript, `{"checkpoints":[{"id":1,"title":"`+strings.Repeat("T", 201)+`"}]}`)
	validateTestInvalid(t, KindScript, `{"flow":{"scenes":[{"id":"s1","type":"ending","title":"`+strings.Repeat("T", 201)+`"}]}}`)
}

func TestValidatePhoneMinimalAndFieldSpecificErrors_QC11(t *testing.T) {
	// Minimal API phone config shapes that should normalize cleanly without blocking publish
	minimalCases := []string{
		`{"format_version":2,"device":{"frame":"iphone","appearance":"dark","start_minute":"20:00","home_screen":[],"passcode":"1234","owner":""},"characters":{"owner":""}}`,
		`{"format_version":2,"device":{"frame":"android","appearance":"light","owner":{"name":"Rani"},"home_screen":{}}}`,
	}
	for _, raw := range minimalCases {
		if err := ValidateDraft(raw, KindPhone); err != nil {
			t.Fatalf("expected minimal draft to pass, got %v for %s", err, raw)
		}
		if err := Validate(raw, KindPhone); err != nil {
			t.Fatalf("expected minimal publish validation to pass, got %v for %s", err, raw)
		}
	}

	// Structurally invalid phone fields should name the offending field in both ValidateDraft and Validate
	badHomeScreen := `{"format_version":2,"device":{"home_screen":["whatsapp"]}}`
	draftErr := ValidateDraft(badHomeScreen, KindPhone)
	var appErr *errorhandler.AppError
	if !errors.As(draftErr, &appErr) || !strings.Contains(appErr.Message, "home_screen") {
		t.Fatalf("expected ValidateDraft to report home_screen field error, got %#v", draftErr)
	}
	pubMsg := validateTestInvalid(t, KindPhone, badHomeScreen)
	if !strings.Contains(pubMsg, "home_screen") {
		t.Fatalf("expected Validate to report home_screen field error, got %q", pubMsg)
	}

	badOwner := `{"format_version":2,"device":{"owner":12345}}`
	draftOwnerErr := ValidateDraft(badOwner, KindPhone)
	appErr = nil
	if !errors.As(draftOwnerErr, &appErr) || !strings.Contains(appErr.Message, "device.owner") {
		t.Fatalf("expected ValidateDraft to report device.owner error, got %#v", draftOwnerErr)
	}
}
