package reader

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"aureader/backend/models"
	"aureader/backend/pkg/l10n"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
)

func TestProfileBannerEligibilityAndLocalization(t *testing.T) {
	gin.SetMode(gin.TestMode)
	future := time.Now().Add(24 * time.Hour)

	repo := &fakeProfileLangUserRepo{
		users: map[uint64]*models.User{
			10: {ID: 10, Name: "Lv2 Reader", Email: "r2@test", Role: models.RoleReader, Level: 2, ExpPoints: 120, AuthorTier: "bronze"},
			11: {ID: 11, Name: "Lv6 Reader", Email: "r6@test", Role: models.RoleReader, Level: 6, ExpPoints: 1500, AuthorTier: "bronze"},
			12: {ID: 12, Name: "Bronze Pro", Email: "bp@test", Role: models.RoleAuthor, Level: 1, ExpPoints: 0, AuthorTier: "bronze", AuthorProUntil: &future},
		},
	}
	svc := services.NewUserService(repo)
	ctrl := NewProfileController(svc, nil, nil)

	// Reader Lv 2 profile reports locked reader banner
	w := httptest.NewRecorder()
	c, _ := gin.CreateTestContext(w)
	c.Request = httptest.NewRequest(http.MethodGet, "/api/v1/user/profile", nil)
	c.Set("user_id", uint(10))
	ctrl.GetProfile(c)
	if w.Code != http.StatusOK {
		t.Fatalf("status = %d, want 200", w.Code)
	}
	var resp10 struct {
		Data models.User `json:"data"`
	}
	_ = json.Unmarshal(w.Body.Bytes(), &resp10)
	if resp10.Data.CanCustomizeBanner || resp10.Data.CanCustomizeReaderBanner || resp10.Data.ReaderBannerMinLevel != 5 {
		t.Fatalf("expected locked banner meta for Lv2 reader, got %+v", resp10.Data)
	}

	// Reader Lv 6 profile reports unlocked reader banner
	w2 := httptest.NewRecorder()
	c2, _ := gin.CreateTestContext(w2)
	c2.Request = httptest.NewRequest(http.MethodGet, "/api/v1/user/profile", nil)
	c2.Set("user_id", uint(11))
	ctrl.GetProfile(c2)
	var resp11 struct {
		Data models.User `json:"data"`
	}
	_ = json.Unmarshal(w2.Body.Bytes(), &resp11)
	if !resp11.Data.CanCustomizeBanner || !resp11.Data.CanCustomizeReaderBanner {
		t.Fatalf("expected unlocked banner meta for Lv6 reader, got %+v", resp11.Data)
	}

	// Bronze Author WITH Author Pro reports unlocked author banner
	w3 := httptest.NewRecorder()
	c3, _ := gin.CreateTestContext(w3)
	c3.Request = httptest.NewRequest(http.MethodGet, "/api/v1/user/profile", nil)
	c3.Set("user_id", uint(12))
	ctrl.GetProfile(c3)
	var resp12 struct {
		Data models.User `json:"data"`
	}
	_ = json.Unmarshal(w3.Body.Bytes(), &resp12)
	if !resp12.Data.IsAuthorProActive || !resp12.Data.CanCustomizeAuthorBanner || !resp12.Data.CanCustomizeBanner {
		t.Fatalf("expected unlocked author banner for Bronze Pro, got %+v", resp12.Data)
	}

	// DeleteBanner succeeds with 200 JSON envelope for Reader role
	wDel := httptest.NewRecorder()
	cDel, _ := gin.CreateTestContext(wDel)
	cDel.Request = httptest.NewRequest(http.MethodDelete, "/api/v1/user/profile/banner?profile_role=reader", nil)
	cDel.Set("user_id", uint(11))
	ctrl.DeleteBanner(cDel)
	if wDel.Code != http.StatusOK {
		t.Fatalf("DeleteBanner status = %d, want 200: %s", wDel.Code, wDel.Body.String())
	}

	// Check bilingual EN translations for banner lock errors
	enReader := l10n.TranslateMessage("en", "Banner profil Reader terbuka mulai Level 5. Kumpulkan XP dengan membaca dan menyelesaikan misi.")
	if enReader != "Reader profile banner unlocks at Level 5. Earn XP by reading and completing missions." {
		t.Fatalf("unexpected EN reader lock translation: %q", enReader)
	}
	enAuthor := l10n.TranslateMessage("en", "Banner profil Author tersedia mulai tier Silver atau dengan langganan Author Pro.")
	if enAuthor != "Author profile banner unlocks at Silver tier or with an active Author Pro subscription." {
		t.Fatalf("unexpected EN author lock translation: %q", enAuthor)
	}
}
