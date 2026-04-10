package reader

import (
	"bytes"
	"encoding/json"
	"image"
	"image/color"
	"image/png"
	"io"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"strconv"
	"strings"
	"sync"
	"testing"
	"time"

	"aureader/backend/middleware"
	"aureader/backend/models"
	"aureader/backend/pkg/r2"
	"aureader/backend/repositories"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

type e2eBannerUserRepo struct {
	repositories.UserRepository
	mu    sync.Mutex
	users map[uint64]*models.User
}

func (r *e2eBannerUserRepo) FindByID(id uint64) (*models.User, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	u, ok := r.users[id]
	if !ok {
		return nil, gorm.ErrRecordNotFound
	}
	cp := *u
	return &cp, nil
}

func (r *e2eBannerUserRepo) UpdateColumns(userID uint64, values map[string]any) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	u, ok := r.users[userID]
	if !ok {
		return gorm.ErrRecordNotFound
	}
	if v, ok := values["banner_url"]; ok {
		switch tv := v.(type) {
		case nil:
			u.BannerURL = nil
		case *string:
			if tv == nil {
				u.BannerURL = nil
			} else {
				s := *tv
				u.BannerURL = &s
			}
		case string:
			s := tv
			u.BannerURL = &s
		}
	}
	return nil
}

type e2eBannerRoleRepo struct {
	mu   sync.Mutex
	rows map[uint64]map[string]*models.UserRoleProfile
}

func newE2EBannerRoleRepo() *e2eBannerRoleRepo {
	return &e2eBannerRoleRepo{rows: map[uint64]map[string]*models.UserRoleProfile{}}
}

func (r *e2eBannerRoleRepo) Find(userID uint64, role string) (*models.UserRoleProfile, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	if byRole, ok := r.rows[userID]; ok {
		if p, ok := byRole[role]; ok {
			cp := *p
			return &cp, nil
		}
	}
	return nil, nil
}

func (r *e2eBannerRoleRepo) FindAll(userID uint64) ([]models.UserRoleProfile, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	var out []models.UserRoleProfile
	for _, p := range r.rows[userID] {
		out = append(out, *p)
	}
	return out, nil
}

func (r *e2eBannerRoleRepo) Upsert(userID uint64, role string, values map[string]any) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	if r.rows[userID] == nil {
		r.rows[userID] = map[string]*models.UserRoleProfile{}
	}
	p := r.rows[userID][role]
	if p == nil {
		p = &models.UserRoleProfile{UserID: userID, Role: role}
		r.rows[userID][role] = p
	}
	if v, ok := values["banner_url"]; ok {
		switch tv := v.(type) {
		case nil:
			p.BannerURL = nil
		case *string:
			if tv == nil {
				p.BannerURL = nil
			} else {
				s := *tv
				p.BannerURL = &s
			}
		case string:
			s := tv
			p.BannerURL = &s
		}
	}
	return nil
}

func (r *e2eBannerRoleRepo) HasAuthorProfile(userID uint64) (bool, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	_, ok := r.rows[userID][models.RoleAuthor]
	return ok, nil
}

func makeSamplePNG(t *testing.T, c color.RGBA) []byte {
	t.Helper()
	img := image.NewRGBA(image.Rect(0, 0, 32, 16))
	for y := 0; y < 16; y++ {
		for x := 0; x < 32; x++ {
			img.Set(x, y, c)
		}
	}
	var buf bytes.Buffer
	if err := png.Encode(&buf, img); err != nil {
		t.Fatalf("encode png: %v", err)
	}
	return buf.Bytes()
}

func TestProfileBannerEndToEndHTTPWorkflow(t *testing.T) {
	gin.SetMode(gin.TestMode)

	var (
		mu       sync.Mutex
		putCount int
		objects  = map[string][]byte{}
	)
	s3Server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, req *http.Request) {
		key := strings.TrimPrefix(req.URL.Path, "/test/")
		mu.Lock()
		defer mu.Unlock()
		switch req.Method {
		case http.MethodPut:
			body, _ := io.ReadAll(req.Body)
			objects[key] = body
			putCount++
			w.Header().Set("ETag", "\"e2e-etag\"")
			w.WriteHeader(http.StatusOK)
		case http.MethodHead:
			if data, ok := objects[key]; ok {
				w.Header().Set("Content-Length", strconv.Itoa(len(data)))
				w.Header().Set("Content-Type", "image/webp")
				w.WriteHeader(http.StatusOK)
			} else {
				w.WriteHeader(http.StatusNotFound)
			}
		default:
			w.WriteHeader(http.StatusOK)
		}
	}))
	t.Cleanup(s3Server.Close)

	storage, err := r2.New(r2.Config{
		Endpoint:  s3Server.URL,
		AccessKey: "local",
		SecretKey: "local",
		Bucket:    "test",
		PublicURL: "https://cdn.example.test",
	})
	if err != nil {
		t.Fatalf("r2.New: %v", err)
	}

	future := time.Now().Add(72 * time.Hour)
	past := time.Now().Add(-24 * time.Hour)
	pen := "Creator Dual"
	oldBanner := "https://cdn.example.test/banners/old.webp"

	userRepo := &e2eBannerUserRepo{
		users: map[uint64]*models.User{
			101: {ID: 101, Name: "New Reader", Email: "u101@test", Role: models.RoleReader, Level: 2, ExpPoints: 150, AuthorTier: "bronze"},
			102: {ID: 102, Name: "Dual Pro", PenName: &pen, Email: "u102@test", Role: models.RoleAuthor, Level: 6, ExpPoints: 1600, AuthorTier: "bronze", AuthorProUntil: &future},
			103: {ID: 103, Name: "Bronze Free", PenName: &pen, Email: "u103@test", Role: models.RoleAuthor, Level: 1, ExpPoints: 10, AuthorTier: "bronze", AuthorProUntil: &past, BannerURL: &oldBanner},
			104: {ID: 104, Name: "Silver Author", PenName: &pen, Email: "u104@test", Role: models.RoleAuthor, Level: 1, ExpPoints: 0, AuthorTier: "silver"},
		},
	}
	roleRepo := newE2EBannerRoleRepo()
	_ = roleRepo.Upsert(102, models.RoleAuthor, map[string]any{})
	_ = roleRepo.Upsert(102, models.RoleReader, map[string]any{})
	_ = roleRepo.Upsert(103, models.RoleAuthor, map[string]any{"banner_url": oldBanner})
	_ = roleRepo.Upsert(104, models.RoleAuthor, map[string]any{})

	svc := services.NewUserService(userRepo, services.WithUserRoleProfiles(roleRepo))
	ctrl := NewProfileController(svc, storage, roleRepo)

	r := gin.New()
	r.Use(middleware.Locale())
	r.Use(func(c *gin.Context) {
		if idStr := c.GetHeader("X-Test-User-ID"); idStr != "" {
			if id, err := strconv.ParseUint(idStr, 10, 64); err == nil {
				c.Set("user_id", uint(id))
			}
		}
		c.Next()
	})
	v1 := r.Group("/api/v1")
	v1.GET("/user/profile", ctrl.GetProfile)
	v1.POST("/user/profile/banner", ctrl.UploadBanner)
	v1.DELETE("/user/profile/banner", ctrl.DeleteBanner)
	v1.POST("/author/banner", ctrl.UploadBanner)

	uploadBanner := func(userID uint64, path, profileRole, lang string, pngBytes []byte) *httptest.ResponseRecorder {
		var buf bytes.Buffer
		mw := multipart.NewWriter(&buf)
		if profileRole != "" {
			_ = mw.WriteField("profile_role", profileRole)
		}
		fw, err := mw.CreateFormFile("banner", "banner.png")
		if err != nil {
			t.Fatalf("create form file: %v", err)
		}
		_, _ = fw.Write(pngBytes)
		_ = mw.Close()

		req := httptest.NewRequest(http.MethodPost, path, &buf)
		req.Header.Set("Content-Type", mw.FormDataContentType())
		req.Header.Set("X-Test-User-ID", strconv.FormatUint(userID, 10))
		if lang != "" {
			req.Header.Set("Accept-Language", lang)
		}
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		return w
	}

	pngRed := makeSamplePNG(t, color.RGBA{R: 220, G: 60, B: 60, A: 255})
	pngBlue := makeSamplePNG(t, color.RGBA{R: 40, G: 110, B: 230, A: 255})
	pngGreen := makeSamplePNG(t, color.RGBA{R: 40, G: 190, B: 110, A: 255})

	// 1. Reader Lv 2 rejected with 403 in English and ZERO R2 writes (no orphan upload!)
	w1 := uploadBanner(101, "/api/v1/user/profile/banner", "reader", "en", pngRed)
	if w1.Code != http.StatusForbidden {
		t.Fatalf("Lv2 reader upload status = %d, want 403: %s", w1.Code, w1.Body.String())
	}
	if !strings.Contains(w1.Body.String(), "Reader profile banner unlocks at Level 5") {
		t.Fatalf("expected EN locked message, got: %s", w1.Body.String())
	}
	if putCount != 0 {
		t.Fatalf("expected 0 R2 PUTs on rejected 403, got %d", putCount)
	}

	// 2. Bronze Author without Pro rejected with 403 in Indonesian
	w2 := uploadBanner(103, "/api/v1/user/profile/banner", "author", "id", pngRed)
	if w2.Code != http.StatusForbidden {
		t.Fatalf("Bronze free author status = %d, want 403: %s", w2.Code, w2.Body.String())
	}
	if !strings.Contains(w2.Body.String(), "Banner profil Author tersedia mulai tier Silver atau dengan langganan Author Pro") {
		t.Fatalf("expected ID locked message, got: %s", w2.Body.String())
	}
	if putCount != 0 {
		t.Fatalf("expected 0 R2 PUTs on rejected author 403, got %d", putCount)
	}

	// 3. Dual-role user (Bronze + Author Pro + Reader Lv 6) uploads SEPARATE banners for Author & Reader
	w3 := uploadBanner(102, "/api/v1/user/profile/banner", "author", "en", pngRed)
	if w3.Code != http.StatusOK {
		t.Fatalf("Author Pro banner upload status = %d, want 200: %s", w3.Code, w3.Body.String())
	}
	var resAuthor struct {
		Data struct {
			BannerURL   string `json:"banner_url"`
			ProfileRole string `json:"profile_role"`
		} `json:"data"`
	}
	_ = json.Unmarshal(w3.Body.Bytes(), &resAuthor)
	if resAuthor.Data.ProfileRole != "author" || !strings.HasPrefix(resAuthor.Data.BannerURL, "https://cdn.example.test/banners/") {
		t.Fatalf("unexpected author upload response: %+v", resAuthor.Data)
	}

	w4 := uploadBanner(102, "/api/v1/user/profile/banner", "reader", "en", pngBlue)
	if w4.Code != http.StatusOK {
		t.Fatalf("Reader Lv6 banner upload status = %d, want 200: %s", w4.Code, w4.Body.String())
	}
	var resReader struct {
		Data struct {
			BannerURL   string `json:"banner_url"`
			ProfileRole string `json:"profile_role"`
		} `json:"data"`
	}
	_ = json.Unmarshal(w4.Body.Bytes(), &resReader)
	if resReader.Data.ProfileRole != "reader" || resReader.Data.BannerURL == resAuthor.Data.BannerURL {
		t.Fatalf("reader banner must be separate from author banner: reader=%+v author=%+v", resReader.Data, resAuthor.Data)
	}

	// Verify strict per-role isolation in roleRepo and active profile response
	authorRow, _ := roleRepo.Find(102, models.RoleAuthor)
	readerRow, _ := roleRepo.Find(102, models.RoleReader)
	if authorRow.BannerURL == nil || *authorRow.BannerURL != resAuthor.Data.BannerURL {
		t.Fatalf("author role row mutated: %+v", authorRow)
	}
	if readerRow.BannerURL == nil || *readerRow.BannerURL != resReader.Data.BannerURL {
		t.Fatalf("reader role row mismatch: %+v", readerRow)
	}

	// 4. Legacy /author/banner endpoint works for Silver Author without Pro
	w5 := uploadBanner(104, "/api/v1/author/banner", "", "en", pngGreen)
	if w5.Code != http.StatusOK {
		t.Fatalf("Silver legacy /author/banner status = %d, want 200: %s", w5.Code, w5.Body.String())
	}

	// 5. Locked expired-Pro Author can still DELETE old banner
	delReq := httptest.NewRequest(http.MethodDelete, "/api/v1/user/profile/banner?profile_role=author", nil)
	delReq.Header.Set("X-Test-User-ID", "103")
	wDel := httptest.NewRecorder()
	r.ServeHTTP(wDel, delReq)
	if wDel.Code != http.StatusOK {
		t.Fatalf("DELETE existing banner status = %d, want 200: %s", wDel.Code, wDel.Body.String())
	}
	row103, _ := roleRepo.Find(103, models.RoleAuthor)
	if row103.BannerURL != nil {
		t.Fatalf("expected nil banner after DELETE, got %v", *row103.BannerURL)
	}
}
