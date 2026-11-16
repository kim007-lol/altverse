package repositories

import (
	"context"
	"database/sql"
	"database/sql/driver"
	"encoding/json"
	"fmt"
	"strings"
	"sync"
	"testing"
	"time"

	"aureader/backend/models"

	"gorm.io/driver/postgres"
	"gorm.io/gorm"
	"gorm.io/gorm/logger"
)

// fakeMediaDBPool emulates the sys_media_objects SQL paths used by MediaObjectRepository
// without needing a live Postgres server or CGO sqlite driver.
type fakeMediaDBPool struct {
	mu   sync.Mutex
	rows map[string]*models.SysMediaObject
	seq  uint64
}

func newFakeMediaDB(t *testing.T) (*gorm.DB, *fakeMediaDBPool) {
	t.Helper()
	pool := &fakeMediaDBPool{rows: make(map[string]*models.SysMediaObject)}
	db, err := gorm.Open(postgres.New(postgres.Config{
		Conn:                 pool,
		PreferSimpleProtocol: true,
	}), &gorm.Config{
		DisableAutomaticPing: true,
		Logger:               logger.Default.LogMode(logger.Silent),
	})
	if err != nil {
		t.Fatalf("gorm.Open fakeMediaDB: %v", err)
	}
	return db, pool
}

func (p *fakeMediaDBPool) BeginTx(_ context.Context, _ *sql.TxOptions) (gorm.ConnPool, error) {
	return p, nil
}
func (p *fakeMediaDBPool) Commit() error   { return nil }
func (p *fakeMediaDBPool) Rollback() error { return nil }

func (p *fakeMediaDBPool) PrepareContext(context.Context, string) (*sql.Stmt, error) {
	return nil, fmt.Errorf("unexpected prepare")
}

func (p *fakeMediaDBPool) ExecContext(_ context.Context, query string, args ...interface{}) (sql.Result, error) {
	p.mu.Lock()
	defer p.mu.Unlock()
	norm := strings.ToLower(strings.Join(strings.Fields(query), " "))
	switch {
	case strings.Contains(norm, "insert into \"sys_media_objects\"") || strings.Contains(norm, "insert into sys_media_objects"):
		// Arguments in GORM struct order or explicit insert: look for r2_key string match.
		var r2Key, sha, mime, status string
		var size int64
		var w, h, refs int
		var grace *time.Time
		if len(args) >= 8 {
			r2Key, _ = args[0].(string)
			sha, _ = args[1].(string)
			mime, _ = args[2].(string)
			size = toInt64(args[3])
			w = int(toInt64(args[4]))
			h = int(toInt64(args[5]))
			refs = int(toInt64(args[6]))
			status, _ = args[7].(string)
		}
		if existing, ok := p.rows[r2Key]; ok {
			existing.RefCount++
			existing.Status = "active"
			existing.GraceUntil = nil
			existing.UpdatedAt = time.Now().UTC()
			return driver.RowsAffected(1), nil
		}
		p.seq++
		p.rows[r2Key] = &models.SysMediaObject{
			ID:         p.seq,
			R2Key:      r2Key,
			SHA256:     sha,
			MIME:       mime,
			ByteSize:   size,
			Width:      w,
			Height:     h,
			RefCount:   max(refs, 1),
			Status:     defaultStr(status, "active"),
			GraceUntil: grace,
			CreatedAt:  time.Now().UTC(),
			UpdatedAt:  time.Now().UTC(),
		}
		return driver.RowsAffected(1), nil

	case strings.Contains(norm, "set ref_count = ref_count + 1"):
		key, _ := args[0].(string)
		if row, ok := p.rows[key]; ok {
			row.RefCount++
			row.Status = "active"
			row.GraceUntil = nil
			row.UpdatedAt = time.Now().UTC()
			return driver.RowsAffected(1), nil
		}
		return driver.RowsAffected(0), nil

	case strings.Contains(norm, "set status = 'deleted'"):
		key, _ := args[0].(string)
		if row, ok := p.rows[key]; ok && row.Status == "pending_gc" && row.RefCount <= 0 {
			row.Status = "deleted"
			row.UpdatedAt = time.Now().UTC()
			return driver.RowsAffected(1), nil
		}
		return driver.RowsAffected(0), nil
	}
	return driver.RowsAffected(0), nil
}

func (p *fakeMediaDBPool) QueryContext(_ context.Context, _ string, _ ...interface{}) (*sql.Rows, error) {
	return nil, fmt.Errorf("use Repository helpers backed by DB in unit test")
}

func (p *fakeMediaDBPool) QueryRowContext(_ context.Context, _ string, _ ...interface{}) *sql.Row {
	return nil
}

func toInt64(v interface{}) int64 {
	switch x := v.(type) {
	case int:
		return int64(x)
	case int64:
		return x
	case uint64:
		return int64(x)
	default:
		return 0
	}
}

func defaultStr(s, fb string) string {
	if s == "" {
		return fb
	}
	return s
}

// TestClassicStringArrayPostgresRoundTrip verifies our zero-dependency TEXT[] helper.
func TestClassicStringArrayPostgresRoundTrip(t *testing.T) {
	in := models.ClassicStringArray{"hero", `vill"ain`, `slash\char`, "a,b"}
	val, err := in.Value()
	if err != nil {
		t.Fatalf("Value() error = %v", err)
	}
	var out models.ClassicStringArray
	if err := out.Scan(val); err != nil {
		t.Fatalf("Scan(postgres literal) error = %v", err)
	}
	if strings.Join(out, "|") != strings.Join(in, "|") {
		t.Fatalf("roundtrip mismatch: got %#v, want %#v", out, in)
	}

	var empty models.ClassicStringArray
	if err := empty.Scan("{}"); err != nil {
		t.Fatalf("Scan({}) error = %v", err)
	}
	if len(empty) != 0 {
		t.Fatalf("expected empty slice, got %#v", empty)
	}

	var fromJSON models.ClassicStringArray
	b, _ := json.Marshal([]string{"char_1", "char_2"})
	if err := fromJSON.Scan(b); err != nil {
		t.Fatalf("Scan(json) error = %v", err)
	}
	if len(fromJSON) != 2 || fromJSON[1] != "char_2" {
		t.Fatalf("json scan mismatch: %#v", fromJSON)
	}
}

// TestMediaObjectRepositoryLifecycle exercises SHA-256 dedup, ref counting,
// grace period pending_gc transition, due GC lookup, and deletion state.
func TestMediaObjectRepositoryLifecycle(t *testing.T) {
	repo := NewInMemoryMediaObjectRepository()
	ctx := context.Background()
	sha := strings.Repeat("a", 64)

	first, err := repo.RegisterOrIncrement(ctx, &models.SysMediaObject{
		R2Key:    "classic/first.webp",
		SHA256:   sha,
		MIME:     "image/webp",
		ByteSize: 12000,
		Width:    1080,
		Height:   1350,
	})
	if err != nil {
		t.Fatalf("first register: %v", err)
	}
	if first.RefCount != 1 || first.Status != models.MediaStatusActive {
		t.Fatalf("unexpected first object: %+v", first)
	}

	// Second upload with the same SHA-256 reuses key and bumps ref_count to 2.
	second, err := repo.RegisterOrIncrement(ctx, &models.SysMediaObject{
		R2Key:    "classic/should-not-win.webp",
		SHA256:   sha,
		MIME:     "image/webp",
		ByteSize: 12000,
		Width:    1080,
		Height:   1350,
	})
	if err != nil {
		t.Fatalf("second register: %v", err)
	}
	if second.R2Key != "classic/first.webp" || second.RefCount != 2 {
		t.Fatalf("expected dedup hit on classic/first.webp with ref_count=2, got key=%q ref=%d", second.R2Key, second.RefCount)
	}

	// First release keeps object active (ref_count = 1).
	refs, pending, err := repo.ReleaseRef(ctx, first.R2Key, 24*time.Hour)
	if err != nil || refs != 1 || pending {
		t.Fatalf("first release got refs=%d pending=%v err=%v", refs, pending, err)
	}

	// Second release hits ref_count = 0 and marks pending_gc with 24h grace.
	refs, pending, err = repo.ReleaseRef(ctx, first.R2Key, 24*time.Hour)
	if err != nil || refs != 0 || !pending {
		t.Fatalf("second release got refs=%d pending=%v err=%v", refs, pending, err)
	}

	// Before grace_until: not due for GC.
	dueNow, err := repo.ListDueGC(ctx, time.Now().UTC().Add(23*time.Hour), 50)
	if err != nil || len(dueNow) != 0 {
		t.Fatalf("expected 0 due before grace expires, got %d err=%v", len(dueNow), err)
	}

	// After grace_until: listed once, then MarkDeleted retires it.
	dueLater, err := repo.ListDueGC(ctx, time.Now().UTC().Add(25*time.Hour), 50)
	if err != nil || len(dueLater) != 1 || dueLater[0].R2Key != first.R2Key {
		t.Fatalf("expected due item after grace expires, got %+v err=%v", dueLater, err)
	}

	if err := repo.MarkDeleted(ctx, first.R2Key); err != nil {
		t.Fatalf("MarkDeleted: %v", err)
	}
	dueAfterDelete, err := repo.ListDueGC(ctx, time.Now().UTC().Add(25*time.Hour), 50)
	if err != nil || len(dueAfterDelete) != 0 {
		t.Fatalf("expected 0 due after MarkDeleted, got %+v err=%v", dueAfterDelete, err)
	}

	// Verify SQL constructor builds cleanly against dry-run gorm DB.
	sqlRepo := NewMediaObjectRepository(mustDryRunPostgres(t))
	if sqlRepo == nil {
		t.Fatal("expected non-nil SQL repo")
	}
}

func mustDryRunPostgres(t *testing.T) *gorm.DB {
	t.Helper()
	db, _ := newDryRunDB(t)
	return db
}

