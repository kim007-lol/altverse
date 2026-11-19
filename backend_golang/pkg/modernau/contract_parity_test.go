package modernau

import (
	"encoding/json"
	"os"
	"path/filepath"
	"reflect"
	"sort"
	"testing"
)

// contractPath menunjuk berkas kontrak bersama di akar repo. Test ini adalah
// sisi Go dari uji paritas lintas-runtime: berkas yang sama juga dibaca oleh
// frontend/test/au_contract_parity_test.dart dan web_app/lib/au-contract.test.ts.
//
// Tujuannya satu: katalog tipe adegan, katalog aplikasi, versi format, dan
// batas dokumen tidak boleh menyimpang antara Go, Dart, dan TypeScript.
// Sebelumnya tidak ada satu pun uji yang membandingkan ketiganya, jadi
// penyimpangan hanya ketahuan saat runtime.
func contractPath(t *testing.T) string {
	t.Helper()
	// Test dijalankan dari direktori package, jadi naik empat level ke akar repo.
	p := filepath.Join("..", "..", "..", "contracts", "au-modern-contract.json")
	if _, err := os.Stat(p); err != nil {
		t.Fatalf("kontrak bersama tidak ditemukan di %s: %v", p, err)
	}
	return p
}

type sharedContract struct {
	Note             string            `json:"note"`
	FormatVersion    int               `json:"format_version"`
	SceneTypes       []string          `json:"scene_types"`
	AuthorSceneTypes []string          `json:"author_scene_types"`
	Apps             map[string]string `json:"apps"`
	DocumentLimits   map[string]int    `json:"document_limits"`
}

func TestContractAuthorSceneTypesMatchGo(t *testing.T) {
	c := loadContract(t)
	if !reflect.DeepEqual(c.AuthorSceneTypes, AuthorSceneTypes) {
		t.Fatalf("author_scene_types kontrak != AuthorSceneTypes\nkontrak: %v\nGo     : %v", c.AuthorSceneTypes, AuthorSceneTypes)
	}
	for _, sceneType := range AuthorSceneTypes {
		if !IsKnownSceneType(sceneType) {
			t.Errorf("author scene type %q is not accepted by the backend", sceneType)
		}
		if CanonicalSceneType(sceneType) != sceneType {
			t.Errorf("author scene type %q is a legacy alias, expected a canonical type", sceneType)
		}
	}
}

func loadContract(t *testing.T) sharedContract {
	t.Helper()
	raw, err := os.ReadFile(contractPath(t))
	if err != nil {
		t.Fatalf("baca kontrak: %v", err)
	}
	var c sharedContract
	if err := json.Unmarshal(raw, &c); err != nil {
		t.Fatalf("parse kontrak: %v", err)
	}
	return c
}

// TestContractSceneTypesMatchGo mengunci urutan dan isi SceneTypes ke kontrak
// bersama. Urutan dipakai UI untuk menyusun pilihan, jadi perubahan urutan
// juga harus disengaja.
func TestContractSceneTypesMatchGo(t *testing.T) {
	c := loadContract(t)
	if !reflect.DeepEqual(c.SceneTypes, SceneTypes) {
		t.Fatalf("scene_types kontrak != SceneTypes\nkontrak: %v\nGo     : %v", c.SceneTypes, SceneTypes)
	}
}

// TestContractAppsMatchGo memastikan katalog aplikasi Go sama persis dengan
// kontrak. Id yang hanya ada di salah satu sisi akan membuat Studio menawarkan
// ikon yang tidak bisa dibuka player.
func TestContractAppsMatchGo(t *testing.T) {
	c := loadContract(t)
	if !reflect.DeepEqual(c.Apps, KnownApps) {
		var onlyContract, onlyGo []string
		for k := range c.Apps {
			if _, ok := KnownApps[k]; !ok {
				onlyContract = append(onlyContract, k)
			}
		}
		for k := range KnownApps {
			if _, ok := c.Apps[k]; !ok {
				onlyGo = append(onlyGo, k)
			}
		}
		sort.Strings(onlyContract)
		sort.Strings(onlyGo)
		t.Fatalf("apps kontrak != KnownApps\nhanya di kontrak: %v\nhanya di Go     : %v", onlyContract, onlyGo)
	}
}

// TestContractFormatVersionMatchGo menjaga versi format tetap sinkron dengan
// normalizer.
func TestContractFormatVersionMatchGo(t *testing.T) {
	c := loadContract(t)
	if c.FormatVersion != CurrentFormatVersion {
		t.Fatalf("format_version kontrak = %d, Go = %d", c.FormatVersion, CurrentFormatVersion)
	}
}

// TestContractDocumentLimitsMatchController mengunci batas dokumen ke nilai yang
// disajikan AuSchemaController.Get. Angka-angka ini juga ada di UI Dart dan TS,
// jadi ketiganya harus berasal dari nilai yang sama.
func TestContractDocumentLimitsMatchController(t *testing.T) {
	c := loadContract(t)
	// Cerminan controllers/author/au_schema_controller.go document_limits.
	want := map[string]int{
		"max_title":      120,
		"max_city":       2000,
		"max_desc":       10000,
		"max_slug":       63,
		"max_device":     100,
		"max_page_title": 200,
		"passcode_min":   4,
		"passcode_max":   8,
		"homescreen_max": 12,
		"dock_max":       4,
	}
	for k, v := range want {
		if got := c.DocumentLimits[k]; got != v {
			t.Errorf("document_limits[%s] = %d, want %d", k, got, v)
		}
	}
}
