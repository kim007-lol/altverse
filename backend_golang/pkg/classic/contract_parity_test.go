package classic

import (
	"encoding/json"
	"os"
	"path/filepath"
	"reflect"
	"sort"
	"testing"
)

func loadContractJSON[T any](t *testing.T, name string) T {
	t.Helper()
	p := filepath.Join("..", "..", "..", "contracts", name)
	raw, err := os.ReadFile(p)
	if err != nil {
		t.Fatalf("read contract %s: %v", p, err)
	}
	var out T
	if err := json.Unmarshal(raw, &out); err != nil {
		t.Fatalf("parse contract %s: %v", name, err)
	}
	return out
}

func TestClassicSchemaContractParityWithGo(t *testing.T) {
	type contractSchema struct {
		FormatVersion      int                         `json:"format_version"`
		DefaultWatermark   string                      `json:"default_watermark"`
		DefaultAspectRatio string                      `json:"default_aspect_ratio"`
		Categories         []CategoryDefinition        `json:"categories"`
		PanelModes         []string                    `json:"panel_modes"`
		Skins              []SkinDefinition            `json:"skins"`
		SkinAliases        map[string]string           `json:"skin_aliases"`
		BannedSkins        []string                    `json:"banned_skins"`
		AspectRatios       map[string]AspectRatioSpec  `json:"aspect_ratios"`
		Limits             SchemaLimits                `json:"limits"`
	}

	c := loadContractJSON[contractSchema](t, "classic-panel-schema.json")
	if c.FormatVersion != CurrentFormatVersion {
		t.Fatalf("format_version = %d, want %d", c.FormatVersion, CurrentFormatVersion)
	}
	if c.DefaultWatermark != DefaultWatermark {
		t.Fatalf("default_watermark = %q, want %q", c.DefaultWatermark, DefaultWatermark)
	}
	if c.DefaultAspectRatio != DefaultAspectRatio {
		t.Fatalf("default_aspect_ratio = %q, want %q", c.DefaultAspectRatio, DefaultAspectRatio)
	}
	if !reflect.DeepEqual(c.Categories, Categories) {
		t.Fatalf("categories mismatch between contract and Go")
	}
	if !reflect.DeepEqual(c.PanelModes, PanelModes) {
		t.Fatalf("panel_modes mismatch between contract and Go")
	}
	if !reflect.DeepEqual(c.Skins, Skins) {
		t.Fatalf("skins mismatch between contract and Go")
	}
	if !reflect.DeepEqual(c.SkinAliases, SkinAliases) {
		t.Fatalf("skin_aliases mismatch between contract and Go")
	}
	sortA := append([]string(nil), c.BannedSkins...)
	sortB := append([]string(nil), BannedSkins...)
	sort.Strings(sortA)
	sort.Strings(sortB)
	if !reflect.DeepEqual(sortA, sortB) {
		t.Fatalf("banned_skins mismatch: contract=%v go=%v", sortA, sortB)
	}
	if !reflect.DeepEqual(c.AspectRatios, AspectRatios) {
		t.Fatalf("aspect_ratios mismatch between contract and Go")
	}
	if c.Limits != Limits {
		t.Fatalf("limits mismatch: contract=%+v go=%+v", c.Limits, Limits)
	}
}

func TestClassicTokensContractParityWithGo(t *testing.T) {
	c := loadContractJSON[DesignTokens](t, "classic-panel-tokens.json")
	if c.LogicalWidth != Tokens.LogicalWidth ||
		c.PixelRatio != Tokens.PixelRatio ||
		c.OutputWidth != Tokens.OutputWidth ||
		c.SafeInset != Tokens.SafeInset ||
		c.FontFamily != Tokens.FontFamily ||
		c.StatusBar != Tokens.StatusBar ||
		c.BubbleRadius != Tokens.BubbleRadius ||
		!reflect.DeepEqual(c.Typography, Tokens.Typography) ||
		!reflect.DeepEqual(c.Palette, Tokens.Palette) {
		t.Fatalf("tokens contract mismatch with Go Tokens")
	}
}

