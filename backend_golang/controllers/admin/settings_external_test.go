package admin

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"reflect"
	"strings"
	"testing"

	"aureader/backend/models"
	"aureader/backend/pkg/platformsettings"
	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

func TestUpdateSettingsPersistsExternalPolicyAndPreservesOtherFields(t *testing.T) {
	gin.SetMode(gin.TestMode)
	for _, tc := range []struct {
		name string
		body string
		want func(*platformsettings.Settings)
	}{
		{
			name: "update every external policy field",
			body: `{"external_trusted_domains":[" Stories.Example. ","stories.example"],"external_blocked_domains":["blocked.example"],"external_shortener_domains":["short.example"],"external_allow_custom_domains":false}`,
			want: func(s *platformsettings.Settings) {
				s.ExternalTrustedDomains = []string{"stories.example"}
				s.ExternalBlockedDomains = []string{"blocked.example"}
				s.ExternalShortenerDomains = []string{"short.example"}
				s.ExternalAllowCustomDomains = false
			},
		},
		{
			name: "clear lists and explicitly reenable custom domains",
			body: `{"external_trusted_domains":[],"external_blocked_domains":[],"external_shortener_domains":[],"external_allow_custom_domains":true}`,
			want: func(s *platformsettings.Settings) {
				s.ExternalTrustedDomains = []string{}
				s.ExternalBlockedDomains = []string{}
				s.ExternalShortenerDomains = []string{}
				s.ExternalAllowCustomDomains = true
			},
		},
		{
			name: "partial policy update retains omitted policy fields",
			body: `{"external_blocked_domains":["blocked.example"],"unknown_admin_setting":"ignored"}`,
			want: func(s *platformsettings.Settings) {
				s.ExternalBlockedDomains = []string{"blocked.example"}
			},
		},
	} {
		t.Run(tc.name, func(t *testing.T) {
			db, _ := newDryRunDB(t)
			t.Cleanup(func() { platformsettings.Init(nil) })
			original := platformsettings.Defaults()
			original.PlatformFeePercent = 17.5
			original.MinWithdrawalIDR = 92500
			original.MaxAudioMB = 24
			compress := false
			original.MediaCompress = &compress
			original.CoinPackages[0].Name = "Existing coin package"
			original.AuthorProPackages[0].PriceIDR = 39000
			original.ExternalTrustedDomains = []string{"existing.example"}
			original.ExternalBlockedDomains = []string{"old-block.example"}
			original.ExternalShortenerDomains = []string{"old-short.example"}
			original.ExternalAllowCustomDomains = false
			raw, err := json.Marshal(original)
			if err != nil {
				t.Fatal(err)
			}
			if err := db.Callback().Query().After("gorm:query").Register("test:existing_settings", func(tx *gorm.DB) {
				if row, ok := tx.Statement.Dest.(*models.Setting); ok {
					row.Value = raw
					tx.RowsAffected = 1
				}
			}); err != nil {
				t.Fatal(err)
			}
			var stored platformsettings.Settings
			if err := db.Callback().Raw().After("gorm:raw").Register("test:saved_settings", func(tx *gorm.DB) {
				if !strings.Contains(tx.Statement.SQL.String(), "INSERT INTO sys_settings") {
					return
				}
				if len(tx.Statement.Vars) != 3 {
					t.Fatalf("unexpected settings arguments: %v", tx.Statement.Vars)
				}
				value, ok := tx.Statement.Vars[1].(string)
				if !ok {
					t.Fatal("settings must be persisted as JSON")
				}
				if err := json.Unmarshal([]byte(value), &stored); err != nil {
					t.Fatal(err)
				}
			}); err != nil {
				t.Fatal(err)
			}
			w := httptest.NewRecorder()
			c, _ := gin.CreateTestContext(w)
			c.Request = httptest.NewRequest(http.MethodPut, "/admin/settings", strings.NewReader(`{"settings":`+tc.body+`}`))
			c.Request.Header.Set("Content-Type", "application/json")
			NewSettingsController(db).UpdateSettings(c)
			if w.Code != http.StatusOK {
				t.Fatalf("got %d: %s", w.Code, w.Body.String())
			}
			want := original
			tc.want(&want)
			if !reflect.DeepEqual(stored, want) {
				t.Fatalf("stored settings mismatch\ngot: %#v\nwant: %#v", stored, want)
			}
			var response struct {
				Data platformsettings.Settings `json:"data"`
			}
			if err := json.Unmarshal(w.Body.Bytes(), &response); err != nil {
				t.Fatal(err)
			}
			if !reflect.DeepEqual(response.Data, want) {
				t.Fatal("response must match the persisted settings")
			}
		})
	}
}
