package author

import (
	"aureader/backend/errorhandler"
	"encoding/json"
	"net/http/httptest"
	"testing"

	"github.com/gin-gonic/gin"
)

func TestAIReplyPreservesOwnershipAndSessionErrorMeaning(t *testing.T) {
	gin.SetMode(gin.TestMode)
	for _, tc := range []struct {
		status int
		code   string
	}{{401, "unauthorized"}, {403, "forbidden"}, {404, "not_found"}, {409, "revision_conflict"}, {503, "provider_unavailable"}} {
		w := httptest.NewRecorder()
		c, _ := gin.CreateTestContext(w)
		aiReply(c, nil, &errorhandler.AppError{Code: tc.status, Message: "Pesan aman"}, 200)
		var body struct {
			Data struct {
				Code string `json:"code"`
			} `json:"data"`
		}
		if err := json.Unmarshal(w.Body.Bytes(), &body); err != nil || w.Code != tc.status || body.Data.Code != tc.code {
			t.Fatalf("status %d mislabeled: %s", tc.status, w.Body.String())
		}
	}
}
