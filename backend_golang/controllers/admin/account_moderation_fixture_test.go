package admin

import (
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"strings"
	"testing"
	"time"

	"aureader/backend/models"
	"aureader/backend/pkg/accountstate"
	"github.com/gin-gonic/gin"
	"gorm.io/driver/postgres"
	"gorm.io/gorm"
	"gorm.io/gorm/logger"
)

func moderationControllerFixture(t *testing.T) (*gorm.DB, *gin.Engine) {
	t.Helper()
	dsn := os.Getenv("ALTVERSE_ROUTING_QC_DSN")
	if dsn == "" {
		t.Skip("requires isolated loopback PostgreSQL moderation fixture")
	}
	if dsn != "postgres://qc:local-qc-only@127.0.0.1:55442/altverse_qc?sslmode=disable" {
		t.Fatal("refusing non-fixture moderation database")
	}
	db, err := gorm.Open(postgres.New(postgres.Config{DSN: dsn, PreferSimpleProtocol: true}), &gorm.Config{Logger: logger.Default.LogMode(logger.Silent)})
	if err != nil {
		t.Fatal("isolated moderation database unavailable")
	}
	sqlDB, err := db.DB()
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = sqlDB.Close() })
	tx := db.Begin()
	if tx.Error != nil {
		t.Fatal(tx.Error)
	}
	t.Cleanup(func() { _ = tx.Rollback() })
	schema := fmt.Sprintf("qc_moderation_controller_%d", time.Now().UnixNano())
	for _, statement := range []string{
		"CREATE SCHEMA " + schema, "SET LOCAL search_path TO " + schema,
		`CREATE TABLE usr_users (id bigint PRIMARY KEY, role text NOT NULL, name text, email text, password text,
		 deleted_at timestamptz, account_erased_at timestamptz, banned_until timestamptz, token_valid_after timestamptz, updated_at timestamptz DEFAULT now())`,
		`CREATE TABLE usr_refresh_tokens (id bigserial PRIMARY KEY, user_id bigint NOT NULL REFERENCES usr_users, token_id text, expires_at timestamptz)`,
		`CREATE TABLE cnt_series (id bigint PRIMARY KEY, author_id bigint NOT NULL REFERENCES usr_users, title text, deleted_at timestamptz)`,
		`CREATE TABLE cnt_episodes (id bigint PRIMARY KEY, series_id bigint NOT NULL REFERENCES cnt_series, deleted_at timestamptz)`,
		`CREATE TABLE soc_reports (id bigint PRIMARY KEY, reporter_id bigint NOT NULL REFERENCES usr_users, target_type text NOT NULL,
		 target_id bigint NOT NULL, reason text NOT NULL, status text NOT NULL DEFAULT 'pending', created_at timestamptz DEFAULT now(), updated_at timestamptz DEFAULT now())`,
		`INSERT INTO usr_users (id,role,name,email,password) VALUES (1,'author','Owned author','owned@example.test','fixture'),
		 (2,'author','Other author','other@example.test','fixture'),(3,'reader','Erased','erased@example.test',''),
		 (9,'reader','Reporter','reporter@example.test','fixture'),(99,'admin','Fixture admin','admin@example.test','fixture')`,
		`UPDATE usr_users SET deleted_at=now()-interval '1 hour', account_erased_at=now()-interval '1 hour' WHERE id=3`,
		`INSERT INTO usr_refresh_tokens (user_id,token_id,expires_at) VALUES (1,'owned-session',now()+interval '1 day'),(2,'other-session',now()+interval '1 day')`,
		`INSERT INTO cnt_series (id,author_id,title) VALUES (11,1,'Owned report target'),(21,2,'Other owner target')`,
		`INSERT INTO cnt_episodes (id,series_id) VALUES (111,11),(211,21)`,
		`INSERT INTO soc_reports (id,reporter_id,target_type,target_id,reason) VALUES (1,9,'series',11,'Owned report'),(2,9,'series',21,'Other report')`,
	} {
		if err := tx.Exec(statement).Error; err != nil {
			t.Fatal("isolated moderation fixture setup failed: ", err)
		}
	}
	gin.SetMode(gin.TestMode)
	router := gin.New()
	// The test invokes local handlers, not an authentication bypass or live API.
	// Real Admin authorization is independently required by production routing.
	router.Use(func(c *gin.Context) { c.Set("user_id", uint(99)) })
	router.POST("/users/:id/status", NewUserController(tx).UpdateUserStatus)
	router.POST("/reports/:id/resolve", NewReportController(tx).ResolveReport)
	return tx, router
}

func moderationFixturePost(t *testing.T, router *gin.Engine, path, body string, expected int) {
	t.Helper()
	recorder := httptest.NewRecorder()
	request := httptest.NewRequest(http.MethodPost, path, strings.NewReader(body))
	request.Header.Set("Content-Type", "application/json")
	router.ServeHTTP(recorder, request)
	if recorder.Code != expected {
		t.Fatalf("fixture POST %s status=%d want=%d response=%s", path, recorder.Code, expected, recorder.Body.String())
	}
}

func moderationFixtureCount(t *testing.T, tx *gorm.DB, table, condition string, expected int64) {
	t.Helper()
	var count int64
	if err := tx.Table(table).Where(condition).Count(&count).Error; err != nil || count != expected {
		t.Fatalf("fixture %s count=%d want=%d error=%v", table, count, expected, err)
	}
}

func TestAccountModerationControllerPostgresTemporaryRestoreAndErasure(t *testing.T) {
	tx, router := moderationControllerFixture(t)
	until := time.Now().UTC().Add(time.Hour)
	moderationFixturePost(t, router, "/users/2/status", fmt.Sprintf(`{"status":"suspended","banned_until":%q}`, until.Format(time.RFC3339Nano)), 200)
	moderationFixtureCount(t, tx, "usr_users", "id=2 AND deleted_at IS NULL AND account_erased_at IS NULL AND banned_until > CURRENT_TIMESTAMP AND token_valid_after IS NOT NULL", 1)
	moderationFixtureCount(t, tx, "usr_users", "id=2 AND "+accountstate.ActiveSQL("usr_users"), 0)
	moderationFixtureCount(t, tx, "usr_refresh_tokens", "user_id=2", 0)
	moderationFixtureCount(t, tx, "cnt_series", "id=21 AND deleted_at IS NULL", 1)
	moderationFixtureCount(t, tx, "usr_users", "id=1 AND deleted_at IS NULL AND banned_until IS NULL AND token_valid_after IS NULL", 1)
	moderationFixtureCount(t, tx, "usr_refresh_tokens", "user_id=1", 1)
	var banned models.User
	if err := tx.Where("id=2").Take(&banned).Error; err != nil || !banned.IsRestricted(time.Now()) {
		t.Fatal("temporary suspension did not restrict the account")
	}
	moderationFixturePost(t, router, "/users/2/status", `{"status":"active"}`, 200)
	moderationFixtureCount(t, tx, "usr_users", "id=2 AND deleted_at IS NULL AND account_erased_at IS NULL AND banned_until IS NULL", 1)
	moderationFixtureCount(t, tx, "usr_users", "id=2 AND "+accountstate.ActiveSQL("usr_users"), 1)
	var restored models.User
	if err := tx.Where("id=2").Take(&restored).Error; err != nil || restored.IsRestricted(time.Now()) || restored.TokenValidAfter == nil || banned.TokenValidAfter == nil || !restored.TokenValidAfter.After(*banned.TokenValidAfter) {
		t.Fatal("restoration left restriction active or reused the old session epoch")
	}
	moderationFixturePost(t, router, "/users/3/status", `{"status":"active"}`, 404)
	moderationFixtureCount(t, tx, "usr_users", "id=3 AND deleted_at IS NOT NULL AND account_erased_at IS NOT NULL AND token_valid_after IS NULL", 1)
}

func TestAccountModerationControllerPostgresDismissedAndNoActionReports(t *testing.T) {
	tx, router := moderationControllerFixture(t)
	moderationFixturePost(t, router, "/reports/1/resolve", `{"status":"dismissed","action":"ban_user"}`, 400)
	moderationFixtureCount(t, tx, "soc_reports", "id=1 AND status='pending'", 1)
	moderationFixtureCount(t, tx, "usr_users", "id=1 AND deleted_at IS NULL AND banned_until IS NULL AND token_valid_after IS NULL", 1)
	moderationFixtureCount(t, tx, "usr_refresh_tokens", "user_id=1", 1)
	moderationFixtureCount(t, tx, "cnt_series", "id=11 AND deleted_at IS NULL", 1)
	moderationFixturePost(t, router, "/reports/2/resolve", `{"status":"resolved","action":"none"}`, 200)
	moderationFixtureCount(t, tx, "soc_reports", "id=2 AND status='resolved'", 1)
	moderationFixtureCount(t, tx, "usr_users", "id=2 AND deleted_at IS NULL AND banned_until IS NULL AND token_valid_after IS NULL", 1)
	moderationFixtureCount(t, tx, "usr_refresh_tokens", "user_id=2", 1)
	moderationFixtureCount(t, tx, "cnt_series", "id=21 AND deleted_at IS NULL", 1)
}

func TestAccountModerationControllerPostgresReportBanCannotRepeatOrRestoreContent(t *testing.T) {
	tx, router := moderationControllerFixture(t)
	moderationFixturePost(t, router, "/reports/1/resolve", `{"status":"resolved","action":"ban_user"}`, 200)
	moderationFixtureCount(t, tx, "soc_reports", "id=1 AND status='resolved'", 1)
	moderationFixtureCount(t, tx, "usr_users", "id=1 AND deleted_at IS NOT NULL AND account_erased_at IS NULL AND banned_until IS NULL AND token_valid_after IS NOT NULL", 1)
	moderationFixtureCount(t, tx, "usr_refresh_tokens", "user_id=1", 0)
	moderationFixtureCount(t, tx, "cnt_series", "id=11 AND deleted_at IS NOT NULL", 1)
	moderationFixtureCount(t, tx, "usr_users", "id=2 AND deleted_at IS NULL AND banned_until IS NULL AND token_valid_after IS NULL", 1)
	moderationFixtureCount(t, tx, "cnt_series", "id=21 AND deleted_at IS NULL", 1)
	moderationFixtureCount(t, tx, "usr_refresh_tokens", "user_id=2", 1)
	var before models.User
	if err := tx.Where("id=1").Take(&before).Error; err != nil {
		t.Fatal(err)
	}
	moderationFixturePost(t, router, "/reports/1/resolve", `{"status":"resolved","action":"ban_user"}`, 409)
	var after models.User
	if err := tx.Where("id=1").Take(&after).Error; err != nil || before.TokenValidAfter == nil || after.TokenValidAfter == nil || !before.TokenValidAfter.Equal(*after.TokenValidAfter) {
		t.Fatal("repeated report review applied a second moderation action")
	}
	moderationFixturePost(t, router, "/users/1/status", `{"status":"active"}`, 200)
	moderationFixtureCount(t, tx, "usr_users", "id=1 AND deleted_at IS NULL AND banned_until IS NULL", 1)
	moderationFixtureCount(t, tx, "cnt_series", "id=11 AND deleted_at IS NOT NULL", 1)
}

func TestAccountModerationControllerPostgresFailedReportWriteRollsBackAction(t *testing.T) {
	tx, router := moderationControllerFixture(t)
	if err := tx.Exec("ALTER TABLE soc_reports ADD CONSTRAINT fixture_report_write_failure CHECK (status <> 'resolved')").Error; err != nil {
		t.Fatal(err)
	}
	moderationFixturePost(t, router, "/reports/1/resolve", `{"status":"resolved","action":"ban_user"}`, 500)
	moderationFixtureCount(t, tx, "soc_reports", "id=1 AND status='pending'", 1)
	moderationFixtureCount(t, tx, "usr_users", "id=1 AND deleted_at IS NULL AND banned_until IS NULL AND token_valid_after IS NULL", 1)
	moderationFixtureCount(t, tx, "usr_refresh_tokens", "user_id=1", 1)
	moderationFixtureCount(t, tx, "cnt_series", "id=11 AND deleted_at IS NULL", 1)
	moderationFixtureCount(t, tx, "usr_users", "id=2 AND deleted_at IS NULL AND token_valid_after IS NULL", 1)
}
