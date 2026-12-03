package helper

import (
	"errors"
	"testing"

	"github.com/gin-gonic/gin"
	"github.com/go-playground/validator/v10"
)

// Klien membaca errors.values.first, jadi `errors` wajib map[field][]pesan -
// string mentah bikin Flutter gagal parse setiap respons 422.
func TestNormalizeErrorsAlwaysReturnsFieldMap(t *testing.T) {
	type payload struct {
		Email   string `json:"email"    binding:"required,email"`
		PenName string `json:"pen_name" binding:"required"`
	}

	// Gin memakai tag `binding`, bukan `validate`.
	v := validator.New()
	v.SetTagName("binding")
	ve := v.Struct(payload{Email: "bukan-email"})
	got := normalizeErrors(ve)
	if len(got["email"]) == 0 || len(got["pen_name"]) == 0 {
		t.Fatalf("field validasi hilang: %v", got)
	}
	if got["pen_name"][0] != "pen_name wajib diisi" {
		t.Errorf("pesan tidak ramah: %q", got["pen_name"][0])
	}

	for name, in := range map[string]interface{}{
		"string":      "invalid character 'x'",
		"plain error": errors.New("EOF"),
		"nil":         nil,
		"angka":       42,
	} {
		if out := normalizeErrors(in); len(out) == 0 {
			t.Errorf("%s: errors kosong", name)
		} else if len(out["message"]) == 0 {
			t.Errorf("%s: tidak ada kunci message: %v", name, out)
		}
	}
}

// Handler menulis gin.H{"field": "copy"} di banyak tempat. Sebelum case gin.H
// ada, nilai itu jatuh ke branch default dan penulis melihat "map[image_path:
// Maksimal...]" - sintaks Go muncul di UI. Test ini mengunci bentuk payload.
func TestNormalizeErrorsUnwrapsFieldMessages(t *testing.T) {
	const msg = "Maksimal 100 halaman per episode."

	cases := map[string]map[string][]string{
		"gin.H":           normalizeErrors(gin.H{"image_path": msg}),
		"map string":      normalizeErrors(map[string]string{"image_path": msg}),
		"map interface{}": normalizeErrors(map[string]interface{}{"image_path": msg}),
	}

	for name, got := range cases {
		if len(got["image_path"]) != 1 || got["image_path"][0] != msg {
			t.Errorf("%s: errors.image_path = %v, want [%q]", name, got["image_path"], msg)
		}
		if _, leaked := got["message"]; leaked {
			t.Errorf("%s: copy field malah masuk ke message: %v", name, got)
		}
	}

	// Nilai list harus dipertahankan, bukan dicetak jadi "[satu dua]".
	got := normalizeErrors(gin.H{"detail": []string{"satu", "dua"}})
	if len(got["detail"]) != 2 || got["detail"][1] != "dua" {
		t.Errorf("errors.detail = %v, want [satu dua]", got["detail"])
	}
}

func TestRegistrationConsentValidationUsesReadableMessages(t *testing.T) {
	type payload struct {
		TosAccepted  bool `binding:"required"`
		AgeConfirmed bool `binding:"required"`
	}
	v := validator.New()
	v.SetTagName("binding")
	got := normalizeErrors(v.Struct(payload{}))
	if got["tos_accepted"][0] != "Setujui ketentuan layanan dan kebijakan privasi sebelum mendaftar." ||
		got["age_confirmed"][0] != "Konfirmasi bahwa usia Anda memenuhi syarat sebelum mendaftar." {
		t.Fatalf("consent validation does not explain the action: %#v", got)
	}
}
