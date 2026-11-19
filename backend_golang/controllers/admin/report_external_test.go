package admin

import (
	"encoding/json"
	"net/http/httptest"
	"reflect"
	"strings"
	"testing"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

func TestPrivilegedReportDetailIncludesExternalSourceForEpisodeOnly(t *testing.T) {
	db, _ := newDryRunDB(t)
	seen := false
	if err := db.Callback().Query().After("gorm:query").Register("test:external_report", func(tx *gorm.DB) {
		seen = true
		sql := tx.Statement.SQL.String()
		if !strings.Contains(sql, "reported_episode") || !strings.Contains(sql, "r.target_type = 'episode'") || !strings.Contains(sql, "external_url") {
			t.Errorf("source lookup must be limited to episode reports: %s", sql)
		}
		value := reflect.ValueOf(tx.Statement.Dest).Elem()
		value.FieldByName("ID").SetUint(1)
		value.FieldByName("TargetType").SetString("episode")
		source := "https://story.pages.dev/part"
		for key, val := range map[string]any{"ExternalURL": &source, "ModernSourceType": "external_link", "ExternalReviewStatus": "pending_review", "ExternalRevision": int64(3)} {
			field := value.FieldByName(key)
			if !field.IsValid() {
				t.Errorf("report detail missing %s", key)
				continue
			}
			field.Set(reflect.ValueOf(val))
		}
		tx.RowsAffected = 1
	}); err != nil {
		t.Fatal(err)
	}
	w := httptest.NewRecorder()
	c, _ := gin.CreateTestContext(w)
	c.Params = gin.Params{{Key: "id", Value: "1"}}
	c.Request = httptest.NewRequest("GET", "/admin/reports/1", nil)
	NewReportController(db).GetReportDetail(c)
	if w.Code != 200 || !seen {
		t.Fatalf("detail status=%d seen=%v body=%s", w.Code, seen, w.Body.String())
	}
	var out struct {
		Data struct {
			Report map[string]any `json:"report"`
		} `json:"data"`
	}
	if err := json.Unmarshal(w.Body.Bytes(), &out); err != nil {
		t.Fatal(err)
	}
	if out.Data.Report["external_url"] != "https://story.pages.dev/part" || out.Data.Report["external_domain"] != "story.pages.dev" {
		t.Fatalf("missing source evidence for manual review: %+v", out.Data.Report)
	}
}
