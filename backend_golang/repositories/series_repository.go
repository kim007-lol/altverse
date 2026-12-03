package repositories

import (
	"errors"
	"strings"

	"aureader/backend/helper"
	"aureader/backend/models"
	"aureader/backend/pkg/accountstate"

	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

type SeriesFilter struct {
	AuthorID   *uint64
	UniverseID *uint64
	Status     string
	Type       string
	AuType     string
	GenreID    *uint64
	Search     string
	// OrderBy accepts named presets: "views", "likes", "newest", "updated".
	// Defaults to "updated" when empty.
	OrderBy string
	Page    int
	PerPage int
}

type SeriesRepository interface {
	FindByID(id uint64) (*models.Series, error)
	FindBySlug(slug string) (*models.Series, error)
	FindAll(filter SeriesFilter) ([]models.Series, int64, error)
	FindByAuthorID(authorID uint64, page, perPage int) ([]models.Series, int64, error)
	Create(series *models.Series) error
	Update(series *models.Series) error
	SoftDelete(id uint64) error
	FindAllGenres() ([]models.Genre, error)
	SyncGenres(seriesID uint64, genres []models.Genre) error
	// FindOrCreateGenreByName mencari genre lewat nama/slug (case-insensitive)
	// dan membuatnya bila belum ada. Diperlukan karena klien mengirim nama genre
	// ("action") sedangkan seri butuh genre_id, sementara tabel genre bisa kosong.
	FindOrCreateGenreByName(name string) (*models.Genre, error)
}

// SeriesGenreUpdater atomically updates editable metadata and replaces its
// selected genres. It is optional so older test adapters can keep using the
// basic repository contract.
type SeriesGenreUpdater interface {
	UpdateWithGenres(series *models.Series, genres []models.Genre) error
}

// SeriesBatchFinder is optionally implemented to load multiple series in one query.
type SeriesBatchFinder interface {
	FindByIDs(ids []uint64) ([]models.Series, error)
}

// SeriesAuthorUniverseFinder is optionally implemented to filter an author's series by universe_id.
type SeriesAuthorUniverseFinder interface {
	FindByAuthorIDAndUniverse(authorID uint64, universeID *uint64, page, perPage int) ([]models.Series, int64, error)
}

type seriesRepository struct{ db *gorm.DB }

// FindByIDs loads series matching ids in one round-trip while preserving caller order.
func (r *seriesRepository) FindByIDs(ids []uint64) ([]models.Series, error) {
	if len(ids) == 0 {
		return nil, nil
	}
	unique := make([]uint64, 0, len(ids))
	seen := make(map[uint64]bool, len(ids))
	for _, id := range ids {
		if id > 0 && !seen[id] {
			seen[id] = true
			unique = append(unique, id)
		}
	}
	if len(unique) == 0 {
		return nil, nil
	}
	var rows []models.Series
	err := r.db.
		Joins("Author").
		Preload("Genres").
		Where("cnt_series.id IN ? AND cnt_series.deleted_at IS NULL", unique).
		Where(accountstate.SeriesAuthorSQL("cnt_series")).
		Find(&rows).Error
	if err != nil {
		return nil, err
	}
	r.fillSeriesCounters(rows)

	byID := make(map[uint64]models.Series, len(rows))
	for _, s := range rows {
		byID[s.ID] = s
	}
	ordered := make([]models.Series, 0, len(unique))
	for _, id := range unique {
		if s, ok := byID[id]; ok {
			ordered = append(ordered, s)
		}
	}
	return ordered, nil
}

func NewSeriesRepository(db *gorm.DB) SeriesRepository {
	return &seriesRepository{db: db}
}

// Nilai yang dikenal enum cnt_series_status / cnt_series_type. Filter di luar
// daftar ini diabaikan (sama seperti OrderBy) karena Postgres menolak nilai
// asing dengan error 22P02 dan membuat endpoint balas 500.
var (
	seriesStatuses = map[string]bool{"draft": true, "ongoing": true, "completed": true, "hiatus": true}
	seriesTypes    = map[string]bool{"manga": true, "manhwa": true, "manhua": true, "webtoon": true, "novel": true}
)

// SeriesVisibleStatus adalah alias yang dipakai klien untuk "semua seri yang
// sudah tayang". Bukan nilai enum, jadi diterjemahkan ke status <> 'draft'.
const SeriesVisibleStatus = "published"

// seriesOrderPresets memetakan parameter ?order_by klien ke ORDER BY SQL.
// Semua preset sengaja ditutup dengan `, id DESC`: tanpa kolom unik terakhir,
// dua seri dengan total_views/updated_at yang sama bisa berpindah urutan antar
// halaman sehingga OFFSET/LIMIT kehilangan atau menduplikasi baris. Peta ini
// juga dijadikan varietas level paket supaya unit test urutan bisa membacanya
// tanpa perlu koneksi database.
var seriesOrderPresets = map[string]string{
	"views":   "total_views DESC, id DESC",
	"likes":   "total_likes DESC, id DESC",
	"newest":  "created_at DESC, id DESC",
	"updated": "updated_at DESC, id DESC",
}

// seriesDefaultOrder dipakai bila klien mengirim order_by yang tidak dikenal.
const seriesDefaultOrder = "updated_at DESC, id DESC"

func (r *seriesRepository) fillSeriesCounters(series []models.Series) {
	if len(series) == 0 {
		return
	}
	ids := make([]uint64, len(series))
	for i := range series {
		ids[i] = series[i].ID
	}

	type seriesStat struct {
		SeriesID      uint64  `gorm:"column:series_id"`
		EpisodesCount int64   `gorm:"column:episodes_count"`
		LastEpNumber  float64 `gorm:"column:last_episode_number"`
	}
	var stats []seriesStat
	if err := r.db.Table("cnt_episodes").
		Select("series_id, COUNT(id) AS episodes_count, COALESCE(MAX(episode_number), 0) AS last_episode_number").
		Where("series_id IN ? AND deleted_at IS NULL AND status = 'published'", ids).
		Where("(modern_source_type <> 'external_link' OR external_review_status = 'approved')").
		Group("series_id").
		Scan(&stats).Error; err == nil {
		statMap := make(map[uint64]seriesStat, len(stats))
		for _, st := range stats {
			statMap[st.SeriesID] = st
		}
		for i := range series {
			if st, ok := statMap[series[i].ID]; ok {
				series[i].EpisodesCount = st.EpisodesCount
				series[i].LastEpisodeNumber = st.LastEpNumber
			}
		}
	}
}

func (r *seriesRepository) FindByID(id uint64) (*models.Series, error) {
	var s models.Series
	err := r.db.Joins("Author").Preload("Genres").
		Where("cnt_series.id = ? AND cnt_series.deleted_at IS NULL", id).
		Where(accountstate.SeriesAuthorSQL("cnt_series")).First(&s).Error
	if err != nil {
		return &s, err
	}
	slice := []models.Series{s}
	r.fillSeriesCounters(slice)
	return &slice[0], nil
}

func (r *seriesRepository) FindBySlug(slug string) (*models.Series, error) {
	var s models.Series
	err := r.db.Joins("Author").Preload("Genres").
		Where("cnt_series.slug = ? AND cnt_series.deleted_at IS NULL", slug).
		Where(accountstate.SeriesAuthorSQL("cnt_series")).First(&s).Error
	if err != nil {
		return &s, err
	}
	slice := []models.Series{s}
	r.fillSeriesCounters(slice)
	return &slice[0], nil
}

func (r *seriesRepository) FindAll(f SeriesFilter) ([]models.Series, int64, error) {
	if f.Page < 1 {
		f.Page = 1
	}
	if f.PerPage < 1 {
		f.PerPage = 20
	}
	q := r.db.Model(&models.Series{}).Where("cnt_series.deleted_at IS NULL").Where(accountstate.SeriesAuthorSQL("cnt_series"))

	if f.AuthorID != nil {
		q = q.Where("cnt_series.author_id = ?", *f.AuthorID)
	}
	if f.UniverseID != nil {
		q = q.Where("cnt_series.universe_id = ?", *f.UniverseID)
	}
	switch {
	case f.Status == SeriesVisibleStatus:
		q = q.Where("cnt_series.status <> 'draft'")
	case seriesStatuses[f.Status]:
		q = q.Where("cnt_series.status = ?", f.Status)
	}
	if seriesTypes[f.Type] {
		q = q.Where("cnt_series.type = ?", f.Type)
	}
	if f.AuType == "classic" || f.AuType == "modern" {
		q = q.Where("cnt_series.au_type = ?", f.AuType)
	}
	if f.Search != "" {
		q = q.Where("cnt_series.title ILIKE ?", helper.ContainsILike(f.Search))
	}
	if f.GenreID != nil {
		q = q.Joins("JOIN cnt_series_genres sg ON sg.series_id = cnt_series.id").
			Where("sg.genre_id = ?", *f.GenreID)
	}

	var series []models.Series
	offset := (f.Page - 1) * f.PerPage
	order := "cnt_series." + strings.ReplaceAll(seriesDefaultOrder, ", id DESC", ", cnt_series.id DESC")
	if mapped, ok := seriesOrderPresets[f.OrderBy]; ok {
		order = "cnt_series." + strings.ReplaceAll(mapped, ", id DESC", ", cnt_series.id DESC")
	}

	err := q.Session(&gorm.Session{}).
		Joins("Author").
		Preload("Genres").
		Order(order).
		Offset(offset).
		Limit(f.PerPage).
		Find(&series).Error
	if err != nil {
		return nil, 0, err
	}

	r.fillSeriesCounters(series)

	// Hemat 1 round-trip COUNT(*) ke Supabase bila halaman pertama sudah memuat seluruh baris.
	if f.Page == 1 && len(series) < f.PerPage {
		return series, int64(len(series)), nil
	}

	var total int64
	if err := q.Session(&gorm.Session{}).Count(&total).Error; err != nil {
		return series, int64(len(series)), nil
	}
	return series, total, nil
}

func (r *seriesRepository) FindByAuthorID(authorID uint64, page, perPage int) ([]models.Series, int64, error) {
	return r.FindByAuthorIDAndUniverse(authorID, nil, page, perPage)
}

func (r *seriesRepository) FindByAuthorIDAndUniverse(authorID uint64, universeID *uint64, page, perPage int) ([]models.Series, int64, error) {
	list, total, err := r.FindAll(SeriesFilter{AuthorID: &authorID, UniverseID: universeID, Page: page, PerPage: perPage})
	if err != nil || len(list) == 0 {
		return list, total, err
	}
	// Isi ringkasan episode per seri hanya dengan kolom ringan (tanpa menarik au_script JSON besar).
	ids := make([]uint64, len(list))
	for i := range list {
		ids[i] = list[i].ID
	}
	type epMeta struct {
		ID            uint64  `gorm:"column:id"`
		SeriesID      uint64  `gorm:"column:series_id"`
		EpisodeNumber float64 `gorm:"column:episode_number"`
		Status        string  `gorm:"column:status"`
	}
	var eps []epMeta
	if e := r.db.Table("cnt_episodes").
		Select("id, series_id, episode_number, status").
		Where("series_id IN ? AND deleted_at IS NULL", ids).
		Order("episode_number ASC, id ASC").
		Scan(&eps).Error; e == nil {
		bySeries := make(map[uint64][]epMeta, len(list))
		for _, ep := range eps {
			bySeries[ep.SeriesID] = append(bySeries[ep.SeriesID], ep)
		}
		for i := range list {
			rows := bySeries[list[i].ID]
			list[i].EpisodesCount = int64(len(rows))
			for _, ep := range rows {
				if ep.EpisodeNumber > list[i].LastEpisodeNumber {
					list[i].LastEpisodeNumber = ep.EpisodeNumber
				}
				if ep.Status == "draft" {
					idCopy := ep.ID
					numCopy := ep.EpisodeNumber
					list[i].DraftEpisodeID = &idCopy
					list[i].DraftEpisodeNumber = &numCopy
				}
			}
		}
	}
	return list, total, nil
}

func (r *seriesRepository) Create(series *models.Series) error {
	return r.db.Transaction(func(tx *gorm.DB) error {
		if err := lockActiveSeriesAuthor(tx, series.AuthorID); err != nil {
			return err
		}
		return tx.Omit(clause.Associations).Create(series).Error
	})
}

func (r *seriesRepository) Update(series *models.Series) error {
	return r.db.Transaction(func(tx *gorm.DB) error {
		if err := lockActiveSeriesAuthor(tx, series.AuthorID); err != nil {
			return err
		}
		return updateExistingSeries(tx, series)
	})
}

func (r *seriesRepository) UpdateWithGenres(series *models.Series, genres []models.Genre) error {
	return r.db.Transaction(func(tx *gorm.DB) error {
		if err := lockActiveSeriesAuthor(tx, series.AuthorID); err != nil {
			return err
		}
		if err := updateExistingSeries(tx, series); err != nil {
			return err
		}
		return tx.Model(&models.Series{ID: series.ID}).Association("Genres").Replace(genres)
	})
}

func lockActiveSeriesAuthor(tx *gorm.DB, authorID uint64) error {
	var owner struct{ ID uint64 }
	return tx.Table("usr_users").Select("id").Clauses(clause.Locking{Strength: "SHARE"}).
		Where("id = ?", authorID).Where(accountstate.ActiveSQL("usr_users")).Take(&owner).Error
}

func updateExistingSeries(tx *gorm.DB, series *models.Series) error {
	// Updates must not turn a stale Save into an upsert after account erasure.
	result := tx.Model(&models.Series{}).
		Where("id = ? AND author_id = ? AND deleted_at IS NULL", series.ID, series.AuthorID).
		Select("*").Omit(clause.Associations, "id", "author_id", "created_at", "deleted_at").Updates(series)
	if result.Error != nil {
		return result.Error
	}
	if result.RowsAffected != 1 {
		return gorm.ErrRecordNotFound
	}
	return nil
}

func (r *seriesRepository) SoftDelete(id uint64) error {
	return r.db.Model(&models.Series{}).Where("id = ?", id).
		Update("deleted_at", gorm.Expr("NOW()")).Error
}

func (r *seriesRepository) FindAllGenres() ([]models.Genre, error) {
	var genres []models.Genre
	err := r.db.Order("name ASC").Find(&genres).Error
	return genres, err
}

func (r *seriesRepository) SyncGenres(seriesID uint64, genres []models.Genre) error {
	return r.db.Transaction(func(tx *gorm.DB) error {
		var series models.Series
		if err := tx.Select("id", "author_id").Where("id = ? AND deleted_at IS NULL", seriesID).Take(&series).Error; err != nil {
			return err
		}
		if err := lockActiveSeriesAuthor(tx, series.AuthorID); err != nil {
			return err
		}
		if err := tx.Select("id").Where("id = ? AND deleted_at IS NULL", seriesID).Clauses(clause.Locking{Strength: "UPDATE"}).Take(&series).Error; err != nil {
			return err
		}
		return tx.Model(&models.Series{ID: seriesID}).Association("Genres").Replace(genres)
	})
}

func (r *seriesRepository) FindOrCreateGenreByName(name string) (*models.Genre, error) {
	name = strings.TrimSpace(name)
	if name == "" {
		return nil, errors.New("nama genre kosong")
	}
	slug := genreSlug(name)

	var g models.Genre
	err := r.db.Where("LOWER(name) = LOWER(?) OR slug = ?", name, slug).First(&g).Error
	if err == nil {
		return &g, nil
	}
	if !errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, err
	}

	display := strings.ToUpper(name[:1]) + name[1:]
	g = models.Genre{Name: display, Slug: slug}
	if err := r.db.Create(&g).Error; err != nil {
		// Balapan dengan request lain yang membuat genre sama: ambil yang ada.
		if e := r.db.Where("slug = ?", slug).First(&g).Error; e == nil {
			return &g, nil
		}
		return nil, err
	}
	return &g, nil
}

// genreSlug menyamakan nama genre menjadi slug: huruf kecil, spasi jadi tanda
// hubung, sisanya dibuang (mis. "Sci-Fi" -> "sci-fi").
func genreSlug(s string) string {
	s = strings.ToLower(strings.TrimSpace(s))
	s = strings.ReplaceAll(s, " ", "-")
	var b strings.Builder
	for _, r := range s {
		if (r >= 'a' && r <= 'z') || (r >= '0' && r <= '9') || r == '-' {
			b.WriteRune(r)
		}
	}
	return strings.Trim(b.String(), "-")
}
