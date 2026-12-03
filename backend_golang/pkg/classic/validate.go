package classic

import (
	"context"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"math"
	"sort"
	"strings"
	"unicode"

	"aureader/backend/pkg/media"
)

const (
	MinFontScale     = 0.80
	MaxFontScale     = 1.35
	DefaultFontScale = 1.0
)

// InlineMediaOffloader converts an inline raster data-URI into an R2 bucket key.
type InlineMediaOffloader func(ctx context.Context, filename, mime string, raw []byte) (string, error)

type PanelInput struct {
	Mode               string
	Skin               string
	SourceKind         string
	DocJSON            json.RawMessage
	AllowHideWatermark bool
}

type NormalizedPanel struct {
	SourceKind    string
	Mode          string
	Skin          string
	SchemaVersion int
	DocJSON       json.RawMessage
	DocHash       string
	CastRefs      []string
}

var mediaKeys = map[string]bool{
	"imageurl":        true,
	"avatarurl":       true,
	"wallpaperurl":    true,
	"musiccover":      true,
	"bgimage":         true,
	"backgroundimage": true,
	"photo":           true,
	"photourl":        true,
	"thumbnailurl":    true,
	"bannerurl":       true,
	"coverurl":        true,
	"targetavatarurl": true,
	"hostavatarurl":   true,
	"cohostavatarurl": true,
	"mediaurl":        true,
	"frontcameraurl":  true,
	"mainmediaurl":    true,
	"cohostmediaurl":  true,
	"url":             true,
	"r2key":           true,
	"frontimage":         true,
	"backimage":          true,
	"coverimage":         true,
	"storyreplyimageurl": true,
	"cardphotourl":       true,
	"secondavatarurl":    true,
	"matchavatarurl":     true,
}

var mediaSliceKeys = map[string]bool{
	"images": true,
	"photos": true,
}

var castRefKeys = map[string]bool{
	"contactid":    true,
	"senderid":     true,
	"authorid":     true,
	"charkey":      true,
	"characterkey": true,
}

// ValidateAndNormalizePanel enforces anti-forgery, media/XSS rules, size/array caps,
// inline raster offload, live-linked cast extraction, and canonical doc_hash calculation.
func ValidateAndNormalizePanel(ctx context.Context, in PanelInput, offloader InlineMediaOffloader) (*NormalizedPanel, error) {
	if IsBannedSkin(in.Skin) || IsBannedSkin(in.Mode) {
		return nil, errors.New("Jenis panel atau skin ini dilarang karena berpotensi memalsukan bukti transaksi atau dokumen identitas resmi.")
	}

	normSkin := NormalizeSkin(in.Skin)
	if normSkin == "" {
		normSkin = "imessage_glass"
	}
	skinDef, ok := LookupSkin(normSkin)
	if !ok {
		return nil, fmt.Errorf("skin panel %q tidak dikenal", in.Skin)
	}

	mode := strings.ToLower(strings.TrimSpace(in.Mode))
	if mode == "" {
		mode = skinDef.Mode
	}
	if !IsValidMode(mode) {
		return nil, fmt.Errorf("mode panel %q tidak dikenal", in.Mode)
	}

	sourceKind := strings.ToLower(strings.TrimSpace(in.SourceKind))
	if sourceKind == "composer" {
		sourceKind = "studio"
	}
	if sourceKind == "" {
		if mode == "image" && skinDef.ID == "upload_image" {
			sourceKind = "upload"
		} else {
			sourceKind = "studio"
		}
	}
	if sourceKind != "studio" && sourceKind != "upload" {
		return nil, fmt.Errorf("source_kind panel %q tidak valid", in.SourceKind)
	}

	raw := bytesTrimSpace(in.DocJSON)
	if len(raw) == 0 {
		raw = []byte("{}")
	}
	if len(raw) > Limits.MaxDocBytes {
		return nil, fmt.Errorf("ukuran dokumen panel melebihi batas %d byte", Limits.MaxDocBytes)
	}

	var doc map[string]interface{}
	if err := json.Unmarshal(raw, &doc); err != nil {
		return nil, errors.New("doc_json panel harus berupa objek JSON yang valid")
	}
	if doc == nil {
		doc = map[string]interface{}{}
	}

	// Author Pro may opt out of the default watermark; free accounts always carry the disclaimer.
	hideWatermark := false
	if in.AllowHideWatermark {
		if v, ok := doc["showWatermark"].(bool); ok && !v {
			hideWatermark = true
		}
		if v, ok := doc["show_watermark"].(bool); ok && !v {
			hideWatermark = true
		}
	}

	// Sanitize and enforce locked-prefix or clamped author watermark.
	if wmRaw, ok := doc["watermark"]; ok {
		wmStr, isStr := wmRaw.(string)
		if !isStr {
			return nil, errors.New("watermark panel harus berupa teks")
		}
		if hideWatermark && strings.TrimSpace(wmStr) == "" {
			doc["watermark"] = ""
		} else {
			doc["watermark"] = sanitizeWatermark(wmStr)
		}
	}
	if wmTextRaw, ok := doc["watermarkText"]; ok {
		wmStr, isStr := wmTextRaw.(string)
		if !isStr {
			return nil, errors.New("watermarkText panel harus berupa teks")
		}
		if hideWatermark && strings.TrimSpace(wmStr) == "" {
			doc["watermarkText"] = ""
		} else {
			doc["watermarkText"] = sanitizeWatermark(wmStr)
		}
	}
	if hideWatermark {
		doc["showWatermark"] = false
		if _, hasShowSnake := doc["show_watermark"]; hasShowSnake {
			doc["show_watermark"] = false
		}
	} else {
		// Fiction disclaimer watermark cannot be suppressed by non-Pro accounts.
		if _, hasShow := doc["showWatermark"]; hasShow {
			doc["showWatermark"] = true
		}
		if _, hasShowSnake := doc["show_watermark"]; hasShowSnake {
			doc["show_watermark"] = true
		}
	}

	if err := normalizeDocFontScale(doc); err != nil {
		return nil, err
	}
	if err := normalizeDocEmojiStyle(doc); err != nil {
		return nil, err
	}

	castSet := make(map[string]struct{})
	sanitized, err := sanitizeMap(ctx, doc, castSet, offloader)
	if err != nil {
		return nil, err
	}

	canonicalDocBytes, err := json.Marshal(sanitized)
	if err != nil {
		return nil, err
	}
	if len(canonicalDocBytes) > Limits.MaxDocBytes {
		return nil, fmt.Errorf("ukuran dokumen panel setelah normalisasi melebihi batas %d byte", Limits.MaxDocBytes)
	}

	// Stable DocHash commits mode, skin, and sorted canonical doc_json bytes.
	hashEnvelope := struct {
		Mode string          `json:"mode"`
		Skin string          `json:"skin"`
		Doc  json.RawMessage `json:"doc"`
	}{Mode: mode, Skin: skinDef.ID, Doc: canonicalDocBytes}
	hashBytes, _ := json.Marshal(hashEnvelope)
	sum := sha256.Sum256(hashBytes)

	castRefs := make([]string, 0, len(castSet))
	for k := range castSet {
		castRefs = append(castRefs, k)
	}
	sort.Strings(castRefs)

	return &NormalizedPanel{
		SourceKind:    sourceKind,
		Mode:          mode,
		Skin:          skinDef.ID,
		SchemaVersion: CurrentFormatVersion,
		DocJSON:       canonicalDocBytes,
		DocHash:       hex.EncodeToString(sum[:]),
		CastRefs:      castRefs,
	}, nil
}

func bytesTrimSpace(b []byte) []byte {
	return []byte(strings.TrimSpace(string(b)))
}

func normalizeDocFontScale(doc map[string]interface{}) error {
	for _, key := range []string{"fontScale", "font_scale"} {
		rawVal, exists := doc[key]
		if !exists || rawVal == nil {
			continue
		}
		num, ok := rawVal.(float64)
		if !ok || math.IsNaN(num) || math.IsInf(num, 0) {
			return errors.New("fontScale panel harus berupa angka yang valid")
		}
		if num < MinFontScale {
			num = MinFontScale
		} else if num > MaxFontScale {
			num = MaxFontScale
		}
		clamped := math.Round(num*100) / 100
		doc["fontScale"] = clamped
		if key == "font_scale" {
			delete(doc, "font_scale")
		}
	}
	return nil
}

func normalizeDocEmojiStyle(doc map[string]interface{}) error {
	for _, key := range []string{"emojiStyle", "emoji_style"} {
		rawVal, exists := doc[key]
		if !exists || rawVal == nil {
			continue
		}
		str, ok := rawVal.(string)
		if !ok {
			return errors.New("emojiStyle panel harus berupa teks native atau ios")
		}
		norm := strings.ToLower(strings.TrimSpace(str))
		switch norm {
		case "", "native":
			doc["emojiStyle"] = "native"
		case "ios":
			doc["emojiStyle"] = "ios"
		default:
			return fmt.Errorf("emojiStyle %q tidak didukung, gunakan native atau ios", str)
		}
		if key == "emoji_style" {
			delete(doc, "emoji_style")
		}
	}
	return nil
}

func sanitizeWatermark(raw string) string {
	clean := StripUnsafeControl(raw)
	if clean == "" {
		return DefaultWatermark
	}
	runes := []rune(clean)
	if len(runes) > Limits.MaxWatermarkLen {
		clean = string(runes[:Limits.MaxWatermarkLen])
	}
	return clean
}

// StripUnsafeControl removes ASCII control characters (except newline/tab) and Unicode bidi overrides.
func StripUnsafeControl(s string) string {
	var b strings.Builder
	b.Grow(len(s))
	for _, r := range s {
		if isUnsafeRune(r) {
			continue
		}
		b.WriteRune(r)
	}
	return strings.TrimSpace(b.String())
}

func isUnsafeRune(r rune) bool {
	if r < 0x20 && r != '\n' && r != '\r' && r != '\t' {
		return true
	}
	if r == 0x7F || (r >= 0x202A && r <= 0x202E) || (r >= 0x2066 && r <= 0x2069) || r == 0x200F {
		return true
	}
	return unicode.Is(unicode.Cf, r) && r != 0x200D && r != 0xFE0F
}

func sanitizeMap(
	ctx context.Context,
	m map[string]interface{},
	castSet map[string]struct{},
	offloader InlineMediaOffloader,
) (map[string]interface{}, error) {
	out := make(map[string]interface{}, len(m))
	for k, v := range m {
		lowerK := strings.ToLower(k)
		switch {
		case mediaKeys[lowerK]:
			if v == nil || v == "" {
				continue
			}
			str, ok := v.(string)
			if !ok {
				return nil, fmt.Errorf("field media %s harus berupa string", k)
			}
			safeRef, err := normalizeMediaValue(ctx, lowerK, str, offloader)
			if err != nil {
				return nil, err
			}
			out[k] = safeRef

		case mediaSliceKeys[lowerK]:
			arr, ok := v.([]interface{})
			if !ok {
				out[k] = v
				continue
			}
			if len(arr) > Limits.MaxPhotosPerPanel {
				return nil, fmt.Errorf("maksimal %d foto per panel", Limits.MaxPhotosPerPanel)
			}
			normArr := make([]interface{}, 0, len(arr))
			for idx, item := range arr {
				switch typed := item.(type) {
				case string:
					safeRef, err := normalizeMediaValue(ctx, fmt.Sprintf("%s-%d", lowerK, idx), typed, offloader)
					if err != nil {
						return nil, err
					}
					normArr = append(normArr, safeRef)
				case map[string]interface{}:
					nested, err := sanitizeMap(ctx, typed, castSet, offloader)
					if err != nil {
						return nil, err
					}
					normArr = append(normArr, nested)
				default:
					return nil, fmt.Errorf("elemen media %s tidak valid", k)
				}
			}
			out[k] = normArr

		case castRefKeys[lowerK]:
			if s, ok := v.(string); ok {
				s = StripUnsafeControl(s)
				if s != "" {
					castSet[s] = struct{}{}
					out[k] = s
				}
			}

		case lowerK == "participants":
			if arr, ok := v.([]interface{}); ok {
				if len(arr) > Limits.MaxCharactersPerSeries {
					return nil, errors.New("terlalu banyak peserta dalam satu panel")
				}
				cleaned := make([]interface{}, 0, len(arr))
				for _, item := range arr {
					switch p := item.(type) {
					case string:
						ps := StripUnsafeControl(p)
						if ps != "" {
							castSet[ps] = struct{}{}
							cleaned = append(cleaned, ps)
						}
					case map[string]interface{}:
						nested, err := sanitizeMap(ctx, p, castSet, offloader)
						if err != nil {
							return nil, err
						}
						cleaned = append(cleaned, nested)
					}
				}
				out[k] = cleaned
			}

		default:
			nv, err := sanitizeAny(ctx, lowerK, v, castSet, offloader)
			if err != nil {
				return nil, err
			}
			out[k] = nv
		}
	}
	return out, nil
}

func sanitizeAny(
	ctx context.Context,
	key string,
	v interface{},
	castSet map[string]struct{},
	offloader InlineMediaOffloader,
) (interface{}, error) {
	switch typed := v.(type) {
	case map[string]interface{}:
		return sanitizeMap(ctx, typed, castSet, offloader)
	case []interface{}:
		switch key {
		case "messages":
			if len(typed) > Limits.MaxMessagesPerPanel {
				return nil, fmt.Errorf("maksimal %d bubble pesan dalam satu panel", Limits.MaxMessagesPerPanel)
			}
		case "replies":
			if len(typed) > Limits.MaxRepliesPerPanel {
				return nil, fmt.Errorf("maksimal %d balasan dalam satu panel", Limits.MaxRepliesPerPanel)
			}
		case "notifications":
			if len(typed) > Limits.MaxNotificationsPanel {
				return nil, fmt.Errorf("maksimal %d notifikasi dalam satu lockscreen", Limits.MaxNotificationsPanel)
			}
		case "gridphotos":
			if len(typed) > 9 {
				return nil, errors.New("maksimal 9 foto grid profil dalam satu panel")
			}
		case "highlights":
			if len(typed) > 8 {
				return nil, errors.New("maksimal 8 sorotan profil dalam satu panel")
			}
		case "viewers":
			if len(typed) > 12 {
				return nil, errors.New("maksimal 12 penonton story dalam satu panel")
			}
		case "notes":
			if len(typed) > 10 {
				return nil, errors.New("maksimal 10 catatan notes dalam satu panel")
			}
		case "livecomments":
			if len(typed) > 14 {
				return nil, errors.New("maksimal 14 komentar live dalam satu panel")
			}
		case "inboxrows":
			if len(typed) > 12 {
				return nil, errors.New("maksimal 12 baris kotak masuk dalam satu panel")
			}
		case "emails":
			if len(typed) > 8 {
				return nil, errors.New("maksimal 8 pesan email atau kerja dalam satu panel")
			}
		case "searchresults":
			if len(typed) > 8 {
				return nil, errors.New("maksimal 8 hasil pencarian dalam satu panel")
			}
		case "feedposts":
			if len(typed) > 6 {
				return nil, errors.New("maksimal 6 post beranda dalam satu panel")
			}
		case "suggestions":
			if len(typed) > 8 {
				return nil, errors.New("maksimal 8 saran pencarian dalam satu panel")
			}
		}
		out := make([]interface{}, 0, len(typed))
		for _, elem := range typed {
			ne, err := sanitizeAny(ctx, "", elem, castSet, offloader)
			if err != nil {
				return nil, err
			}
			out = append(out, ne)
		}
		return out, nil
	case string:
		cleaned := StripUnsafeControl(typed)
		if runes := []rune(cleaned); len(runes) > Limits.MaxTextLen {
			cleaned = string(runes[:Limits.MaxTextLen])
		}
		return cleaned, nil
	default:
		return v, nil
	}
}

func normalizeMediaValue(ctx context.Context, field, raw string, offloader InlineMediaOffloader) (string, error) {
	s := strings.TrimSpace(raw)
	if s == "" {
		return "", nil
	}
	lower := strings.ToLower(s)
	if strings.HasPrefix(lower, "data:") {
		if strings.HasPrefix(lower, "data:image/svg") || strings.HasPrefix(lower, "data:text/") || strings.HasPrefix(lower, "data:application/") {
			return "", errors.New("URI media SVG atau skrip tidak diizinkan")
		}
		commaIdx := strings.Index(s, ",")
		if commaIdx < 0 || !strings.Contains(lower[:commaIdx], ";base64") {
			return "", errors.New("format data URI media tidak didukung")
		}
		header := lower[:commaIdx]
		mimeType := strings.TrimPrefix(strings.Split(header, ";")[0], "data:")
		switch mimeType {
		case "image/png", "image/jpeg", "image/jpg", "image/webp", "image/gif":
		default:
			return "", fmt.Errorf("format gambar inline %q tidak didukung", mimeType)
		}
		if offloader == nil {
			return "", errors.New("gambar base64 inline harus diunggah lebih dulu lewat penyimpanan media")
		}
		rawBytes, err := base64.StdEncoding.DecodeString(s[commaIdx+1:])
		if err != nil {
			return "", errors.New("encoding base64 gambar tidak valid")
		}
		key, err := offloader(ctx, field+".png", mimeType, rawBytes)
		if err != nil {
			return "", fmt.Errorf("gagal menyimpan media inline: %w", err)
		}
		return key, nil
	}
	if err := media.ValidateSafeMediaRef(s); err != nil {
		return "", fmt.Errorf("referensi media %q tidak diizinkan: %w", field, err)
	}
	return s, nil
}
