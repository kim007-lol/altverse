package reader

import (
	"bytes"
	"github.com/gin-gonic/gin"
	"image"
	"image/color"
	"image/png"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"testing"
)

func TestUploadTopUpProofOnlyAttachesToOwnPendingOrder(t *testing.T) {
	for _, tc := range []struct {
		name, status string
		zero         bool
		want         int
	}{
		{"pending", "pending", false, http.StatusOK},
		{"status changes during upload", "pending", true, http.StatusConflict},
		{"already rejected", "failed", false, http.StatusConflict},
	} {
		t.Run(tc.name, func(t *testing.T) {
			gin.SetMode(gin.TestMode)
			h, state := proofWorkflowFixture(t)
			state.order.Status = tc.status
			state.zeroAttach = tc.zero
			var body bytes.Buffer
			form := multipart.NewWriter(&body)
			file, err := form.CreateFormFile("file", "proof.png")
			if err != nil {
				t.Fatal(err)
			}
			img := image.NewNRGBA(image.Rect(0, 0, 1, 1))
			img.Set(0, 0, color.White)
			if err := png.Encode(file, img); err != nil {
				t.Fatal(err)
			}
			if err := form.Close(); err != nil {
				t.Fatal(err)
			}
			w := httptest.NewRecorder()
			c, _ := gin.CreateTestContext(w)
			c.Params = gin.Params{{Key: "order_id", Value: "COIN-17"}}
			c.Set("user_id", uint(7))
			c.Request = httptest.NewRequest(http.MethodPost, "/topup/COIN-17/proof", &body)
			c.Request.Header.Set("Content-Type", form.FormDataContentType())
			h.UploadTopUpProof(c)
			if w.Code != tc.want {
				t.Fatalf("status=%d want=%d body=%s", w.Code, tc.want, w.Body.String())
			}
			if tc.want == http.StatusConflict && len(state.objects) != 0 {
				t.Fatalf("failed upload left an untracked object: %v", state.objects)
			}
		})
	}
}
