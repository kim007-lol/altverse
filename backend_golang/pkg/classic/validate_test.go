package classic

import (
	"context"
	"encoding/json"
	"strings"
	"testing"
)

func TestValidatePanelRejectsBannedForgerySkins(t *testing.T) {
	banned := []string{"bank_transfer", "bri_transfer", "ktp", "paspor", "surat_resmi", "qris_receipt"}
	for _, skin := range banned {
		_, err := ValidateAndNormalizePanel(context.Background(), PanelInput{
			Mode:    "image",
			Skin:    skin,
			DocJSON: json.RawMessage(`{"text":"Transfer Rp 1.000.000"}`),
		}, nil)
		if err == nil {
			t.Fatalf("expected banned skin %q to be rejected", skin)
		}
	}
}

func TestValidatePanelRejectsXSSAndOffloadsInlineRasterBase64(t *testing.T) {
	_, err := ValidateAndNormalizePanel(context.Background(), PanelInput{
		Mode:    "chat",
		Skin:    "whatsapp",
		DocJSON: json.RawMessage(`{"messages":[{"senderId":"c_ares","sender":"Ares","text":"hi","imageUrl":"data:image/svg+xml;base64,PHN2Zz4="}]}`),
	}, nil)
	if err == nil {
		t.Fatal("expected SVG data URI inside doc_json to be rejected")
	}

	_, err = ValidateAndNormalizePanel(context.Background(), PanelInput{
		Mode:    "chat",
		Skin:    "whatsapp",
		DocJSON: json.RawMessage(`{"messages":[{"senderId":"c_ares","sender":"Ares","text":"hi","imageUrl":"data:image/png;base64,AAAA"}]}`),
	}, nil)
	if err == nil {
		t.Fatal("expected inline raster base64 without offloader to be rejected so raw base64 never enters JSONB")
	}

	offloadedCalled := false
	res, err := ValidateAndNormalizePanel(context.Background(), PanelInput{
		Mode: "chat",
		Skin: "imessage_ios26", // alias normalizes to imessage_glass
		DocJSON: json.RawMessage(`{
			"contactId": "c_hero",
			"watermark": "\u202EAuthor\u0000WatermarkThatExceedsTheFortyEightCharacterLimitHere",
			"messages": [
				{"senderId":"c_hero","sender":"Hero","text":"Look","imageUrl":"data:image/png;base64,iVBORw0KGgo="},
				{"senderId":"c_me","sender":"Aku","text":"Nice","imageUrl":"classic/existing.webp"}
			]
		}`),
	}, func(_ context.Context, filename, mime string, raw []byte) (string, error) {
		offloadedCalled = true
		return "classic/offloaded-1.webp", nil
	})
	if err != nil {
		t.Fatalf("unexpected validation failure: %v", err)
	}
	if !offloadedCalled {
		t.Fatal("expected inline raster base64 to call offloader")
	}
	if res.Skin != "imessage_glass" {
		t.Fatalf("expected alias imessage_ios26 -> imessage_glass, got %q", res.Skin)
	}
	if strings.Contains(string(res.DocJSON), "data:image/") {
		t.Fatalf("offloaded doc_json must not retain data:image URI: %s", string(res.DocJSON))
	}
	if !strings.Contains(string(res.DocJSON), "classic/offloaded-1.webp") {
		t.Fatalf("expected offloaded R2 key inside doc_json: %s", string(res.DocJSON))
	}
	if len(res.CastRefs) != 2 || res.CastRefs[0] != "c_hero" || res.CastRefs[1] != "c_me" {
		t.Fatalf("unexpected CastRefs: %#v", res.CastRefs)
	}
	var parsed map[string]interface{}
	_ = json.Unmarshal(res.DocJSON, &parsed)
	wm, _ := parsed["watermark"].(string)
	if wm == "" || len([]rune(wm)) > Limits.MaxWatermarkLen || strings.Contains(wm, "\u202E") || strings.Contains(wm, "\x00") {
		t.Fatalf("watermark was not sanitized/clamped properly: %q", wm)
	}
}

func TestValidateFase6SkinsNestedMediaBoundsAndCastRefs(t *testing.T) {
	// 1. All 14 Fase 6 skins normalize & validate cleanly, including nested characterKey in CastRefs.
	fase6Samples := []struct {
		mode string
		skin string
	}{
		{"profile", "x_profile"},
		{"profile", "ig_profile"},
		{"profile", "tiktok_profile"},
		{"story", "ig_story"},
		{"story", "bereal_dual"},
		{"story", "story_views"},
		{"story_notes", "ig_note"},
		{"story_notes", "ig_note_reply"},
		{"live", "tiktok_live"},
		{"live", "ig_live"},
		{"inbox", "imessage_inbox"},
		{"inbox", "ig_inbox"},
		{"corpo", "gmail_thread"},
		{"corpo", "teams_work_chat"},
	}
	for _, s := range fase6Samples {
		res, err := ValidateAndNormalizePanel(context.Background(), PanelInput{
			Mode:    s.mode,
			Skin:    s.skin,
			DocJSON: json.RawMessage(`{"characterKey":"c_kai","bannerUrl":"classic/banner.webp","gridPhotos":[{"id":"g1","url":"classic/g1.webp"}]}`),
		}, nil)
		if err != nil {
			t.Fatalf("expected Fase 6 %s/%s to validate: %v", s.mode, s.skin, err)
		}
		if res.Skin != s.skin || res.Mode != s.mode {
			t.Fatalf("unexpected normalized pair: %+v", res)
		}
		if len(res.CastRefs) != 1 || res.CastRefs[0] != "c_kai" {
			t.Fatalf("expected characterKey in CastRefs for %s, got %v", s.skin, res.CastRefs)
		}
	}

	// 2. Reject javascript: / SVG URI inside nested Fase 6 gridPhotos / highlights / viewers.
	unsafePayloads := []string{
		`{"gridPhotos":[{"id":"g1","url":"javascript:alert(1)"}]}`,
		`{"highlights":[{"id":"h1","coverUrl":"data:image/svg+xml;base64,PHN2Zz4="}]}`,
		`{"viewers":[{"id":"v1","avatarUrl":"vbscript:msgbox(1)"}]}`,
		`{"bannerUrl":"javascript:void(0)"}`,
		`{"hostAvatarUrl":"data:image/svg+xml;base64,PHN2Zz4="}`,
		`{"mediaUrl":"javascript:alert(1)"}`,
		`{"frontCameraUrl":"vbscript:evil()"}`,
		`{"mainMediaUrl":"data:image/svg+xml;base64,PHN2Zz4="}`,
		`{"coHostMediaUrl":"file:///etc/passwd"}`,
	}
	for _, payload := range unsafePayloads {
		if _, err := ValidateAndNormalizePanel(context.Background(), PanelInput{
			Mode:    "profile",
			Skin:    "ig_profile",
			DocJSON: json.RawMessage(payload),
		}, nil); err == nil {
			t.Fatalf("expected unsafe media URL rejected for %s", payload)
		}
	}

	// 3. Enforce array length caps on Fase 6 collections.
	var grid10 []string
	for i := 0; i < 10; i++ {
		grid10 = append(grid10, `{"id":"g"}`)
	}
	if _, err := ValidateAndNormalizePanel(context.Background(), PanelInput{
		Mode:    "profile",
		Skin:    "ig_profile",
		DocJSON: json.RawMessage(`{"gridPhotos":[` + strings.Join(grid10, ",") + `]}`),
	}, nil); err == nil {
		t.Fatal("expected >9 gridPhotos to fail server validation")
	}

	var emails9 []string
	for i := 0; i < 9; i++ {
		emails9 = append(emails9, `{"id":"e","body":"hi"}`)
	}
	if _, err := ValidateAndNormalizePanel(context.Background(), PanelInput{
		Mode:    "corpo",
		Skin:    "gmail_thread",
		DocJSON: json.RawMessage(`{"emails":[` + strings.Join(emails9, ",") + `]}`),
	}, nil); err == nil {
		t.Fatal("expected >8 emails to fail server validation")
	}
}

func TestValidatePanelEnforcesWatermarkTextAndPreventsWatermarkHide(t *testing.T) {
	res, err := ValidateAndNormalizePanel(context.Background(), PanelInput{
		Mode: "chat",
		Skin: "whatsapp",
		DocJSON: json.RawMessage(`{
			"showWatermark": false,
			"show_watermark": false,
			"watermarkText": "\u202EAuthor\u0000BioLongTextExceedingFortyEightCharactersHereForSure",
			"messages": [{"senderId":"c1","sender":"Kai","text":"Halo"}]
		}`),
	}, nil)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	var parsed map[string]interface{}
	if uErr := json.Unmarshal(res.DocJSON, &parsed); uErr != nil {
		t.Fatalf("unmarshal doc_json: %v", uErr)
	}
	if parsed["showWatermark"] != true || parsed["show_watermark"] != true {
		t.Fatalf("expected showWatermark and show_watermark forced true, got %#v / %#v", parsed["showWatermark"], parsed["show_watermark"])
	}
	wmText, _ := parsed["watermarkText"].(string)
	if wmText == "" || len([]rune(wmText)) > Limits.MaxWatermarkLen || strings.Contains(wmText, "\u202E") || strings.Contains(wmText, "\x00") {
		t.Fatalf("watermarkText was not sanitized/clamped: %q", wmText)
	}
}

func TestValidatePanelNormalizesComposerSourceKindToStudio(t *testing.T) {
	res, err := ValidateAndNormalizePanel(context.Background(), PanelInput{
		Mode:       "chat",
		Skin:       "imessage_glass",
		SourceKind: "composer",
		DocJSON:    json.RawMessage(`{"messages":[{"senderId":"c1","sender":"Kai","text":"Halo"}]}`),
	}, nil)
	if err != nil {
		t.Fatalf("expected composer source_kind accepted, got error: %v", err)
	}
	if res.SourceKind != "studio" {
		t.Fatalf("SourceKind = %q, want %q", res.SourceKind, "studio")
	}
}

func TestValidatePanelAllowsAuthorProWatermarkHide(t *testing.T) {
	res, err := ValidateAndNormalizePanel(context.Background(), PanelInput{
		Mode:               "chat",
		Skin:               "whatsapp",
		AllowHideWatermark: true,
		DocJSON: json.RawMessage(`{
			"showWatermark": false,
			"watermarkText": "",
			"messages": [{"senderId":"c1","sender":"Kai","text":"Halo"}]
		}`),
	}, nil)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	var parsed map[string]interface{}
	if uErr := json.Unmarshal(res.DocJSON, &parsed); uErr != nil {
		t.Fatalf("unmarshal doc_json: %v", uErr)
	}
	if parsed["showWatermark"] != false {
		t.Fatalf("expected showWatermark=false for Author Pro, got %#v", parsed["showWatermark"])
	}
	if wm, _ := parsed["watermarkText"].(string); wm != "" {
		t.Fatalf("expected empty watermarkText when Author Pro hides watermark, got %q", wm)
	}
}

func TestValidatePanelClampsFontScaleAndPreservesLegacyOmission(t *testing.T) {
	// Legacy panel without fontScale keeps it omitted so existing DocHash stays backward-compatible.
	legacy, err := ValidateAndNormalizePanel(context.Background(), PanelInput{
		Mode:    "chat",
		Skin:    "whatsapp",
		DocJSON: json.RawMessage(`{"messages":[{"senderId":"c1","sender":"Kai","text":"Halo"}]}`),
	}, nil)
	if err != nil {
		t.Fatalf("legacy panel failed: %v", err)
	}
	var legacyDoc map[string]interface{}
	_ = json.Unmarshal(legacy.DocJSON, &legacyDoc)
	if _, has := legacyDoc["fontScale"]; has {
		t.Fatalf("expected fontScale omitted for legacy panel, got %#v", legacyDoc["fontScale"])
	}

	// Clamp below minimum -> 0.80
	low, err := ValidateAndNormalizePanel(context.Background(), PanelInput{
		Mode:    "chat",
		Skin:    "whatsapp",
		DocJSON: json.RawMessage(`{"fontScale":0.4,"messages":[]}`),
	}, nil)
	if err != nil {
		t.Fatalf("low fontScale failed: %v", err)
	}
	var lowDoc map[string]interface{}
	_ = json.Unmarshal(low.DocJSON, &lowDoc)
	if lowDoc["fontScale"] != 0.8 {
		t.Fatalf("expected fontScale clamped to 0.8, got %#v", lowDoc["fontScale"])
	}

	// Clamp above maximum -> 1.35 and normalize snake_case font_scale -> fontScale
	high, err := ValidateAndNormalizePanel(context.Background(), PanelInput{
		Mode:    "narration",
		Skin:    "paper",
		DocJSON: json.RawMessage(`{"font_scale":2.5,"text":"Narasi"}`),
	}, nil)
	if err != nil {
		t.Fatalf("high font_scale failed: %v", err)
	}
	var highDoc map[string]interface{}
	_ = json.Unmarshal(high.DocJSON, &highDoc)
	if highDoc["fontScale"] != 1.35 {
		t.Fatalf("expected fontScale clamped to 1.35, got %#v", highDoc["fontScale"])
	}
	if _, hasSnake := highDoc["font_scale"]; hasSnake {
		t.Fatalf("expected snake_case font_scale removed after normalization")
	}

	// Non-numeric fontScale rejected
	if _, err := ValidateAndNormalizePanel(context.Background(), PanelInput{
		Mode:    "chat",
		Skin:    "whatsapp",
		DocJSON: json.RawMessage(`{"fontScale":"besar"}`),
	}, nil); err == nil {
		t.Fatal("expected non-numeric fontScale to be rejected")
	}
}

func TestValidateFase2SkinsMediaBoundsEmojiStyleAndDeterminism(t *testing.T) {
	samples := []struct {
		mode string
		skin string
		doc  string
	}{
		{"story", "wa_status", `{"characterKey":"c_kalu","bgPreset":"senja","text":"Malam di peron 4","emojiStyle":"ios"}`},
		{"dating", "bumble_swipe", `{"characterKey":"c_aru","cardPhotoUrl":"classic/aru.webp","swipeState":"right","age":24}`},
		{"dating", "bumble_match", `{"characterKey":"c_kalu","secondAvatarUrl":"classic/aru.webp","matchAvatarUrl":"classic/kalu.webp"}`},
		{"chat", "bumble_chat", `{"contactId":"c_aru","emojiStyle":"ios","messages":[{"senderId":"c_aru","text":"Hai!","storyReply":{"platform":"wa_status","authorName":"Kalu","storyReplyImageUrl":"classic/st1.webp"}}]}`},
		{"chat", "x_dm", `{"contactId":"c_aru","messages":[{"senderId":"c_kalu","text":"DM X masuk","isMe":true}]}`},
		{"inbox", "x_dm_inbox", `{"characterKey":"c_kalu","inboxRows":[{"id":"r1","name":"Aru","preview":"Cek DM"}]}`},
		{"post", "x_home", `{"tab":"for_you","feedPosts":[{"id":"fp1","authorId":"c_aru","text":"Hujan lagi"}]}`},
		{"search", "google_search", `{"query":"stasiun manggarai 2026","suggestions":["stasiun manggarai peron 4"],"searchResults":[{"id":"sr1","title":"Jadwal KRL","displayUrl":"krl.example/jadwal","snippet":"Jadwal kereta terakhir pukul 23:45."}]}`},
	}
	for _, tc := range samples {
		res1, err := ValidateAndNormalizePanel(context.Background(), PanelInput{
			Mode:    tc.mode,
			Skin:    tc.skin,
			DocJSON: json.RawMessage(tc.doc),
		}, nil)
		if err != nil {
			t.Fatalf("expected Fase 2 %s/%s to validate: %v", tc.mode, tc.skin, err)
		}
		res2, err := ValidateAndNormalizePanel(context.Background(), PanelInput{
			Mode:    tc.mode,
			Skin:    tc.skin,
			DocJSON: json.RawMessage(tc.doc),
		}, nil)
		if err != nil {
			t.Fatalf("second pass %s/%s failed: %v", tc.mode, tc.skin, err)
		}
		if res1.DocHash != res2.DocHash {
			t.Fatalf("non-deterministic DocHash for %s: %s != %s", tc.skin, res1.DocHash, res2.DocHash)
		}
		if res1.Skin != tc.skin || res1.Mode != tc.mode {
			t.Fatalf("unexpected normalized pair for %s: %+v", tc.skin, res1)
		}
		if tc.skin != "google_search" && len(res1.CastRefs) == 0 {
			t.Fatalf("expected CastRefs extracted for %s, got empty", tc.skin)
		}
	}

	// Unsafe new media keys rejected
	unsafeNewMedia := []string{
		`{"cardPhotoUrl":"javascript:alert(1)"}`,
		`{"secondAvatarUrl":"data:image/svg+xml;base64,PHN2Zz4="}`,
		`{"matchAvatarUrl":"file:///etc/passwd"}`,
		`{"messages":[{"senderId":"c1","storyReply":{"storyReplyImageUrl":"javascript:void(0)"}}]}`,
	}
	for _, p := range unsafeNewMedia {
		if _, err := ValidateAndNormalizePanel(context.Background(), PanelInput{
			Mode:    "dating",
			Skin:    "bumble_swipe",
			DocJSON: json.RawMessage(p),
		}, nil); err == nil {
			t.Fatalf("expected unsafe media payload rejected: %s", p)
		}
	}

	// Array caps: >8 searchResults and >6 feedPosts rejected
	var sr9 []string
	for i := 0; i < 9; i++ {
		sr9 = append(sr9, `{"id":"s","title":"T"}`)
	}
	if _, err := ValidateAndNormalizePanel(context.Background(), PanelInput{
		Mode:    "search",
		Skin:    "google_search",
		DocJSON: json.RawMessage(`{"searchResults":[` + strings.Join(sr9, ",") + `]}`),
	}, nil); err == nil {
		t.Fatal("expected >8 searchResults to fail validation")
	}

	var fp7 []string
	for i := 0; i < 7; i++ {
		fp7 = append(fp7, `{"id":"f","text":"hi"}`)
	}
	if _, err := ValidateAndNormalizePanel(context.Background(), PanelInput{
		Mode:    "post",
		Skin:    "x_home",
		DocJSON: json.RawMessage(`{"feedPosts":[` + strings.Join(fp7, ",") + `]}`),
	}, nil); err == nil {
		t.Fatal("expected >6 feedPosts to fail validation")
	}

	// Invalid emojiStyle rejected
	if _, err := ValidateAndNormalizePanel(context.Background(), PanelInput{
		Mode:    "chat",
		Skin:    "whatsapp",
		DocJSON: json.RawMessage(`{"emojiStyle":"weird"}`),
	}, nil); err == nil {
		t.Fatal("expected invalid emojiStyle to be rejected")
	}

	// Banned forgery skins still strictly rejected
	for _, banned := range BannedSkins {
		if _, err := ValidateAndNormalizePanel(context.Background(), PanelInput{
			Mode:    "image",
			Skin:    banned,
			DocJSON: json.RawMessage(`{}`),
		}, nil); err == nil {
			t.Fatalf("expected banned skin %q still rejected", banned)
		}
	}
}
