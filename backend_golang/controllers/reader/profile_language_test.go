package reader

import (
	"bytes"
	"encoding/json"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"testing"

	"aureader/backend/models"
	"aureader/backend/repositories"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

type fakeProfileLangUserRepo struct {
	repositories.UserRepository
	users map[uint64]*models.User
}

func newFakeProfileLangUserRepo(u *models.User) *fakeProfileLangUserRepo {
	return &fakeProfileLangUserRepo{
		users: map[uint64]*models.User{u.ID: u},
	}
}

func (r *fakeProfileLangUserRepo) FindByID(id uint64) (*models.User, error) {
	u, ok := r.users[id]
	if !ok {
		return nil, gorm.ErrRecordNotFound
	}
	copyUser := *u
	return &copyUser, nil
}

func (r *fakeProfileLangUserRepo) UpdateColumns(userID uint64, values map[string]any) error {
	u, ok := r.users[userID]
	if !ok {
		return gorm.ErrRecordNotFound
	}
	if v, ok := values["language_preference"].(string); ok {
		u.LanguagePreference = v
	}
	if v, ok := values["theme_preference"].(string); ok {
		u.ThemePreference = v
	}
	if v, ok := values["name"].(string); ok {
		u.Name = v
	}
	return nil
}

func TestProfileLanguagePreferenceDefaultIsEnglish(t *testing.T) {
	gin.SetMode(gin.TestMode)
	repo := newFakeProfileLangUserRepo(&models.User{
		ID:              7,
		Name:            "Reader One",
		Email:           "reader1@example.test",
		Role:            models.RoleReader,
		ThemePreference: "light",
	})
	svc := services.NewUserService(repo)
	ctrl := NewProfileController(svc, nil, nil)

	w := httptest.NewRecorder()
	c, _ := gin.CreateTestContext(w)
	c.Request = httptest.NewRequest(http.MethodGet, "/api/v1/user/profile", nil)
	c.Set("user_id", uint(7))

	ctrl.GetProfile(c)

	if w.Code != http.StatusOK {
		t.Fatalf("GetProfile status = %d, want 200: %s", w.Code, w.Body.String())
	}

	var resp struct {
		Success bool        `json:"success"`
		Data    models.User `json:"data"`
	}
	if err := json.Unmarshal(w.Body.Bytes(), &resp); err != nil {
		t.Fatalf("unmarshal response: %v", err)
	}
	if resp.Data.LanguagePreference != "en" {
		t.Fatalf("default language_preference = %q, want %q", resp.Data.LanguagePreference, "en")
	}
}

func TestUpdateProfileLanguagePreferenceJSON(t *testing.T) {
	gin.SetMode(gin.TestMode)
	repo := newFakeProfileLangUserRepo(&models.User{
		ID:                 7,
		Name:               "Reader One",
		Email:              "reader1@example.test",
		Role:               models.RoleReader,
		ThemePreference:    "light",
		LanguagePreference: "en",
	})
	svc := services.NewUserService(repo)
	ctrl := NewProfileController(svc, nil, nil)

	for _, lang := range []string{"id", "en"} {
		body, _ := json.Marshal(map[string]string{"language_preference": lang})
		w := httptest.NewRecorder()
		c, _ := gin.CreateTestContext(w)
		c.Request = httptest.NewRequest(http.MethodPut, "/api/v1/auth/profile", bytes.NewReader(body))
		c.Request.Header.Set("Content-Type", "application/json")
		c.Set("user_id", uint(7))

		ctrl.UpdateProfile(c)

		if w.Code != http.StatusOK {
			t.Fatalf("UpdateProfile(%q) status = %d, want 200: %s", lang, w.Code, w.Body.String())
		}
		var resp struct {
			Success bool        `json:"success"`
			Data    models.User `json:"data"`
		}
		if err := json.Unmarshal(w.Body.Bytes(), &resp); err != nil {
			t.Fatalf("unmarshal response: %v", err)
		}
		if resp.Data.LanguagePreference != lang {
			t.Fatalf("response language_preference = %q, want %q", resp.Data.LanguagePreference, lang)
		}
		if repo.users[7].LanguagePreference != lang {
			t.Fatalf("stored language_preference = %q, want %q", repo.users[7].LanguagePreference, lang)
		}
	}

	// Reject unsupported language code with 422
	badBody, _ := json.Marshal(map[string]string{"language_preference": "fr"})
	w := httptest.NewRecorder()
	c, _ := gin.CreateTestContext(w)
	c.Request = httptest.NewRequest(http.MethodPut, "/api/v1/auth/profile", bytes.NewReader(badBody))
	c.Request.Header.Set("Content-Type", "application/json")
	c.Set("user_id", uint(7))

	ctrl.UpdateProfile(c)

	if w.Code != http.StatusUnprocessableEntity {
		t.Fatalf("UpdateProfile('fr') status = %d, want 422: %s", w.Code, w.Body.String())
	}
}

func TestUpdateProfileLanguagePreferenceMultipart(t *testing.T) {
	gin.SetMode(gin.TestMode)
	repo := newFakeProfileLangUserRepo(&models.User{
		ID:                 7,
		Name:               "Reader One",
		Email:              "reader1@example.test",
		Role:               models.RoleReader,
		ThemePreference:    "light",
		LanguagePreference: "en",
	})
	svc := services.NewUserService(repo)
	ctrl := NewProfileController(svc, nil, nil)

	sendMultipart := func(lang string) *httptest.ResponseRecorder {
		var buf bytes.Buffer
		mw := multipart.NewWriter(&buf)
		if err := mw.WriteField("language_preference", lang); err != nil {
			t.Fatalf("write multipart field: %v", err)
		}
		_ = mw.Close()

		w := httptest.NewRecorder()
		c, _ := gin.CreateTestContext(w)
		c.Request = httptest.NewRequest(http.MethodPost, "/api/v1/auth/profile", &buf)
		c.Request.Header.Set("Content-Type", mw.FormDataContentType())
		c.Set("user_id", uint(7))

		ctrl.UpdateProfile(c)
		return w
	}

	for _, lang := range []string{"id", "en"} {
		w := sendMultipart(lang)
		if w.Code != http.StatusOK {
			t.Fatalf("multipart UpdateProfile(%q) status = %d, want 200: %s", lang, w.Code, w.Body.String())
		}
		if repo.users[7].LanguagePreference != lang {
			t.Fatalf("multipart stored language_preference = %q, want %q", repo.users[7].LanguagePreference, lang)
		}
	}

	wBad := sendMultipart("fr")
	if wBad.Code != http.StatusUnprocessableEntity {
		t.Fatalf("multipart UpdateProfile('fr') status = %d, want 422: %s", wBad.Code, wBad.Body.String())
	}
}
