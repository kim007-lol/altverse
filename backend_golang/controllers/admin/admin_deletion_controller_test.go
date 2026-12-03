package admin

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/gin-gonic/gin"
)

func TestDeleteAdminEndpointsRejectInvalidInputsBeforeDatabase(t *testing.T) {
	gin.SetMode(gin.TestMode)

	uCtrl := NewUserController(nil)
	cCtrl := NewContentController(nil)

	cases := []struct {
		name   string
		path   string
		param  string
		body   string
		want   int
		invoke func(*gin.Context)
	}{
		{
			name:   "invalid user id",
			path:   "/admin/users/abc",
			param:  "abc",
			body:   `{"confirmation":"HAPUS"}`,
			want:   http.StatusBadRequest,
			invoke: uCtrl.DeleteUser,
		},
		{
			name:   "self delete user",
			path:   "/admin/users/10",
			param:  "10",
			body:   `{"confirmation":"HAPUS"}`,
			want:   http.StatusBadRequest,
			invoke: uCtrl.DeleteUser,
		},
		{
			name:   "missing confirmation user",
			path:   "/admin/users/5",
			param:  "5",
			body:   `{}`,
			want:   http.StatusUnprocessableEntity,
			invoke: uCtrl.DeleteUser,
		},
		{
			name:   "wrong confirmation user",
			path:   "/admin/users/5",
			param:  "5",
			body:   `{"confirmation":"YES"}`,
			want:   http.StatusBadRequest,
			invoke: uCtrl.DeleteUser,
		},
		{
			name:   "invalid series id",
			path:   "/admin/content/series/0",
			param:  "0",
			body:   `{"confirmation":"DELETE"}`,
			want:   http.StatusBadRequest,
			invoke: cCtrl.DeleteSeries,
		},
		{
			name:   "wrong confirmation series",
			path:   "/admin/content/series/4",
			param:  "4",
			body:   `{"confirmation":"NO"}`,
			want:   http.StatusBadRequest,
			invoke: cCtrl.DeleteSeries,
		},
		{
			name:   "invalid episode id",
			path:   "/admin/content/episodes/bad",
			param:  "bad",
			body:   `{"confirmation":"DELETE"}`,
			want:   http.StatusBadRequest,
			invoke: cCtrl.DeleteEpisode,
		},
		{
			name:   "wrong confirmation episode",
			path:   "/admin/content/episodes/9",
			param:  "9",
			body:   `{"confirmation":"KEEP"}`,
			want:   http.StatusBadRequest,
			invoke: cCtrl.DeleteEpisode,
		},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			w := httptest.NewRecorder()
			c, _ := gin.CreateTestContext(w)
			c.Set("user_id", uint(10))
			c.Params = gin.Params{{Key: "id", Value: tc.param}}
			c.Request = httptest.NewRequest(http.MethodDelete, tc.path, strings.NewReader(tc.body))
			c.Request.Header.Set("Content-Type", "application/json")
			tc.invoke(c)
			if w.Code != tc.want {
				t.Fatalf("%s status=%d want=%d body=%s", tc.name, w.Code, tc.want, w.Body.String())
			}
		})
	}
}
