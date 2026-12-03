package author

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"reflect"
	"testing"

	"aureader/backend/pkg/modernau"
	"github.com/gin-gonic/gin"
)

// schemaResponse adalah bentuk kontrak yang dibaca kedua UI. Test ini mengunci
// bentuknya supaya Studio Flutter dan Studio web tidak tiba-tiba kehilangan
// field yang mereka andalkan.
type schemaResponse struct {
	FormatVersion    int               `json:"format_version"`
	SceneTypes       []string          `json:"scene_types"`
	AuthorSceneTypes []string          `json:"author_scene_types"`
	Apps             map[string]string `json:"apps"`
	Limits           struct {
		Free struct {
			MaxCheckpoints  int  `json:"max_checkpoints"`
			MaxScenes       int  `json:"max_scenes"`
			AllowsCallAudio bool `json:"allows_call_audio"`
			MaxChatApps     int  `json:"max_chat_apps"`
		} `json:"free"`
		Pro struct {
			MaxCheckpoints  *int `json:"max_checkpoints"`
			MaxScenes       *int `json:"max_scenes"`
			AllowsCallAudio bool `json:"allows_call_audio"`
			MaxChatApps     int  `json:"max_chat_apps"`
		} `json:"pro"`
	} `json:"limits"`
	DocumentLimits struct {
		MaxTitle      int `json:"max_title"`
		MaxSlug       int `json:"max_slug"`
		PasscodeMin   int `json:"passcode_min"`
		PasscodeMax   int `json:"passcode_max"`
		HomescreenMax int `json:"homescreen_max"`
		DockMax       int `json:"dock_max"`
	} `json:"document_limits"`
}

func fetchSchema(t *testing.T) schemaResponse {
	t.Helper()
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
	var body schemaResponse
	if err := json.Unmarshal(w.Body.Bytes(), &body); err != nil {
		t.Fatalf("invalid JSON: %v, body = %s", err, w.Body.String())
	}
	return body
}

func TestAuSchemaFormatVersion(t *testing.T) {
	if got := fetchSchema(t).FormatVersion; got != 2 {
		t.Fatalf("format_version = %d, want 2", got)
	}
}

func TestAuSchemaSceneTypesCoverPlayerTypes(t *testing.T) {
	body := fetchSchema(t)
	// Player lama merender chat, tweet, narasi, image. Player baru juga
	// call, ending, choice, photo. Semua harus ada di kontrak.
	want := []string{"chat", "tweet", "narasi", "image", "call", "ending", "choice", "photo"}
	have := map[string]bool{}
	for _, s := range body.SceneTypes {
		have[s] = true
	}
	for _, w := range want {
		if !have[w] {
			t.Fatalf("scene type %q missing from contract: %v", w, body.SceneTypes)
		}
	}
}

func TestAuSchemaAuthorSceneTypesMatchCanonicalPalette(t *testing.T) {
	body := fetchSchema(t)
	if !reflect.DeepEqual(body.AuthorSceneTypes, modernau.AuthorSceneTypes) {
		t.Fatalf("author_scene_types = %v, want %v", body.AuthorSceneTypes, modernau.AuthorSceneTypes)
	}
	for _, sceneType := range body.AuthorSceneTypes {
		if !modernau.IsKnownSceneType(sceneType) {
			t.Errorf("author palette scene %q is rejected by validator", sceneType)
		}
	}
}

func TestAuSchemaAppsCatalog(t *testing.T) {
	body := fetchSchema(t)
	if len(body.Apps) != 26 {
		t.Fatalf("expected 26 apps, got %d", len(body.Apps))
	}
	if body.Apps["chat"] == "" || body.Apps["instagram"] == "" {
		t.Fatalf("expected display names for chat and instagram, got %v", body.Apps)
	}
}

func TestAuSchemaFreeLimits(t *testing.T) {
	body := fetchSchema(t)
	if body.Limits.Free.MaxCheckpoints != 3 {
		t.Fatalf("free max_checkpoints = %d, want 3", body.Limits.Free.MaxCheckpoints)
	}
	if body.Limits.Free.MaxScenes != 15 {
		t.Fatalf("free max_scenes = %d, want 15", body.Limits.Free.MaxScenes)
	}
	if body.Limits.Free.AllowsCallAudio {
		t.Fatal("free must not allow custom call audio")
	}
}

// TestAuSchemaProLimitsAreUnbounded mengunci bahwa Pro dikirim sebagai null,
// bukan angka besar. UI memakai null untuk menampilkan "tanpa batas".
func TestAuSchemaProLimitsAreUnbounded(t *testing.T) {
	body := fetchSchema(t)
	if body.Limits.Pro.MaxCheckpoints != nil {
		t.Fatalf("pro max_checkpoints should be null, got %d", *body.Limits.Pro.MaxCheckpoints)
	}
	if body.Limits.Pro.MaxScenes != nil {
		t.Fatalf("pro max_scenes should be null, got %d", *body.Limits.Pro.MaxScenes)
	}
	if !body.Limits.Pro.AllowsCallAudio {
		t.Fatal("pro must allow custom call audio")
	}
}

func TestAuSchemaDocumentLimits(t *testing.T) {
	body := fetchSchema(t)
	cases := map[string]struct{ got, want int }{
		"max_title":      {body.DocumentLimits.MaxTitle, 120},
		"max_slug":       {body.DocumentLimits.MaxSlug, 63},
		"passcode_min":   {body.DocumentLimits.PasscodeMin, 4},
		"passcode_max":   {body.DocumentLimits.PasscodeMax, 8},
		"homescreen_max": {body.DocumentLimits.HomescreenMax, 12},
		"dock_max":       {body.DocumentLimits.DockMax, 4},
	}
	for name, c := range cases {
		if c.got != c.want {
			t.Fatalf("%s = %d, want %d", name, c.got, c.want)
		}
	}
}
