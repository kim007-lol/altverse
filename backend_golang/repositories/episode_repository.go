package repositories

import (
	"errors"
	"strconv"
	"sync"

	"github.com/jackc/pgx/v5/pgconn"
	"gorm.io/gorm/clause"

	"aureader/backend/models"
	"aureader/backend/pkg/accountstate"

	"gorm.io/gorm"
)

type EpisodeRepository interface {
	FindByID(id uint64) (*models.Episode, error)
	FindBySeriesAndIdentifier(seriesID uint64, identifier string) (*models.Episode, error)
	FindBySeriesID(seriesID uint64, page, perPage int) ([]models.Episode, int64, error)
	FindPublishedBySeriesID(seriesID uint64, page, perPage int) ([]models.Episode, int64, error)
	Create(ep *models.Episode) error
	CreateWithNumber(ep *models.Episode, number *float64) error
	UpdateFields(id, seriesID uint64, fields map[string]interface{}, pages []models.Page) error
	Update(ep *models.Episode) error
	SoftDelete(id uint64) error
	IncrementViews(id uint64) error
	CreatePages(pages []models.Page) error
	ReplacePages(episodeID uint64, pages []models.Page) error
	FindPagesByEpisodeID(episodeID uint64) ([]models.Page, error)
}

type episodeRepository struct{ db *gorm.DB }

func NewEpisodeRepository(db *gorm.DB) EpisodeRepository {
	return &episodeRepository{db: db}
}

func (r *episodeRepository) FindByID(id uint64) (*models.Episode, error) {
	var ep models.Episode
	err := r.db.Where("id = ? AND deleted_at IS NULL", id).Where(accountstate.EpisodeParentSQL("cnt_episodes")).First(&ep).Error
	if err != nil {
		return &ep, err
	}
	slice := []models.Episode{ep}
	r.fillPagesCount(slice)
	return &slice[0], nil
}

func (r *episodeRepository) FindBySeriesAndIdentifier(seriesID uint64, identifier string) (*models.Episode, error) {
	var ep models.Episode
	found := false
	// 1. Prioritaskan episode_number (contoh: "1", "2.5") agar URL /series/:id/:episode
	// tidak tertukar dengan ID episode lain di seri yang sama.
	if num, err := strconv.ParseFloat(identifier, 64); err == nil {
		if err := r.db.Where("series_id = ? AND episode_number = ? AND deleted_at IS NULL", seriesID, num).Where(accountstate.EpisodeParentSQL("cnt_episodes")).First(&ep).Error; err == nil {
			found = true
		}
	}
	// 2. Fallback cocokkan sebagai ID numerik episode.
	if !found {
		if id, err := strconv.ParseUint(identifier, 10, 64); err == nil {
			if err := r.db.Where("series_id = ? AND id = ? AND deleted_at IS NULL", seriesID, id).Where(accountstate.EpisodeParentSQL("cnt_episodes")).First(&ep).Error; err == nil {
				found = true
			}
		}
	}
	if !found {
		return nil, gorm.ErrRecordNotFound
	}
	slice := []models.Episode{ep}
	r.fillPagesCount(slice)
	return &slice[0], nil
}

func (r *episodeRepository) FindBySeriesID(seriesID uint64, page, perPage int) ([]models.Episode, int64, error) {
	if page < 1 {
		page = 1
	}
	if perPage < 1 {
		perPage = 20
	}
	var eps []models.Episode
	q := r.db.Model(&models.Episode{}).Where("series_id = ? AND deleted_at IS NULL", seriesID).Where(accountstate.EpisodeParentSQL("cnt_episodes"))
	offset := (page - 1) * perPage
	if err := q.Session(&gorm.Session{}).Order("episode_number ASC").Offset(offset).Limit(perPage).Find(&eps).Error; err != nil {
		return nil, 0, err
	}
	if page == 1 && len(eps) < perPage {
		r.fillPagesCount(eps)
		return eps, int64(len(eps)), nil
	}
	var total int64
	var wg sync.WaitGroup
	wg.Add(2)
	go func() {
		defer wg.Done()
		q.Session(&gorm.Session{}).Count(&total)
	}()
	go func() {
		defer wg.Done()
		r.fillPagesCount(eps)
	}()
	wg.Wait()
	return eps, total, nil
}

func (r *episodeRepository) FindPublishedBySeriesID(seriesID uint64, page, perPage int) ([]models.Episode, int64, error) {
	if page < 1 {
		page = 1
	}
	if perPage < 1 {
		perPage = 20
	}
	var eps []models.Episode
	q := r.db.Model(&models.Episode{}).
		Where("series_id = ? AND status = 'published' AND deleted_at IS NULL", seriesID)
	q = q.Where(accountstate.EpisodeParentSQL("cnt_episodes"))
	q = q.Where("(modern_source_type <> 'external_link' OR external_review_status = 'approved')")
	offset := (page - 1) * perPage
	if err := q.Session(&gorm.Session{}).Order("episode_number ASC").Offset(offset).Limit(perPage).Find(&eps).Error; err != nil {
		return nil, 0, err
	}
	if page == 1 && len(eps) < perPage {
		r.fillPagesCount(eps)
		return eps, int64(len(eps)), nil
	}
	var total int64
	var wg sync.WaitGroup
	wg.Add(2)
	go func() {
		defer wg.Done()
		q.Session(&gorm.Session{}).Count(&total)
	}()
	go func() {
		defer wg.Done()
		r.fillPagesCount(eps)
	}()
	wg.Wait()
	return eps, total, nil
}

// fillPagesCount mengisi PagesCount untuk seluruh halaman hasil dengan satu
// query agregat, bukan satu query per episode.
func (r *episodeRepository) fillPagesCount(eps []models.Episode) {
	if len(eps) == 0 {
		return
	}
	ids := make([]uint64, 0, len(eps))
	for _, e := range eps {
		ids = append(ids, e.ID)
	}

	type countRow struct {
		EpisodeID uint64 `gorm:"column:episode_id"`
		Total     int    `gorm:"column:total"`
	}
	rows := make([]countRow, 0, len(ids))
	if err := r.db.Table("cnt_pages").
		Select("episode_id, COUNT(*) AS total").
		Where("episode_id IN ?", ids).
		Group("episode_id").Scan(&rows).Error; err != nil {
		return // hitungan halaman hanya untuk tampilan; jangan gagalkan listing
	}

	byEpisode := make(map[uint64]int, len(rows))
	for _, row := range rows {
		byEpisode[row.EpisodeID] = row.Total
	}
	for i := range eps {
		eps[i].PagesCount = byEpisode[eps[i].ID]
	}

	// Daftar episode juga menampilkan jumlah komentar dan suka; keduanya
	// diisi di sini supaya setiap jalur listing ikut mendapatkannya.
	r.fillEngagementCounts(eps)
}

// fillEngagementCounts mengisi jumlah komentar dan jumlah suka untuk sekumpulan
// episode dalam dua query agregat. Sebelumnya angka ini hanya muncul satu per
// satu di endpoint lain, jadi daftar episode tidak bisa menampilkannya.
//
// Sama seperti fillPagesCount: kegagalan hitungan tidak boleh menggagalkan
// listing, jadi error diabaikan dan nilainya tetap nol.
func (r *episodeRepository) fillEngagementCounts(eps []models.Episode) {
	if len(eps) == 0 {
		return
	}
	ids := make([]uint64, 0, len(eps))
	for _, e := range eps {
		ids = append(ids, e.ID)
	}

	type countRow struct {
		EpisodeID uint64 `gorm:"column:episode_id"`
		Total     int64  `gorm:"column:total"`
	}

	comments := make([]countRow, 0, len(ids))
	if err := r.db.Table("soc_comments").
		Select("episode_id, COUNT(*) AS total").
		Where("episode_id IN ? AND deleted_at IS NULL", ids).
		Group("episode_id").Scan(&comments).Error; err == nil {
		byEpisode := make(map[uint64]int64, len(comments))
		for _, row := range comments {
			byEpisode[row.EpisodeID] = row.Total
		}
		for i := range eps {
			eps[i].CommentsCount = byEpisode[eps[i].ID]
		}
	}

	likes := make([]countRow, 0, len(ids))
	if err := r.db.Table("soc_episode_likes").
		Select("episode_id, COUNT(*) AS total").
		Where("episode_id IN ?", ids).
		Group("episode_id").Scan(&likes).Error; err == nil {
		byEpisode := make(map[uint64]int64, len(likes))
		for _, row := range likes {
			byEpisode[row.EpisodeID] = row.Total
		}
		for i := range eps {
			eps[i].LikesCount = byEpisode[eps[i].ID]
		}
	}
}

var ErrEpisodeNumberConflict = errors.New("episode number already exists")

func episodeWriteError(err error) error {
	var pgErr *pgconn.PgError
	if errors.As(err, &pgErr) && pgErr.Code == "23505" && pgErr.ConstraintName == "cnt_episodes_series_id_episode_number_key" {
		return ErrEpisodeNumberConflict
	}
	return err
}

func lockEpisodeSeries(tx *gorm.DB, seriesID uint64) error {
	var series models.Series
	return tx.Select("id").Clauses(clause.Locking{Strength: "UPDATE"}).Where("id = ? AND deleted_at IS NULL", seriesID).First(&series).Error
}

func (r *episodeRepository) Create(ep *models.Episode) error {
	number := ep.EpisodeNumber
	return r.CreateWithNumber(ep, &number)
}

// Lock the parent before choosing a number, including retained soft-deleted rows.
func (r *episodeRepository) CreateWithNumber(ep *models.Episode, number *float64) error {
	return episodeWriteError(r.db.Transaction(func(tx *gorm.DB) error {
		if err := lockEpisodeSeries(tx, ep.SeriesID); err != nil {
			return err
		}
		if number == nil {
			// Agregat SENGAJA tanpa filter deleted_at: index unik
			// cnt_episodes_series_id_episode_number_key berlaku penuh
			// (series_id, episode_number), termasuk baris soft-delete yang
			// masih tersimpan. Bila MAX melewati baris terhapus, nomor yang
			// sama akan dipakai ulang dan INSERT melanggar index unik.
			// Nomor episode yang sudah dihapus tetap terpakai selamanya;
			// "melompat" setelah penghapusan adalah perilaku yang benar.
			var maximum float64
			if err := tx.Model(&models.Episode{}).
				Select("COALESCE(MAX(episode_number), 0)").
				Where("series_id = ?", ep.SeriesID).
				Scan(&maximum).Error; err != nil {
				return err
			}
			ep.EpisodeNumber = maximum + 1
		} else {
			ep.EpisodeNumber = *number
		}
		if err := tx.Omit(clause.Associations).Create(ep).Error; err != nil {
			return err
		}
		if len(ep.Pages) > 0 {
			for i := range ep.Pages {
				ep.Pages[i].EpisodeID = ep.ID
			}
			return tx.Create(&ep.Pages).Error
		}
		return nil
	}))
}

// Only supplied fields are updated; counters and loaded associations stay intact.
func (r *episodeRepository) UpdateFields(id, seriesID uint64, fields map[string]interface{}, pages []models.Page) error {
	return episodeWriteError(r.db.Transaction(func(tx *gorm.DB) error {
		if err := lockEpisodeSeries(tx, seriesID); err != nil {
			return err
		}
		if fields["status"] == "published" {
			fields["published_at"] = gorm.Expr("CASE WHEN status <> 'published' OR published_at IS NULL THEN NOW() ELSE published_at END")
		}
		query := tx.Model(&models.Episode{}).Where("id = ? AND series_id = ? AND deleted_at IS NULL", id, seriesID)
		_, externalWrite := fields["_external_expected_revision"]
		if expected, ok := fields["_external_expected_revision"]; ok {
			query = query.Where("external_revision = ?", expected)
			delete(fields, "_external_expected_revision")
			// A source round-trip back to native must also invalidate native
			// editors opened before the switch. Increment the current DB value
			// so a concurrent native save cannot be overwritten with a stale one.
			fields["modern_revision"] = gorm.Expr("modern_revision + 1")
		}
		if fields["status"] == "published" {
			query = query.Where("(modern_source_type <> 'external_link' OR external_review_status = 'approved')")
		}
		result := query.Updates(fields)
		if result.Error != nil {
			return result.Error
		}
		if result.RowsAffected == 0 {
			if externalWrite {
				return ErrExternalRevisionConflict
			}
			return gorm.ErrRecordNotFound
		}
		if pages != nil {
			if err := tx.Where("episode_id = ?", id).Delete(&models.Page{}).Error; err != nil {
				return err
			}
			if len(pages) > 0 {
				for i := range pages {
					pages[i].EpisodeID = id
				}
				return tx.Create(&pages).Error
			}
		}
		return nil
	}))
}

func (r *episodeRepository) Update(ep *models.Episode) error {
	return r.UpdateFields(ep.ID, ep.SeriesID, map[string]interface{}{
		"title": ep.Title, "episode_number": ep.EpisodeNumber, "price_coins": ep.PriceCoins,
		"status": ep.Status, "au_script": ep.AuScript, "music_url": ep.MusicURL, "music_title": ep.MusicTitle,
	}, nil)
}

func (r *episodeRepository) SoftDelete(id uint64) error {
	return r.db.Model(&models.Episode{}).Where("id = ?", id).
		Update("deleted_at", gorm.Expr("NOW()")).Error
}

func (r *episodeRepository) IncrementViews(id uint64) error {
	return r.db.Transaction(func(tx *gorm.DB) error {
		if err := tx.Model(&models.Episode{}).Where("id = ?", id).
			UpdateColumn("total_views", gorm.Expr("total_views + 1")).Error; err != nil {
			return err
		}
		return tx.Exec(`
			UPDATE cnt_series
			SET total_views = total_views + 1
			WHERE id = (SELECT series_id FROM cnt_episodes WHERE id = ?)`, id).Error
	})
}

func (r *episodeRepository) CreatePages(pages []models.Page) error {
	return r.db.Create(&pages).Error
}

func (r *episodeRepository) ReplacePages(episodeID uint64, pages []models.Page) error {
	return r.db.Transaction(func(tx *gorm.DB) error {
		if err := tx.Where("episode_id = ?", episodeID).Delete(&models.Page{}).Error; err != nil {
			return err
		}
		return tx.Create(&pages).Error
	})
}

func (r *episodeRepository) FindPagesByEpisodeID(episodeID uint64) ([]models.Page, error) {
	var pages []models.Page
	err := r.db.Where("episode_id = ?", episodeID).Order("page_number ASC").Find(&pages).Error
	return pages, err
}
