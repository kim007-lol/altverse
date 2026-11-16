package services

import (
	"encoding/json"
	"strings"

	"aureader/backend/errorhandler"
	"aureader/backend/pkg/modernau"
)

// normalizeAndValidatePhone menaikkan dokumen konfigurasi ponsel ke skema
// terkini lalu memvalidasinya.
//
// Dipakai sebelum menyimpan ke R2 supaya dokumen lama ikut naik versi dan
// dokumen rusak tertolak lebih awal. Tanpa ini, phone_config (kolom JSONB)
// menerima apa pun, termasuk dokumen yang akan merusak tampilan pembaca.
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

// normalizeAndValidateScript menaikkan naskah AU Modern ke skema terkini lalu
// memvalidasinya.
//
// Dipanggil sebelum cek kuota dan sebelum simpan ke R2, supaya kuota
// menghitung bentuk dokumen yang sudah seragam antara dokumen lama dan baru.
func normalizeAndValidateScript(raw *string) (*string, error) {
	if raw == nil || strings.TrimSpace(*raw) == "" {
		return raw, nil
	}
	numbered := autoNumberCheckpoints(*raw)
	normalized, err := modernau.NormalizeToV2(numbered, modernau.KindScript)
	if err != nil {
		return nil, err
	}
	normalized = autoNumberCheckpoints(normalized)
	if err := modernau.Validate(normalized, modernau.KindScript); err != nil {
		return nil, err
	}
	return &normalized, nil
}

// autoNumberCheckpoints mengisi nomor checkpoint yang kosong atau 0 dengan nomor
// urut terkecil yang belum dipakai, supaya author tidak wajib mengetik nomor.
// Dokumen yang bukan JSON objek dikembalikan apa adanya agar validator yang
// melaporkan kesalahannya.
func autoNumberCheckpoints(raw string) string {
	var doc map[string]any
	if err := json.Unmarshal([]byte(raw), &doc); err != nil {
		return raw
	}
	cps, ok := doc["checkpoints"].([]any)
	if !ok || len(cps) == 0 {
		return raw
	}
	used := map[int]bool{}
	for _, c := range cps {
		if m, ok := c.(map[string]any); ok {
			if n, ok := m["id"].(float64); ok && n > 0 {
				used[int(n)] = true
			}
		}
	}
	next := 1
	changed := false
	for _, c := range cps {
		m, ok := c.(map[string]any)
		if !ok {
			continue
		}
		if n, ok := m["id"].(float64); ok && n > 0 {
			continue
		}
		for used[next] {
			next++
		}
		m["id"] = next
		used[next] = true
		changed = true
	}
	if !changed {
		return raw
	}
	out, err := json.Marshal(doc)
	if err != nil {
		return raw
	}
	return string(out)
}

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