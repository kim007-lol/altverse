package media

import (
	"bytes"
	"errors"
	"fmt"
	"net/url"
	"strings"
)

const MaxMediaRefLength = 2048

// SafePublicMediaPrefixes enumerates public media key prefixes served via
// /images and referenced by cover/page/music/avatar URLs. Sensitive buckets
// such as proofs/ or private exports are deliberately excluded.
var SafePublicMediaPrefixes = []string{
	"episodes/",
	"avatars/",
	"banners/",
	"covers/",
	"classic/",
	"music/",
	"assets/",
	"wallpapers/",
}

// IsSafeMediaKey validates a relative R2 object key under the public media prefixes.
func IsSafeMediaKey(p string) bool {
	if p == "" || len(p) > 512 || strings.HasPrefix(p, "/") {
		return false
	}
	if strings.Contains(p, "..") || strings.ContainsAny(p, "\\?#\x00\r\n") {
		return false
	}
	for _, r := range p {
		if r < 0x20 || r == 0x7f || r == ' ' || r == '\t' {
			return false
		}
	}
	for _, prefix := range SafePublicMediaPrefixes {
		if strings.HasPrefix(p, prefix) {
			return true
		}
	}
	return false
}

// ValidateSafeMediaRef enforces a strict zero-trust allowlist on media URLs,
// R2 pointers, and bucket keys before they are persisted to PostgreSQL/R2.
func ValidateSafeMediaRef(raw string) error {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return nil
	}
	if len(trimmed) > MaxMediaRefLength {
		return fmt.Errorf("referensi media melebihi batas %d karakter", MaxMediaRefLength)
	}
	for _, r := range trimmed {
		if r < 0x20 || r == 0x7f || r == ' ' || r == '\t' {
			return errors.New("referensi media mengandung karakter kontrol atau spasi tidak sah")
		}
	}
	if strings.ContainsAny(trimmed, `"'<>`+"`"+`\`) {
		return errors.New("referensi media mengandung karakter berisiko")
	}
	if strings.Contains(trimmed, "..") || strings.HasPrefix(trimmed, "//") {
		return errors.New("referensi media tidak diizinkan")
	}

	lower := strings.ToLower(trimmed)
	for _, dangerous := range []string{"javascript:", "vbscript:", "data:", "file:", "about:", "blob:"} {
		if strings.HasPrefix(lower, dangerous) {
			return errors.New("skema referensi media tidak diizinkan")
		}
	}

	if strings.HasPrefix(lower, "r2://") {
		key := strings.TrimPrefix(trimmed[5:], "/")
		if !IsSafeMediaKey(key) {
			return errors.New("kunci penyimpanan r2 tidak termasuk prefix publik yang sah")
		}
		return nil
	}

	if strings.HasPrefix(lower, "https://") || strings.HasPrefix(lower, "http://") {
		u, err := url.ParseRequestURI(trimmed)
		if err != nil || u.Host == "" {
			return errors.New("tautan media tidak sah")
		}
		cleanPath := strings.ToLower(strings.TrimPrefix(u.Path, "/"))
		if strings.HasPrefix(cleanPath, "proofs/") ||
			strings.HasPrefix(cleanPath, "private/") ||
			strings.Contains(cleanPath, "/proofs/") {
			return errors.New("tautan tidak boleh menunjuk prefix privat")
		}
		return nil
	}

	for _, proxyPrefix := range []string{"/api/v1/images/", "/api/images/", "/images/"} {
		if strings.HasPrefix(lower, proxyPrefix) {
			rest := trimmed[len(proxyPrefix):]
			pathOnly, _, _ := strings.Cut(rest, "?")
			if strings.Contains(rest, "#") || !IsSafeMediaKey(pathOnly) {
				return errors.New("path gambar proxy tidak diizinkan")
			}
			return nil
		}
	}

	if strings.Contains(trimmed, ":") {
		return errors.New("skema referensi media tidak didukung")
	}
	if !IsSafeMediaKey(trimmed) {
		return errors.New("kunci media tidak termasuk prefix publik yang sah")
	}
	return nil
}

// LooksLikeMarkupOrScript reports whether byte content begins with HTML, SVG,
// XML, or script signatures that must never be served inline from the API proxy.
func LooksLikeMarkupOrScript(sample []byte) bool {
	trimmed := bytes.TrimSpace(bytes.TrimPrefix(sample, []byte("\xef\xbb\xbf")))
	if len(trimmed) == 0 {
		return false
	}
	lower := strings.ToLower(string(trimmed[:min(len(trimmed), 256)]))
	for _, sig := range []string{"<!doctype", "<html", "<svg", "<?xml", "<script", "<iframe", "<object"} {
		if strings.HasPrefix(lower, sig) || strings.Contains(lower, "<script") {
			return true
		}
	}
	return false
}

