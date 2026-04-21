package services

import (
	"context"
	"fmt"
	"os"
	"testing"
	"time"

	"aureader/backend/config"
	"aureader/backend/helper"
	"aureader/backend/models"
	"golang.org/x/crypto/bcrypt"
	"gorm.io/driver/postgres"
	"gorm.io/gorm"
	"gorm.io/gorm/logger"
)

func accountErasureFixture(t *testing.T) *gorm.DB {
	t.Helper()
	dsn := os.Getenv("ALTVERSE_ROUTING_QC_DSN")
	if dsn == "" {
		t.Skip("requires isolated loopback PostgreSQL fixture")
	}
	if dsn != "postgres://qc:local-qc-only@127.0.0.1:55442/altverse_qc?sslmode=disable" {
		t.Fatal("refusing non-fixture account erasure database")
	}
	db, err := gorm.Open(postgres.New(postgres.Config{DSN: dsn, PreferSimpleProtocol: true}), &gorm.Config{Logger: logger.Default.LogMode(logger.Silent)})
	if err != nil {
		t.Fatal("isolated PostgreSQL unavailable")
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
	schema := fmt.Sprintf("qc_account_erasure_%d", time.Now().UnixNano())
	statements := []string{
		"CREATE SCHEMA " + schema, "SET LOCAL search_path TO " + schema,
		`CREATE TABLE usr_users (id bigint PRIMARY KEY, name text NOT NULL, email text NOT NULL, password text NOT NULL, role text NOT NULL,
		 username text, bio text, avatar_url text, banner_url text, pen_name text, social_links jsonb, coins int NOT NULL DEFAULT 0,
		 token_valid_after timestamptz, tos_accepted_at timestamptz, age_confirmed bool DEFAULT true, password_auth bool DEFAULT true,
		 account_erased_at timestamptz, banned_until timestamptz, deleted_at timestamptz, updated_at timestamptz DEFAULT now())`,
		`CREATE TABLE usr_refresh_tokens (id bigserial PRIMARY KEY, user_id bigint REFERENCES usr_users, token_id text, expires_at timestamptz)`,
		`CREATE TABLE usr_role_profiles (id bigserial PRIMARY KEY, user_id bigint REFERENCES usr_users, display_name text,
		 username text, bio text, avatar_url text, banner_url text, pen_name text, social_links jsonb, updated_at timestamptz DEFAULT now())`,
		`CREATE TABLE usr_social_accounts (id bigserial PRIMARY KEY, user_id bigint REFERENCES usr_users, provider text)`,
		`CREATE TABLE usr_password_resets (id bigserial PRIMARY KEY, user_id bigint REFERENCES usr_users)`,
		`CREATE TABLE ntf_device_tokens (id bigserial PRIMARY KEY, user_id bigint REFERENCES usr_users)`,
		`CREATE TABLE cnt_series (id bigint PRIMARY KEY, author_id bigint NOT NULL REFERENCES usr_users, title text, slug text,
		 status text, synopsis text, source_url text, cover_url text, banner_url text, phone_config jsonb, classic_templates jsonb,
		 characters jsonb, au_published_slug text, deleted_at timestamptz, updated_at timestamptz DEFAULT now())`,
		`CREATE TABLE cnt_episodes (id bigint PRIMARY KEY, series_id bigint NOT NULL REFERENCES cnt_series, title text, price_coins int,
		 status text, au_script jsonb, modern_draft jsonb, modern_published jsonb, classic_settings jsonb, external_url text,
		 external_url_normalized text, external_embeddable bool, external_review_reason text, music_url text, music_title text,
		 deleted_at timestamptz, updated_at timestamptz DEFAULT now())`,
		`CREATE TABLE classic_panels (id bigint PRIMARY KEY, episode_id bigint NOT NULL REFERENCES cnt_episodes, doc_json jsonb,
		 doc_hash text, rendered_doc_hash text, render_r2_key text, render_checksum text, render_width int, render_height int,
		 render_status text, render_error text, cast_refs text[], page_id bigint, updated_at timestamptz DEFAULT now())`,
		`CREATE TABLE classic_render_jobs (id bigint PRIMARY KEY, panel_id bigint REFERENCES classic_panels, status text, last_error text, updated_at timestamptz DEFAULT now())`,
		`CREATE TABLE cnt_pages (id bigint PRIMARY KEY, episode_id bigint NOT NULL REFERENCES cnt_episodes, image_url text)`,
		`CREATE TABLE classic_characters (id bigint PRIMARY KEY, series_id bigint NOT NULL REFERENCES cnt_series, display_name text, avatar_r2_key text)`,
		`CREATE TABLE classic_series_assets (id bigint PRIMARY KEY, series_id bigint NOT NULL REFERENCES cnt_series, r2_key text NOT NULL)`,
		`CREATE TABLE cnt_series_genres (series_id bigint NOT NULL REFERENCES cnt_series, genre_id bigint NOT NULL)`,
		`CREATE TABLE sys_media_objects (id bigint PRIMARY KEY, r2_key text UNIQUE, ref_count int, status text,
		 grace_until timestamptz, updated_at timestamptz DEFAULT now())`,
		`CREATE TABLE ai_private_attachments (id text PRIMARY KEY, author_id bigint, expires_at timestamptz)`,
		`CREATE TABLE ai_generation_logs (id text PRIMARY KEY, author_id bigint, status text, lease_until timestamptz, finished_at timestamptz,
		 input_ref text, result_ref text, updated_at timestamptz DEFAULT now())`,
		`CREATE TABLE ai_draft_applies (id text PRIMARY KEY, author_id bigint, before_ref text)`,
		`CREATE TABLE ai_series_memories (series_id bigint PRIMARY KEY, author_id bigint, payload_ref text, updated_at timestamptz DEFAULT now())`,
		`CREATE TABLE ai_episode_sessions (episode_id bigint PRIMARY KEY, author_id bigint, payload_ref text, updated_at timestamptz DEFAULT now())`,
		`CREATE TABLE ai_episode_memories (episode_id bigint PRIMARY KEY, author_id bigint, payload_ref text, summary text,
		 tail_text text, confirmed bool, updated_at timestamptz DEFAULT now())`,
		`CREATE TABLE trx_episode_unlocks (id bigint PRIMARY KEY, user_id bigint REFERENCES usr_users, episode_id bigint REFERENCES cnt_episodes, coins_spent int)`,
		`CREATE TABLE trx_transactions (id bigint PRIMARY KEY, user_id bigint REFERENCES usr_users, coins int, reference_id text)`,
		`CREATE TABLE trx_top_ups (id bigint PRIMARY KEY, user_id bigint REFERENCES usr_users, status text, payment_url text)`,
		`CREATE TABLE soc_reports (id bigint PRIMARY KEY, reporter_id bigint REFERENCES usr_users, target_type text, target_id bigint, reason text)`,
		`CREATE TABLE adm_audit_logs (id bigint PRIMARY KEY, target_type text, target_id text, detail text)`,
	}
	for _, statement := range statements {
		if err := tx.Exec(statement).Error; err != nil {
			t.Fatal("owned fixture schema setup failed: ", err)
		}
	}
	hash, err := bcrypt.GenerateFromPassword([]byte("owned-fixture-password"), bcrypt.MinCost)
	if err != nil {
		t.Fatal(err)
	}
	if err := tx.Exec(`INSERT INTO usr_users (id,name,email,password,role,coins,tos_accepted_at) VALUES
	 (1,'Owner','owned@example.test',?,'author',27,now()),(2,'Other','other@example.test','fixture-hash','author',31,now()),
	 (3,'Buyer','buyer@example.test','fixture-hash','reader',41,now())`, string(hash)).Error; err != nil {
		t.Fatal(err)
	}
	for _, statement := range []string{
		`INSERT INTO usr_refresh_tokens (user_id,token_id,expires_at) VALUES (1,'owned',now()+interval '1 day'),(2,'other',now()+interval '1 day')`,
		`INSERT INTO usr_role_profiles (user_id,display_name) VALUES (1,'Owner'),(2,'Other')`,
		`INSERT INTO usr_social_accounts (user_id,provider) VALUES (1,'google'),(2,'google')`,
		`INSERT INTO ntf_device_tokens (user_id) VALUES (1),(2)`, `INSERT INTO usr_password_resets (user_id) VALUES (1),(2)`,
		`INSERT INTO cnt_series (id,author_id,title,slug,status,synopsis,cover_url,phone_config,characters) VALUES
		 (11,1,'Owned Classic','owned-classic','published','private','legacy-owned-cover','{}','{}'),
		 (12,1,'Owned Modern','owned-modern','published','private','legacy-owned-modern-cover','{}','{}'),
		 (21,2,'Other Classic','other-classic','published','other synopsis','other-cover','{}','{}')`,
		`INSERT INTO cnt_episodes (id,series_id,title,price_coins,status,au_script,modern_draft,modern_published,external_url,external_url_normalized,external_embeddable) VALUES
		 (111,11,'Owned Classic',5,'published','{"private":true}',null,null,null,null,false),
		 (121,12,'Owned Modern',7,'published','{}','{"r2_key":"owned-modern-draft"}','{"r2_key":"owned-modern-public"}',null,null,false),
		 (122,12,'Owned external',0,'published',null,null,null,'https://owned.example.test/story','https://owned.example.test/story',true),
		 (211,21,'Other Classic',3,'published','{"other":true}',null,null,null,null,false)`,
		`INSERT INTO classic_panels (id,episode_id,doc_json,render_r2_key,render_status) VALUES
		 (1111,111,'{"text":"private"}','shared','rendered'),(1112,111,'{"text":"private"}','owned-only','rendered'),
		 (2111,211,'{"text":"other"}','other-only','rendered')`,
		`INSERT INTO classic_render_jobs (id,panel_id,status) VALUES (1,1111,'pending'),(2,2111,'pending')`,
		`INSERT INTO cnt_pages (id,episode_id,image_url) VALUES (1,111,'owned-image'),(2,211,'other-image')`,
		`INSERT INTO classic_characters (id,series_id,display_name,avatar_r2_key) VALUES (1,11,'Private name','owned-avatar'),(2,21,'Other name','other-avatar')`,
		`INSERT INTO classic_series_assets (id,series_id,r2_key) VALUES (1,11,'shared'),(2,21,'shared')`,
		`INSERT INTO cnt_series_genres (series_id,genre_id) VALUES (11,1),(12,1),(21,1)`,
		`INSERT INTO sys_media_objects (id,r2_key,ref_count,status) VALUES (1,'shared',3,'active'),(2,'owned-only',1,'active'),(3,'other-only',1,'active')`,
		`INSERT INTO ai_private_attachments (id,author_id,expires_at) VALUES ('owned',1,now()+interval '1 day'),('other',2,now()+interval '1 day')`,
		`INSERT INTO ai_generation_logs (id,author_id,status,input_ref,result_ref) VALUES ('owned',1,'running','owned-in','owned-out'),('other',2,'running','other-in','other-out')`,
		`INSERT INTO ai_draft_applies (id,author_id,before_ref) VALUES ('owned',1,'owned-before'),('other',2,'other-before')`,
		`INSERT INTO ai_series_memories (series_id,author_id,payload_ref) VALUES (11,1,'owned-memory'),(21,2,'other-memory')`,
		`INSERT INTO ai_episode_sessions (episode_id,author_id,payload_ref) VALUES (111,1,'owned-session'),(211,2,'other-session')`,
		`INSERT INTO ai_episode_memories (episode_id,author_id,payload_ref,summary,tail_text,confirmed) VALUES (111,1,'owned-episode','private','private',true),(211,2,'other-episode','other','other',true)`,
		`INSERT INTO trx_episode_unlocks (id,user_id,episode_id,coins_spent) VALUES (1,3,111,5),(2,1,211,3)`,
		`INSERT INTO trx_transactions (id,user_id,coins,reference_id) VALUES (1,1,27,'owned-history'),(2,3,-5,'111')`,
		`INSERT INTO trx_top_ups (id,user_id,status,payment_url) VALUES (1,1,'pending','private-financial-proof')`,
		`INSERT INTO soc_reports (id,reporter_id,target_type,target_id,reason) VALUES (1,3,'series',11,'retained report')`,
		`INSERT INTO adm_audit_logs (id,target_type,target_id,detail) VALUES (1,'series','11','retained security audit')`,
	} {
		if err := tx.Exec(statement).Error; err != nil {
			t.Fatal("owned fixture rows setup failed: ", err)
		}
	}
	return tx
}

func accountFixtureCount(t *testing.T, db *gorm.DB, table, condition string, want int64) {
	t.Helper()
	var count int64
	if err := db.Table(table).Where(condition).Count(&count).Error; err != nil || count != want {
		t.Fatalf("%s fixture count=%d want=%d error=%v", table, count, want, err)
	}
}

func TestAccountErasurePostgresHidesOwnedWorksKeepsPurchasesAndQueuesOnlyTrackedRefs(t *testing.T) {
	tx := accountErasureFixture(t)
	svc := NewAuthService(nil, WithSessionDB(tx)).(*authService)
	claims := &helper.Claims{UserID: 1, Role: "author"}
	if err := svc.DeleteAccount(context.Background(), claims, "owned-fixture-password", ""); err != nil {
		t.Fatal("account erasure failed: ", err)
	}
	for _, check := range []struct {
		table, condition string
		want             int64
	}{
		{"cnt_series", "author_id=1 AND deleted_at IS NULL", 0}, {"cnt_episodes", "series_id IN (11,12) AND deleted_at IS NULL", 0},
		{"cnt_series", "id=21 AND deleted_at IS NULL AND synopsis='other synopsis' AND cover_url='other-cover'", 1},
		{"cnt_episodes", "id=211 AND deleted_at IS NULL AND au_script IS NOT NULL", 1},
		{"cnt_episodes", "id IN (111,121,122) AND (au_script IS NOT NULL OR modern_draft IS NOT NULL OR modern_published IS NOT NULL OR external_url IS NOT NULL)", 0},
		{"classic_panels", "episode_id=111 AND (render_r2_key IS NOT NULL OR doc_json <> '{}'::jsonb)", 0},
		{"classic_panels", "id=2111 AND render_r2_key='other-only'", 1}, {"cnt_pages", "episode_id=111", 0}, {"cnt_pages", "episode_id=211", 1},
		{"classic_series_assets", "series_id=11", 0}, {"classic_series_assets", "series_id=21", 1},
		{"classic_characters", "series_id=11", 0}, {"classic_characters", "series_id=21", 1},
		{"classic_render_jobs", "id=1 AND status='cancelled'", 1}, {"classic_render_jobs", "id=2 AND status='pending'", 1},
		{"usr_refresh_tokens", "user_id=1", 0}, {"usr_refresh_tokens", "user_id=2", 1},
		{"usr_users", "id=1 AND account_erased_at IS NOT NULL AND deleted_at IS NOT NULL AND token_valid_after IS NOT NULL AND coins=27 AND password=''", 1},
		{"trx_episode_unlocks", "coins_spent > 0", 2}, {"trx_transactions", "reference_id IN ('owned-history','111')", 2},
		{"trx_top_ups", "user_id=1 AND payment_url='private-financial-proof' AND status='pending'", 1},
		{"soc_reports", "target_id=11 AND reason='retained report'", 1}, {"adm_audit_logs", "target_id='11' AND detail='retained security audit'", 1},
		{"sys_media_objects", "r2_key='shared' AND ref_count=1 AND status='active' AND grace_until IS NULL", 1},
		{"sys_media_objects", "r2_key='owned-only' AND ref_count=0 AND status='pending_gc' AND grace_until > now()+interval '23 hours'", 1},
		{"sys_media_objects", "r2_key='other-only' AND ref_count=1 AND status='active'", 1},
		{"ai_generation_logs", "author_id=1 AND status='cancelled' AND input_ref='' AND result_ref=''", 1},
		{"ai_generation_logs", "author_id=2 AND status='running' AND input_ref='other-in'", 1},
	} {
		accountFixtureCount(t, tx, check.table, check.condition, check.want)
	}
	var before models.SysMediaObject
	if err := tx.Where("r2_key='owned-only'").First(&before).Error; err != nil {
		t.Fatal(err)
	}
	// Old credentials cannot repeat account mutation. The lower-level cleanup
	// is also idempotent so retries cannot release shared references twice.
	if err := svc.DeleteAccount(context.Background(), claims, "owned-fixture-password", ""); err == nil {
		t.Fatal("erased account accepted an old session")
	}
	if err := eraseOwnedWorksTx(tx, 1); err != nil {
		t.Fatal(err)
	}
	var after models.SysMediaObject
	if err := tx.Where("r2_key='owned-only'").First(&after).Error; err != nil || before.GraceUntil == nil || after.GraceUntil == nil || !before.GraceUntil.Equal(*after.GraceUntil) {
		t.Fatal("repeated cleanup reset the GC grace period")
	}
	accountFixtureCount(t, tx, "sys_media_objects", "r2_key='shared' AND ref_count=1", 1)
}

func TestAccountErasurePostgresRollsBackWorksSessionsAndMediaOnFailure(t *testing.T) {
	tx := accountErasureFixture(t)
	if err := tx.Exec("ALTER TABLE usr_role_profiles ADD CONSTRAINT keep_name_for_failure_fixture CHECK (display_name IS NOT NULL)").Error; err != nil {
		t.Fatal(err)
	}
	err := NewAuthService(nil, WithSessionDB(tx)).(*authService).DeleteAccount(context.Background(), &helper.Claims{UserID: 1}, "owned-fixture-password", "")
	if err == nil {
		t.Fatal("fixture did not reject anonymization")
	}
	accountFixtureCount(t, tx, "usr_users", "id=1 AND deleted_at IS NULL AND account_erased_at IS NULL AND token_valid_after IS NULL", 1)
	accountFixtureCount(t, tx, "usr_refresh_tokens", "user_id=1", 1)
	accountFixtureCount(t, tx, "cnt_series", "author_id=1 AND deleted_at IS NULL", 2)
	accountFixtureCount(t, tx, "cnt_episodes", "series_id IN (11,12) AND deleted_at IS NULL", 3)
	accountFixtureCount(t, tx, "cnt_pages", "episode_id=111", 1)
	accountFixtureCount(t, tx, "classic_panels", "id=1111 AND render_r2_key='shared' AND doc_json <> '{}'::jsonb", 1)
	accountFixtureCount(t, tx, "sys_media_objects", "r2_key='shared' AND ref_count=3 AND status='active'", 1)
	accountFixtureCount(t, tx, "trx_episode_unlocks", "coins_spent > 0", 2)
}

func TestAccountErasurePostgresReleasesOnlySafeTrackedLegacyPages(t *testing.T) {
	originalConfig := config.App
	config.App = &config.Config{AppURL: "https://api.fixture.test", R2PublicURL: "https://cdn.fixture.test/media"}
	t.Cleanup(func() { config.App = originalConfig })
	const key = "episodes/legacy-owned.webp"
	for _, tc := range []struct {
		name, imageURL string
		release        bool
	}{
		{"raw key", key, true},
		{"r2 pointer", "r2://" + key, true},
		{"image proxy", "/images/" + key, true},
		{"api image proxy", "/api/images/" + key, true},
		{"versioned image proxy", "/api/v1/images/" + key + "?width=640", true},
		{"configured R2 URL", "https://cdn.fixture.test/media/" + key, true},
		{"configured API URL", "https://api.fixture.test/api/v1/images/" + key + "?width=640", true},
		{"external URL", "https://external.fixture.test/images/" + key, false},
		{"lookalike origin", "https://cdn.fixture.test.external.test/media/" + key, false},
		{"R2 path outside base", "https://cdn.fixture.test/media-other/" + key, false},
		{"URL credentials", "https://other@cdn.fixture.test/media/" + key, false},
		{"protocol-relative URL", "//cdn.fixture.test/media/" + key, false},
		{"unsafe internal key", "/images/episodes/../legacy-owned.webp", false},
	} {
		t.Run(tc.name, func(t *testing.T) {
			tx := accountErasureFixture(t)
			if err := tx.Exec("INSERT INTO cnt_pages (id,episode_id,image_url) VALUES (3,111,?)", tc.imageURL).Error; err != nil {
				t.Fatal(err)
			}
			if err := tx.Exec("INSERT INTO sys_media_objects (id,r2_key,ref_count,status) VALUES (4,?,1,'active')", key).Error; err != nil {
				t.Fatal(err)
			}
			if err := eraseOwnedWorksTx(tx, 1); err != nil {
				t.Fatal(err)
			}
			condition := "r2_key='" + key + "' AND ref_count=1 AND status='active' AND grace_until IS NULL"
			if tc.release {
				condition = "r2_key='" + key + "' AND ref_count=0 AND status='pending_gc' AND grace_until > now()+interval '23 hours'"
			}
			accountFixtureCount(t, tx, "sys_media_objects", condition, 1)
			accountFixtureCount(t, tx, "cnt_pages", "id=3", 0)
		})
	}
}

func TestAccountErasurePostgresLegacyPagesPreserveSharedRefsAndAvoidPanelDoubleRelease(t *testing.T) {
	tx := accountErasureFixture(t)
	for _, statement := range []string{
		`INSERT INTO cnt_pages (id,episode_id,image_url) VALUES
		 (3,111,'/api/v1/images/episodes/legacy-shared.webp'),(4,211,'episodes/legacy-shared.webp'),
		 (5,111,'/images/episodes/panel-backed.webp'),(6,211,'episodes/panel-backed.webp'),
		 (7,111,'episodes/untracked-legacy.webp')`,
		`INSERT INTO classic_panels (id,episode_id,render_r2_key,render_status,page_id)
		 VALUES (1113,111,'episodes/panel-backed.webp','rendered',5)`,
		`INSERT INTO sys_media_objects (id,r2_key,ref_count,status) VALUES
		 (4,'episodes/legacy-shared.webp',2,'active'),(5,'episodes/panel-backed.webp',2,'active')`,
	} {
		if err := tx.Exec(statement).Error; err != nil {
			t.Fatal(err)
		}
	}
	if err := eraseOwnedWorksTx(tx, 1); err != nil {
		t.Fatal(err)
	}
	for _, key := range []string{"episodes/legacy-shared.webp", "episodes/panel-backed.webp"} {
		accountFixtureCount(t, tx, "sys_media_objects", "r2_key='"+key+"' AND ref_count=1 AND status='active' AND grace_until IS NULL", 1)
	}
	accountFixtureCount(t, tx, "cnt_pages", "id=4 AND episode_id=211", 1)
	accountFixtureCount(t, tx, "cnt_pages", "id=6 AND episode_id=211", 1)
	accountFixtureCount(t, tx, "sys_media_objects", "r2_key='episodes/untracked-legacy.webp'", 0)
	if err := eraseOwnedWorksTx(tx, 1); err != nil {
		t.Fatal(err)
	}
	for _, key := range []string{"episodes/legacy-shared.webp", "episodes/panel-backed.webp"} {
		accountFixtureCount(t, tx, "sys_media_objects", "r2_key='"+key+"' AND ref_count=1 AND status='active' AND grace_until IS NULL", 1)
	}
}
