package shared

import (
	"bytes"
	"context"
	"encoding/json"
	"net/http/httptest"
	"os"
	"strings"
	"sync"
	"testing"
	"time"

	"aureader/backend/config"
	"aureader/backend/middleware"
	"aureader/backend/models"
	"aureader/backend/repositories"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
	"gorm.io/driver/postgres"
	"gorm.io/gorm"
	"gorm.io/gorm/logger"
)

// Opt-in, with DNS and database name pinned to an explicitly isolated fixture.
// Run against a fresh local copy of the Altverse migration schema.
func TestAccountLifecycleFixture(t *testing.T) {
	dsn := os.Getenv("ALTVERSE_PLAYAUTH_QC_DSN")
	if dsn == "" {
		t.Skip("set ALTVERSE_PLAYAUTH_QC_DSN to the isolated local fixture")
	}
	if dsn != "postgres://postgres:isolated-qc-fixture@127.0.0.1:55438/altverse_playauth_qc?sslmode=disable" {
		t.Fatal("refusing non-fixture PostgreSQL target")
	}
	db, err := gorm.Open(postgres.Open(dsn), &gorm.Config{Logger: logger.Default.LogMode(logger.Silent)})
	if err != nil {
		t.Fatal(err)
	}
	prev := config.App
	config.App = &config.Config{JWTSecret: "account-lifecycle-fixture", JWTAccessExpMinutes: 15, JWTRefreshExpDays: 1}
	middleware.SetUserStatusChecker(middleware.UserStatusFromDB(db))
	t.Cleanup(func() { config.App = prev; middleware.SetUserStatusChecker(nil) })
	repo := repositories.NewUserRepository(db)
	profiles := repositories.NewRoleProfileRepository(db)
	auth := services.NewAuthService(repo, services.WithSessionDB(db), services.WithRoleProfiles(profiles),
		services.WithSocialAccountStore(services.NewSocialAccountStore(db)))
	ctrl := NewAuthController(auth, repo, nil)
	router := gin.New()
	router.GET("/account", middleware.Auth(), ctrl.AccountDeletionStatus)
	router.DELETE("/account", middleware.Auth(), ctrl.DeleteAccount)
	router.POST("/logout-all", middleware.Auth(), ctrl.LogoutAll)
	router.GET("/private", middleware.Auth(), func(c *gin.Context) { c.Status(200) })
	router.GET("/optional", middleware.OptionalAuth(), func(c *gin.Context) {
		if middleware.GetUserID(c) != 0 {
			c.Status(200)
		} else {
			c.Status(204)
		}
	})
	request := func(method, path, token, body string, expected int) []byte {
		t.Helper()
		req := httptest.NewRequest(method, path, bytes.NewBufferString(body))
		req.Header.Set("Content-Type", "application/json")
		req.Header.Set("Authorization", "Bearer "+token)
		w := httptest.NewRecorder()
		router.ServeHTTP(w, req)
		if w.Code != expected {
			t.Fatalf("%s %s status=%d want=%d body=%s", method, path, w.Code, expected, w.Body.String())
		}
		return w.Body.Bytes()
	}
	input := services.RegisterInput{
		Name: "Play Auth QC", Email: "auth-lifecycle-" + time.Now().Format("20060102150405.000000000") + "@altverse.test",
		Password: "fixture-only-password", TosAccepted: true, AgeConfirmed: true,
	}
	user, pair, err := auth.Register(input)
	if err != nil {
		t.Fatal(err)
	}
	if user.TosAcceptedAt == nil || !user.AgeConfirmed {
		t.Fatal("consent missing")
	}
	request("GET", "/private", pair.AccessToken, "", 200)
	results := make(chan *services.TokenPair, 2)
	var wg sync.WaitGroup
	for range 2 {
		wg.Go(func() {
			rotated, rotateErr := auth.RefreshTokens(pair.RefreshToken)
			if rotateErr == nil {
				results <- rotated
			}
		})
	}
	wg.Wait()
	if len(results) != 1 {
		t.Fatalf("refresh token rotated %d times", len(results))
	}
	rotated := <-results
	request("POST", "/logout-all", rotated.AccessToken, "", 200)
	request("GET", "/private", pair.AccessToken, "", 401)
	request("GET", "/optional", rotated.AccessToken, "", 204)
	if _, err := auth.RefreshTokens(rotated.RefreshToken); err == nil {
		t.Fatal("revoked refresh token still active")
	}
	_, current, err := auth.Login(services.LoginInput{Email: input.Email, Password: input.Password})
	if err != nil {
		t.Fatal(err)
	}
	request("GET", "/private", current.AccessToken, "", 200)
	if err := db.Create(&models.DeviceToken{UserID: user.ID, Token: "fixture-t", Platform: "android", LastSeenAt: time.Now()}).Error; err != nil {
		t.Fatal(err)
	}
	if err := db.Create(&models.SocialAccount{UserID: user.ID, Provider: "google", ProviderUserID: input.Email, Email: input.Email}).Error; err != nil {
		t.Fatal(err)
	}
	if err := profiles.Upsert(user.ID, "author", map[string]any{"display_name": "private author name", "bio": "private bio"}); err != nil {
		t.Fatal(err)
	}
	request("DELETE", "/account", current.AccessToken, `{"confirmation":"HAPUS"}`, 400)
	request("DELETE", "/account", current.AccessToken, `{"password":"incorrect-password"}`, 400)
	body, _ := json.Marshal(map[string]string{"password": input.Password})
	request("DELETE", "/account", current.AccessToken, string(body), 200)
	request("GET", "/private", current.AccessToken, "", 401)
	if _, err := auth.RefreshTokens(current.RefreshToken); err == nil {
		t.Fatal("erased account refreshes")
	}
	deleted, err := repo.FindByID(user.ID)
	if err != nil || deleted.AccountErasedAt == nil || deleted.DeletedAt == nil || deleted.Password != "" ||
		strings.Contains(deleted.Email, input.Email) || deleted.TosAcceptedAt == nil {
		t.Fatalf("erasure did not preserve the expected anonymized row: %v", err)
	}
	for _, model := range []any{&models.RefreshToken{}, &models.DeviceToken{}, &models.SocialAccount{}} {
		var remaining int64
		if err := db.Model(model).Where("user_id = ?", user.ID).Count(&remaining).Error; err != nil || remaining != 0 {
			t.Fatalf("%T retained credential rows: %d %v", model, remaining, err)
		}
	}
	if err := profiles.Upsert(user.ID, "author", map[string]any{"display_name": "stale"}); err == nil {
		t.Fatal("in-flight profile changes can repopulate erased account")
	}
	if err := services.NewSocialAccountStore(db).Create(&models.SocialAccount{UserID: user.ID, Provider: "google", ProviderUserID: "stale"}); err == nil {
		t.Fatal("in-flight Google link can repopulate erased account")
	}
	if err := repositories.NewDeviceTokenRepository(db).Upsert(&models.DeviceToken{UserID: user.ID, Token: "stale", Platform: "android"}); err == nil {
		t.Fatal("in-flight device registration can repopulate erased account")
	}
	if _, err := auth.LoginWithGoogle(services.GoogleLoginInput{
		Signup: new(bool), Email: "new-" + input.Email, ProviderUserID: "new-" + input.Email,
	}); err == nil {
		t.Fatal("explicit Google login unexpectedly registered a new user")
	}
	signup := true
	googleInput := services.GoogleLoginInput{
		Signup: &signup, TosAccepted: true, AgeConfirmed: true,
		Email: "google-" + input.Email, ProviderUserID: "google-" + input.Email,
		VerifiedAt: time.Now().Unix(),
	}
	google, err := auth.LoginWithGoogle(googleInput)
	if err != nil {
		t.Fatal(err)
	}
	status := request("GET", "/account", google.Pair.AccessToken, "", 200)
	if !bytes.Contains(status, []byte(`"password_required":false`)) {
		t.Fatal("fresh Google-only account incorrectly requires password")
	}
	request("DELETE", "/account", google.Pair.AccessToken, `{"confirmation":"keep"}`, 400)
	request("DELETE", "/account", google.Pair.AccessToken, `{"confirmation":"HAPUS"}`, 200)
	if valid, err := middleware.UserStatusFromDB(db)(context.Background(), google.User.ID); err != nil || !valid.Deleted {
		t.Fatal("Google-only account remained active")
	}
}
