package services

import (
	"context"
	"database/sql"
	"errors"
	"strings"
	"testing"

	"aureader/backend/models"
	"aureader/backend/repositories"

	"gorm.io/driver/postgres"
	"gorm.io/gorm"
)

// ─── fakes ──────────────────────────────────────────────────────────────────
//
// Mengikuti pola gamification_batch_test: fake meng-embed interface aslinya
// dan hanya meng-override method yang dieksplorasi test. Method lain memanggil
// nil interface (panic) — itu disengaja: OwnerResolver tidak boleh menyentuh
// apa pun di luar tiga FindByID/FindCommentByID.

var errOwnerBoom = errors.New("owner: lookup gagal")

type ownerFakeEpisodeRepo struct {
	repositories.EpisodeRepository
	ep  *models.Episode
	err error
}

func (f *ownerFakeEpisodeRepo) FindByID(id uint64) (*models.Episode, error) {
	return f.ep, f.err
}

type ownerFakeSeriesRepo struct {
	repositories.SeriesRepository
	series *models.Series
	err    error
}

func (f *ownerFakeSeriesRepo) FindByID(id uint64) (*models.Series, error) {
	return f.series, f.err
}

type ownerFakeSocialRepo struct {
	repositories.SocialRepository
	comment *models.Comment
	err     error
}

func (f *ownerFakeSocialRepo) FindCommentByID(id uint64) (*models.Comment, error) {
	return f.comment, f.err
}

func newTestOwnerResolver(ep *models.Episode, epErr error, s *models.Series, sErr error,
	cm *models.Comment, cmErr error,
) OwnerResolver {
	return NewOwnerResolver(
		&ownerFakeEpisodeRepo{ep: ep, err: epErr},
		&ownerFakeSeriesRepo{series: s, err: sErr},
		&ownerFakeSocialRepo{comment: cm, err: cmErr},
	)
}

// ─── EpisodeOwner ────────────────────────────────────────────────────────────

func TestOwnerResolverEpisodeOwnerWalksEpisodeToSeriesToAuthor(t *testing.T) {
	r := newTestOwnerResolver(
		&models.Episode{ID: 11, SeriesID: 5, Title: "Babak Kehilangan"}, nil,
		&models.Series{ID: 5, AuthorID: 42, Title: "Senja Digital"}, nil,
		nil, nil,
	)
	authorID, seriesID, title, err := r.EpisodeOwner(11)
	if err != nil {
		t.Fatalf("EpisodeOwner: %v", err)
	}
	if authorID != 42 {
		t.Errorf("authorID = %d, ingin 42", authorID)
	}
	if seriesID != 5 {
		t.Errorf("seriesID = %d, ingin 5", seriesID)
	}
	if title != "Babak Kehilangan" {
		t.Errorf("episodeTitle = %q", title)
	}
}

func TestOwnerResolverEpisodeOwnerPropagatesEpisodeError(t *testing.T) {
	r := newTestOwnerResolver(nil, errOwnerBoom, &models.Series{ID: 5, AuthorID: 42}, nil, nil, nil)
	authorID, seriesID, title, err := r.EpisodeOwner(99)
	if !errors.Is(err, errOwnerBoom) {
		t.Fatalf("err = %v, ingin diteruskan", err)
	}
	if authorID != 0 || seriesID != 0 || title != "" {
		t.Errorf("hasil = (%d, %d, %q), ingin semua nol saat error", authorID, seriesID, title)
	}
}

func TestOwnerResolverEpisodeOwnerPropagatesSeriesError(t *testing.T) {
	r := newTestOwnerResolver(
		&models.Episode{ID: 11, SeriesID: 5}, nil,
		nil, errOwnerBoom,
		nil, nil,
	)
	if _, _, _, err := r.EpisodeOwner(11); !errors.Is(err, errOwnerBoom) {
		t.Fatalf("err = %v, ingin error seri diteruskan", err)
	}
}

// ─── SeriesOwner / CommentOwner ──────────────────────────────────────────────

func TestOwnerResolverSeriesOwner(t *testing.T) {
	r := newTestOwnerResolver(nil, nil, &models.Series{ID: 5, AuthorID: 42, Title: "Senja Digital"}, nil, nil, nil)
	authorID, title, err := r.SeriesOwner(5)
	if err != nil || authorID != 42 || title != "Senja Digital" {
		t.Fatalf("SeriesOwner = (%d, %q, %v)", authorID, title, err)
	}
}

func TestOwnerResolverSeriesOwnerError(t *testing.T) {
	r := newTestOwnerResolver(nil, nil, nil, errOwnerBoom, nil, nil)
	authorID, title, err := r.SeriesOwner(7)
	if !errors.Is(err, errOwnerBoom) || authorID != 0 || title != "" {
		t.Fatalf("(%d, %q, %v), ingin nol + error", authorID, title, err)
	}
}

func TestOwnerResolverCommentOwner(t *testing.T) {
	r := newTestOwnerResolver(nil, nil, nil, nil,
		&models.Comment{ID: 3, UserID: 8, EpisodeID: 11}, nil)
	authorID, episodeID, err := r.CommentOwner(3)
	if err != nil || authorID != 8 || episodeID != 11 {
		t.Fatalf("CommentOwner = (%d, %d, %v)", authorID, episodeID, err)
	}
}

// repository komentar asli mengembalikan pointer non-nil BERSAMA error;
// resolver harus tetap menganggapnya gagal dan mengembalikan nol.
func TestOwnerResolverCommentOwnerFailsOnPointerWithError(t *testing.T) {
	r := newTestOwnerResolver(nil, nil, nil, nil,
		&models.Comment{ID: 3, UserID: 8}, errOwnerBoom)
	authorID, episodeID, err := r.CommentOwner(3)
	if !errors.Is(err, errOwnerBoom) || authorID != 0 || episodeID != 0 {
		t.Fatalf("(%d, %d, %v), ingin nol + error meski pointer terisi", authorID, episodeID, err)
	}
}

func TestOwnerResolverCommentOwnerNilPointerError(t *testing.T) {
	r := newTestOwnerResolver(nil, nil, nil, nil, nil, errOwnerBoom)
	if _, _, err := r.CommentOwner(3); !errors.Is(err, errOwnerBoom) {
		t.Fatalf("err = %v", err)
	}
}

// ─── ListFollowerIDs: bentuk SQL tanpa database ──────────────────────────────
//
// Pola diambil dari repositories/list_order_test.go: sesi DryRun dengan
// ConnPool yang selalu gagal — GORM menyusun statement tanpa menyentuh
// koneksi, jadi test jalan tanpa database dan mustahil menulis apa pun.

var errDeadPool = errors.New("owner_resolver_test: DryRun tidak boleh menyentuh ConnPool")

type deadConnPool struct{}

func (deadConnPool) PrepareContext(context.Context, string) (*sql.Stmt, error) {
	return nil, errDeadPool
}
func (deadConnPool) ExecContext(context.Context, string, ...any) (sql.Result, error) {
	return nil, errDeadPool
}
func (deadConnPool) QueryContext(context.Context, string, ...any) (*sql.Rows, error) {
	return nil, errDeadPool
}
func (deadConnPool) QueryRowContext(context.Context, string, ...any) *sql.Row { return nil }

func newSQLCapturingDB(t *testing.T) (*gorm.DB, *string) {
	t.Helper()

	captured := new(string)
	db, err := gorm.Open(postgres.New(postgres.Config{Conn: deadConnPool{}}), &gorm.Config{
		DryRun:                 true,
		DisableAutomaticPing:   true,
		SkipDefaultTransaction: true,
	})
	if err != nil {
		t.Fatalf("gorm.Open DryRun: %v", err)
	}
	err = db.Callback().Query().After("gorm:query").Register("test:capture_sql", func(tx *gorm.DB) {
		*captured = tx.Statement.SQL.String()
	})
	if err != nil {
		t.Fatalf("register callback penangkap SQL: %v", err)
	}
	return db, captured
}

func TestListFollowerIDsSQLShape(t *testing.T) {
	db, sqlOut := newSQLCapturingDB(t)
	repo := repositories.NewSocialRepository(db)

	ids, err := repo.ListFollowerIDs(42)
	if err != nil {
		t.Fatalf("ListFollowerIDs: %v", err)
	}
	if len(ids) != 0 {
		t.Fatalf("DryRun tidak boleh menghasilkan baris, dapat %v", ids)
	}

	sql := *sqlOut
	if sql == "" {
		t.Fatal("tidak ada SQL yang tertangkap — method mungkin tidak menjalankan query")
	}
	for _, want := range []string{
		`FROM "soc_follows"`, // tabel yang benar
		`followed_id`,        // filter per author
		`"follower_id"`,      // kolom yang diproyeksikan (Pluck + ORDER BY)
	} {
		if !strings.Contains(sql, want) {
			t.Errorf("SQL %q tidak memuat %q", sql, want)
		}
	}
	// Yang di-SELECT harus follower_id, bukan followed_id atau *.
	selectPart := sql
	if i := strings.Index(strings.ToUpper(sql), " FROM "); i >= 0 {
		selectPart = sql[:i]
	}
	if !strings.Contains(selectPart, "follower_id") || strings.Contains(selectPart, "followed_id") {
		t.Errorf("seleksi kolom salah: %q", selectPart)
	}
	if !strings.Contains(strings.ToUpper(sql), "ORDER BY") {
		t.Errorf("query tanpa ORDER BY deterministik: %q", sql)
	}
}
