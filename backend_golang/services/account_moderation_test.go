package services

import (
	"context"
	"errors"
	"testing"
	"time"

	"aureader/backend/middleware"
	"aureader/backend/models"
	"aureader/backend/pkg/accountstate"
	"gorm.io/gorm"
)

func TestAccountModerationPostgresTemporaryPermanentAndErasure(t *testing.T) {
	db := accountErasureFixture(t)
	ctx := context.Background()
	status := middleware.UserStatusFromDB(db)
	initial, err := status(ctx, 1)
	if err != nil {
		t.Fatal(err)
	}
	until := time.Now().UTC().Add(time.Hour)
	if err := SetAccountModeration(db, 1, true, &until); err != nil {
		t.Fatal(err)
	}
	var user models.User
	if err := db.Where("id = 1").Take(&user).Error; err != nil {
		t.Fatal(err)
	}
	if user.DeletedAt != nil || !user.IsRestricted(time.Now()) || user.BannedUntil == nil {
		t.Fatal("temporary ban erased the account or did not block it")
	}
	blocked, err := status(ctx, 1)
	if err != nil || !blocked.Deleted || blocked.Epoch == initial.Epoch {
		t.Fatal("temporary ban did not revoke old sessions")
	}
	accountFixtureCount(t, db, "usr_refresh_tokens", "user_id = 1", 0)
	accountFixtureCount(t, db, "cnt_series", "author_id = 1 AND deleted_at IS NULL", 2)
	accountFixtureCount(t, db, "usr_users", "id = 1 AND "+accountstate.ActiveSQL("usr_users"), 0)
	past := time.Now().UTC().Add(-time.Minute)
	if err := db.Model(&models.User{}).Where("id = 1").Update("banned_until", past).Error; err != nil {
		t.Fatal(err)
	}
	expired, err := status(ctx, 1)
	if err != nil || expired.Deleted || expired.Epoch != blocked.Epoch {
		t.Fatal("expiry restored an old session or kept a temporary ban active")
	}
	accountFixtureCount(t, db, "usr_users", "id = 1 AND "+accountstate.ActiveSQL("usr_users"), 1)
	if err := SetAccountModeration(db, 1, true, nil); err != nil {
		t.Fatal(err)
	}
	permanent, err := status(ctx, 1)
	if err != nil || !permanent.Deleted {
		t.Fatal("permanent ban did not block the account")
	}
	if err := SetAccountModeration(db, 1, false, nil); err != nil {
		t.Fatal(err)
	}
	accountFixtureCount(t, db, "usr_users", "id = 1 AND "+accountstate.ActiveSQL("usr_users"), 1)
	if err := db.Model(&models.User{}).Where("id = 1").Update("account_erased_at", time.Now()).Error; err != nil {
		t.Fatal(err)
	}
	if err := SetAccountModeration(db, 1, false, nil); !errors.Is(err, gorm.ErrRecordNotFound) {
		t.Fatal("Admin restored an erased account")
	}
	accountFixtureCount(t, db, "trx_transactions", "1=1", 2)
	accountFixtureCount(t, db, "cnt_series", "author_id = 2 AND deleted_at IS NULL", 1)
}

func TestAccountModerationPostgresRejectsPastDeadlineWithoutRevoking(t *testing.T) {
	db := accountErasureFixture(t)
	past := time.Now().Add(-time.Minute)
	if err := SetAccountModeration(db, 1, true, &past); err == nil {
		t.Fatal("past deadline accepted")
	}
	accountFixtureCount(t, db, "usr_refresh_tokens", "user_id = 1", 1)
	accountFixtureCount(t, db, "usr_users", "id = 1 AND token_valid_after IS NULL AND "+accountstate.ActiveSQL("usr_users"), 1)
}
