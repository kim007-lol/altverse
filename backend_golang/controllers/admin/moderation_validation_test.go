package admin

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/gin-gonic/gin"
)

func TestModerationRejectsInvalidDeadlineAndSelfBanBeforeDatabase(t *testing.T) {
	gin.SetMode(gin.TestMode)
	for _, tc := range []struct {
		id, body string
		status   int
	}{
		{"2", `{"status":"suspended"}`, 400}, {"2", `{"status":"suspended","banned_until":"2020-01-01T00:00:00Z"}`, 400},
		{"2", `{"status":"active","banned_until":"2030-01-01T00:00:00Z"}`, 400}, {"2", `{"status":"banned","banned_until":"2030-01-01T00:00:00Z"}`, 400},
		{"10", `{"status":"banned"}`, 400}, {"invalid", `{"status":"banned"}`, 400},
	} {
		t.Run(tc.id+tc.body, func(t *testing.T) {
			r := gin.New()
			r.Use(func(c *gin.Context) { c.Set("user_id", uint(10)) })
			r.POST("/users/:id/status", NewUserController(nil).UpdateUserStatus)
			w := httptest.NewRecorder()
			request := httptest.NewRequest(http.MethodPost, "/users/"+tc.id+"/status", strings.NewReader(tc.body))
			request.Header.Set("Content-Type", "application/json")
			r.ServeHTTP(w, request)
			if w.Code != tc.status {
				t.Fatalf("status=%d want=%d", w.Code, tc.status)
			}
		})
	}
}

func TestDismissedReportCannotRunBanOrTakedown(t *testing.T) {
	gin.SetMode(gin.TestMode)
	for _, action := range []string{"ban_user", "delete_target"} {
		t.Run(action, func(t *testing.T) {
			r := gin.New()
			r.POST("/reports/:id/resolve", NewReportController(nil).ResolveReport)
			w := httptest.NewRecorder()
			request := httptest.NewRequest(http.MethodPost, "/reports/1/resolve", strings.NewReader(`{"status":"dismissed","action":"`+action+`"}`))
			request.Header.Set("Content-Type", "application/json")
			r.ServeHTTP(w, request)
			if w.Code != 400 {
				t.Fatalf("dismissed action reached the database: status %d", w.Code)
			}
		})
	}
}
