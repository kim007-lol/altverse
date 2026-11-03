package reader

import (
	"bytes"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"aureader/backend/models"
	"aureader/backend/repositories"

	"github.com/gin-gonic/gin"
)

// ─── Fakes ───────────────────────────────────────────────────────────────────
//
// Gaya house test: interface aslinya di-embed, hanya metode yang dipanggil
// controller yang di-override. Metode lain memanggil interface nil → panic,
// jadi kalau controller suatu saat mulai memanggil metode lain (mis. menulis
// tanpa user_id) test ini langsung jatuh.

type deleteCall struct {
	userID uint64
	token  string
}

type fakeDeviceTokenRepo struct {
	repositories.DeviceTokenRepository

	upserted  []models.DeviceToken
	upsertErr error

	listed   []models.DeviceToken
	listUser uint64
	listErr  error

	deleted   int64
	deleteLog []deleteCall
	delErr    error
}

func (f *fakeDeviceTokenRepo) Upsert(t *models.DeviceToken) error {
	if f.upsertErr != nil {
		return f.upsertErr
	}
	if t.ID == 0 {
		t.ID = uint64(len(f.upserted) + 1)
	}
	f.upserted = append(f.upserted, *t)
	return nil
}

func (f *fakeDeviceTokenRepo) ListByUser(userID uint64) ([]models.DeviceToken, error) {
	f.listUser = userID
	return f.listed, f.listErr
}

func (f *fakeDeviceTokenRepo) DeleteByToken(userID uint64, token string) (int64, error) {
	f.deleteLog = append(f.deleteLog, deleteCall{userID: userID, token: token})
	return f.deleted, f.delErr
}

// ─── Harness ─────────────────────────────────────────────────────────────────

// runDeviceRequest memanggil handler dengan JSON body dan user_id hasil
// middleware auth, sama seperti request nyata di grup `authed`.
func runDeviceRequest(t *testing.T, method, path string, body any, h func(*gin.Context)) (int, string, map[string]any) {
	t.Helper()

	var reader io.Reader
	if body != nil {
		raw, err := json.Marshal(body)
		if err != nil {
			t.Fatalf("marshal body test: %v", err)
		}
		reader = bytes.NewReader(raw)
	}

	w := httptest.NewRecorder()
	c, _ := gin.CreateTestContext(w)
	c.Request = httptest.NewRequest(method, path, reader)
	c.Request.Header.Set("Content-Type", "application/json")
	c.Set("user_id", uint(7))

	h(c)

	var env map[string]any
	if w.Body.Len() > 0 {
		if err := json.Unmarshal(w.Body.Bytes(), &env); err != nil {
			t.Fatalf("body bukan JSON: %s", w.Body.String())
		}
	}
	return w.Code, w.Body.String(), env
}

// requireErrorKeys memastikan balasan gagal memakai bentuk `errors` per-field
// (klien Flutter membaca errors.<field>[0]).
func requireErrorKeys(t *testing.T, env map[string]any, want string) {
	t.Helper()

	errs, ok := env["errors"].(map[string]any)
	if !ok {
		t.Fatalf("tidak ada objek errors: %#v", env)
	}
	if _, ok := errs[want].([]any); !ok {
		t.Errorf("errors[%q] bukan list: %#v", want, errs)
	}
}

const sampleToken = "dJ9w:APA91bGk1mZx7Q0hV2sCtR4yLpN6uK8eI0oP2aS4dF6gH8jK0lZ9xC7vB1nM3qW5eR7tY0uI8oP2aS4dF6gH8jK0lZ9xC7vB1nM3qW5eR7tY0uI"

// str mengambil nilai string dari hasil decode JSON tanpa panic.
func str(t *testing.T, v any, field string) string {
	t.Helper()
	s, ok := v.(string)
	if !ok {
		t.Fatalf("field %q bukan string: %#v", field, v)
	}
	return s
}

func TestRegisterDeviceTokenStoresCallerScopedRow(t *testing.T) {
	repo := &fakeDeviceTokenRepo{}
	h := NewDeviceTokenController(repo)

	code, bodyText, env := runDeviceRequest(t, http.MethodPost, "/notifications/device-token", gin.H{
		"token":       sampleToken,
		"platform":    "android",
		"device_name": "HP utama",
	}, h.Register)

	if code != http.StatusCreated {
		t.Fatalf("status = %d, ingin 201: %s", code, bodyText)
	}
	if env["success"] != true {
		t.Errorf("envelope = %#v", env)
	}
	if len(repo.upserted) != 1 {
		t.Fatalf("baris tersimpan = %d", len(repo.upserted))
	}

	row := repo.upserted[0]
	// Scope kepemilikan: tanpa user_id dari token auth, perangkat mana pun bisa
	// didaftarkan ke inbox orang lain.
	if row.UserID != 7 {
		t.Errorf("user_id = %d, ingin 7", row.UserID)
	}
	if row.Token != sampleToken {
		t.Errorf("token tidak tersimpan utuh: %q", row.Token)
	}
	if row.Platform != "android" {
		t.Errorf("platform = %q", row.Platform)
	}
	if row.DeviceName == nil || *row.DeviceName != "HP utama" {
		t.Errorf("device_name = %v", row.DeviceName)
	}
	if row.LastSeenAt.IsZero() {
		t.Error("last_seen_at kosong")
	}

	// Respons boleh memperlihatkan identitas perangkat, TIDAK boleh berisi
	// credential utuh.
	if strings.Contains(bodyText, sampleToken) {
		t.Error("respons POST membocorkan token utuh")
	}
	data, _ := env["data"].(map[string]any)
	masked := str(t, data["token"], "token")
	if masked == "" || masked == sampleToken {
		t.Errorf("token respons = %q, ingin versi ter-mask", masked)
	}
	if want := maskDeviceToken(sampleToken); masked != want {
		t.Errorf("token respons = %q, ingin %q", masked, want)
	}
	if !strings.HasSuffix(masked, sampleToken[len(sampleToken)-4:]) {
		t.Errorf("mask kehilangan 4 karakter terakhir: %q", masked)
	}
}

func TestRegisterDeviceTokenValidatesInput(t *testing.T) {
	cases := []struct {
		name       string
		body       gin.H
		wantStatus int
		wantKey    string
	}{
		{
			name:       "token kosong",
			body:       gin.H{"token": "", "platform": "android"},
			wantStatus: http.StatusUnprocessableEntity,
			wantKey:    "token",
		},
		{
			name:       "token hanya spasi",
			body:       gin.H{"token": "   ", "platform": "android"},
			wantStatus: http.StatusUnprocessableEntity,
			wantKey:    "token",
		},
		{
			name:       "token tidak dikirim sama sekali",
			body:       gin.H{"platform": "android"},
			wantStatus: http.StatusUnprocessableEntity,
			wantKey:    "token",
		},
		{
			name:       "token lebih besar dari batas",
			body:       gin.H{"token": strings.Repeat("a", models.MaxDeviceTokenLength+1), "platform": "android"},
			wantStatus: http.StatusUnprocessableEntity,
			wantKey:    "token",
		},
		{
			name:       "platform asing",
			body:       gin.H{"token": sampleToken, "platform": "blackberry"},
			wantStatus: http.StatusUnprocessableEntity,
			wantKey:    "platform",
		},
		{
			name:       "platform kosong",
			body:       gin.H{"token": sampleToken, "platform": ""},
			wantStatus: http.StatusUnprocessableEntity,
			wantKey:    "platform",
		},
		{
			name:       "device_name terlalu panjang",
			body:       gin.H{"token": sampleToken, "platform": "ios", "device_name": strings.Repeat("x", models.MaxDeviceNameLength+1)},
			wantStatus: http.StatusUnprocessableEntity,
			wantKey:    "device_name",
		},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			repo := &fakeDeviceTokenRepo{}
			code, bodyText, env := runDeviceRequest(t, http.MethodPost, "/notifications/device-token", tc.body,
				NewDeviceTokenController(repo).Register)

			if code != tc.wantStatus {
				t.Fatalf("status = %d, ingin %d: %s", code, tc.wantStatus, bodyText)
			}
			if env["success"] != false {
				t.Errorf("balasan validasi ditandai success: %#v", env)
			}
			requireErrorKeys(t, env, tc.wantKey)
			if len(repo.upserted) != 0 {
				t.Errorf("input ditolak tapi tetap disimpan: %#v", repo.upserted[0])
			}
			// Token yang ditolak tidak boleh pernah muncul di body respons.
			if tok, _ := tc.body["token"].(string); len(tok) > 20 && strings.Contains(bodyText, tok[:20]) {
				t.Error("pesan error menyertakan token")
			}
		})
	}
}

func TestRegisterDeviceTokenNormalizesPlatformAndTrims(t *testing.T) {
	repo := &fakeDeviceTokenRepo{}
	code, bodyText, _ := runDeviceRequest(t, http.MethodPost, "/notifications/device-token", gin.H{
		"token":       "  " + sampleToken + "  ",
		"platform":    "WEB",
		"device_name": "  Laptop  ",
	}, NewDeviceTokenController(repo).Register)

	if code != http.StatusCreated {
		t.Fatalf("status = %d: %s", code, bodyText)
	}
	row := repo.upserted[0]
	if row.Token != sampleToken {
		t.Errorf("token tidak di-trim: %q", row.Token)
	}
	if row.Platform != "web" {
		t.Errorf("platform = %q, ingin web (normalisasi huruf kecil)", row.Platform)
	}
	if row.DeviceName == nil || *row.DeviceName != "Laptop" {
		t.Errorf("device_name = %v", row.DeviceName)
	}
}

func TestRegisterDeviceTokenAcceptsEveryWhitelistedPlatform(t *testing.T) {
	// Whitelist model harus sama dengan yang diterima endpoint; test
	// repositories menjaga keduanya cocok dengan CHECK di migrasi.
	for platform := range models.DeviceTokenPlatforms {
		repo := &fakeDeviceTokenRepo{}
		code, bodyText, _ := runDeviceRequest(t, http.MethodPost, "/notifications/device-token", gin.H{
			"token":    sampleToken,
			"platform": platform,
		}, NewDeviceTokenController(repo).Register)

		if code != http.StatusCreated {
			t.Errorf("platform %q: status = %d: %s", platform, code, bodyText)
		}
	}
}

func TestRegisterDeviceTokenMapsStorageFailure(t *testing.T) {
	repo := &fakeDeviceTokenRepo{upsertErr: errors.New("insert gagal")}
	code, _, env := runDeviceRequest(t, http.MethodPost, "/notifications/device-token", gin.H{
		"token":    sampleToken,
		"platform": "android",
	}, NewDeviceTokenController(repo).Register)

	if code != http.StatusInternalServerError {
		t.Fatalf("status = %d, ingin 500", code)
	}
	if env["success"] != false {
		t.Errorf("envelope = %#v", env)
	}
}

func TestListDeviceTokensMasksEveryRow(t *testing.T) {
	repo := &fakeDeviceTokenRepo{listed: []models.DeviceToken{
		{ID: 1, UserID: 7, Token: sampleToken, Platform: "android"},
		{ID: 2, UserID: 7, Token: "short-tok", Platform: "web"},
	}}

	code, bodyText, env := runDeviceRequest(t, http.MethodGet, "/notifications/device-token", nil,
		NewDeviceTokenController(repo).List)
	if code != http.StatusOK {
		t.Fatalf("status = %d: %s", code, bodyText)
	}
	if repo.listUser != 7 {
		t.Errorf("ListByUser dipanggil untuk user %d, ingin 7", repo.listUser)
	}
	if strings.Contains(bodyText, sampleToken) || strings.Contains(bodyText, "short-tok") {
		t.Error("daftar perangkat membocorkan token utuh")
	}

	data, _ := env["data"].(map[string]any)
	items, ok := data["data"].([]any)
	if !ok {
		t.Fatalf("data.data bukan list: %#v", env["data"])
	}
	if len(items) != 2 {
		t.Fatalf("items = %#v, ingin dua perangkat", data["data"])
	}
	if total, _ := data["total"].(float64); int(total) != 2 {
		t.Errorf("total = %v, ingin 2", data["total"])
	}

	first, _ := items[0].(map[string]any)
	if want := maskDeviceToken(sampleToken); str(t, first["token"], "token") != want {
		t.Errorf("token = %q, ingin %q", first["token"], want)
	}
	// Token pendek di-mask penuh: tidak ada potongan yang bisa dipakai ulang.
	second, _ := items[1].(map[string]any)
	if strings.Contains(str(t, second["token"], "token"), "short") {
		t.Errorf("token pendek ter-bocor: %v", second["token"])
	}
}

func TestListDeviceTokensEmptyListIsNotNull(t *testing.T) {
	code, bodyText, env := runDeviceRequest(t, http.MethodGet, "/notifications/device-token", nil,
		NewDeviceTokenController(&fakeDeviceTokenRepo{}).List)
	if code != http.StatusOK {
		t.Fatalf("status = %d: %s", code, bodyText)
	}
	data, _ := env["data"].(map[string]any)
	items, ok := data["data"].([]any)
	if !ok {
		t.Fatalf("data.data harus list kosong, bukan null: %#v", env["data"])
	}
	if len(items) != 0 {
		t.Errorf("items = %v, ingin []", items)
	}
}

func TestListDeviceTokensMapsFailure(t *testing.T) {
	repo := &fakeDeviceTokenRepo{listErr: errors.New("select gagal")}
	code, _, _ := runDeviceRequest(t, http.MethodGet, "/notifications/device-token", nil,
		NewDeviceTokenController(repo).List)
	if code != http.StatusInternalServerError {
		t.Fatalf("status = %d, ingin 500", code)
	}
}

func TestUnregisterDeviceTokenScopesDeleteToCaller(t *testing.T) {
	repo := &fakeDeviceTokenRepo{deleted: 1}
	code, bodyText, env := runDeviceRequest(t, http.MethodDelete, "/notifications/device-token", gin.H{
		"token": sampleToken,
	}, NewDeviceTokenController(repo).Unregister)

	if code != http.StatusOK {
		t.Fatalf("status = %d, ingin 200 (helper.NoContent menjawab 200): %s", code, bodyText)
	}
	if env["success"] != true {
		t.Errorf("envelope = %#v", env)
	}
	if len(repo.deleteLog) != 1 {
		t.Fatalf("delete dipanggil %d kali", len(repo.deleteLog))
	}
	// Tanpa user_id di predikat, satu token milik akun lain bisa dihapus.
	if repo.deleteLog[0].userID != 7 || repo.deleteLog[0].token != sampleToken {
		t.Errorf("delete = %#v", repo.deleteLog[0])
	}
}

func TestUnregisterDeviceTokenUnknownIsNotFound(t *testing.T) {
	repo := &fakeDeviceTokenRepo{deleted: 0}
	code, _, env := runDeviceRequest(t, http.MethodDelete, "/notifications/device-token", gin.H{
		"token": sampleToken,
	}, NewDeviceTokenController(repo).Unregister)

	if code != http.StatusNotFound {
		t.Fatalf("status = %d, ingin 404", code)
	}
	if env["success"] != false {
		t.Errorf("envelope = %#v", env)
	}
}

func TestUnregisterDeviceTokenValidatesBody(t *testing.T) {
	for name, body := range map[string]gin.H{
		"token kosong":    {"token": ""},
		"token kebesaran": {"token": strings.Repeat("t", models.MaxDeviceTokenLength+1)},
	} {
		t.Run(name, func(t *testing.T) {
			repo := &fakeDeviceTokenRepo{deleted: 1}
			code, _, env := runDeviceRequest(t, http.MethodDelete, "/notifications/device-token", body,
				NewDeviceTokenController(repo).Unregister)
			if code != http.StatusUnprocessableEntity {
				t.Fatalf("status = %d, ingin 422", code)
			}
			requireErrorKeys(t, env, "token")
			if len(repo.deleteLog) != 0 {
				t.Error("delete tetap dipanggil padahal body tidak valid")
			}
		})
	}
}

// ─── Unit mask ────────────────────────────────────────────────────────────────

func TestMaskDeviceTokenKeepsPrefixAndSuffixOnly(t *testing.T) {
	long := "0123456789abcdefghij"
	if got := maskDeviceToken(long); got != "012345…ghij" {
		t.Errorf("mask(%q) = %q", long, got)
	}

	// Batas: tidak lebih panjang dari prefix+suffix → semuanya jadi titik-titik.
	boundary := "12345678"
	if got := maskDeviceToken(boundary); strings.Contains(got, "1234") {
		t.Errorf("token pendek ter-bocor: %q", got)
	}
	for _, short := range []string{"", "ab", "12345678"} {
		if got := maskDeviceToken(short); got != strings.Repeat("…", len([]rune(short))) {
			t.Errorf("mask(%q) = %q", short, got)
		}
	}

	// Masking tidak boleh pernah mengembalikan masukan apa adanya.
	for _, in := range []string{sampleToken, "a", "abcdefghij"} {
		if maskDeviceToken(in) == in {
			t.Errorf("mask(%q) tidak mengubah apa pun", in)
		}
	}
}
