package repositories

import (
	"aureader/backend/models"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
	"time"
)

var ErrAIConflict = errors.New("AI revision conflict")
var ErrAIQuota = errors.New("AI daily quota exhausted")
var ErrAIActiveJob = errors.New("AI job already active")

type AICanvasSnapshot struct {
	Series  models.Series             `json:"series"`
	Episode models.Episode            `json:"episode"`
	Panels  []models.ClassicPanel     `json:"panels"`
	Pages   []models.Page             `json:"pages"`
	Cast    []models.ClassicCharacter `json:"cast"`
}

// Fingerprint includes source data and render state, never engagement counters.
// Legacy mutations are therefore detected without trusting invalidation hooks.
func (s *AICanvasSnapshot) Fingerprint() string {
	type panel struct {
		ID                                             uint64
		UID                                            string
		Position                                       int
		Source, Mode, Skin, Hash, RenderedHash, Status string
		Doc                                            json.RawMessage
		Render                                         *string
	}
	type page struct {
		ID       uint64
		Position int
		Image    string
	}
	ps := make([]panel, 0, len(s.Panels))
	pages := make([]page, 0, len(s.Pages))
	for _, p := range s.Panels {
		ps = append(ps, panel{p.ID, p.PanelUID, p.Position, p.SourceKind, p.Mode, p.Skin, p.DocHash, p.RenderedDocHash, p.RenderStatus, p.DocJSON, p.RenderR2Key})
	}
	for _, p := range s.Pages {
		pages = append(pages, page{p.ID, p.PageNumber, p.ImageURL})
	}
	raw, _ := json.Marshal(map[string]any{"series_id": s.Series.ID, "episode_id": s.Episode.ID, "series_title": s.Series.Title, "episode_title": s.Episode.Title, "episode_number": s.Episode.EpisodeNumber, "synopsis": s.Series.Synopsis, "type": s.Series.AuType, "source": s.Episode.ModernSourceType, "revision": s.Episode.ModernRevision, "external_revision": s.Episode.ExternalRevision, "external_url": s.Episode.ExternalURL, "external_normalized": s.Episode.ExternalURLNormalized, "draft": s.Episode.ModernDraft, "published": s.Episode.ModernPublished, "legacy": s.Episode.AuScript, "phone": s.Series.PhoneConfig, "characters": s.Series.Characters, "settings": s.Episode.ClassicSettings, "ratio": s.Episode.ClassicAspectRatio, "panels": ps, "pages": pages, "cast": s.Cast})
	sum := sha256.Sum256(raw)
	return hex.EncodeToString(sum[:])
}

type AIStudioRepository struct{ db *gorm.DB }

func NewAIStudioRepository(db *gorm.DB) *AIStudioRepository { return &AIStudioRepository{db: db} }
func (r *AIStudioRepository) DB() *gorm.DB                  { return r.db }

func (r *AIStudioRepository) OwnedSeries(ctx context.Context, author, series uint64) (*models.Series, error) {
	var out models.Series
	err := r.db.WithContext(ctx).Preload("Author").Where("id = ? AND author_id = ? AND deleted_at IS NULL", series, author).First(&out).Error
	return &out, err
}
func loadAICanvas(tx *gorm.DB, author, episode uint64, locked bool) (*AICanvasSnapshot, error) {
	if locked {
		if err := lockAIAccount(tx, author); err != nil {
			return nil, err
		}
	}
	var ep models.Episode
	if err := tx.Where("id = ? AND deleted_at IS NULL", episode).First(&ep).Error; err != nil {
		return nil, err
	}
	seriesQ := tx.Preload("Author").Where("id = ? AND author_id = ? AND deleted_at IS NULL", ep.SeriesID, author)
	if locked {
		seriesQ = seriesQ.Clauses(clause.Locking{Strength: "UPDATE"})
	}
	var series models.Series
	if err := seriesQ.First(&series).Error; err != nil {
		return nil, err
	}
	epQ := tx.Where("id = ? AND series_id = ? AND deleted_at IS NULL", episode, series.ID)
	if locked {
		epQ = epQ.Clauses(clause.Locking{Strength: "UPDATE"})
	}
	if err := epQ.First(&ep).Error; err != nil {
		return nil, err
	}
	out := &AICanvasSnapshot{Series: series, Episode: ep, Panels: []models.ClassicPanel{}, Pages: []models.Page{}, Cast: []models.ClassicCharacter{}}
	if series.AuType == "classic" {
		if locked {
			if err := adoptClassicPagesLocked(tx, episode); err != nil {
				return nil, err
			}
		}
		panelsQ := tx.Where("episode_id = ?", episode).Order("position ASC, id ASC")
		if locked {
			panelsQ = panelsQ.Clauses(clause.Locking{Strength: "UPDATE"})
		}
		if err := panelsQ.Find(&out.Panels).Error; err != nil {
			return nil, err
		}
		pagesQ := tx.Where("episode_id = ?", episode).Order("page_number ASC, id ASC")
		if locked {
			pagesQ = pagesQ.Clauses(clause.Locking{Strength: "UPDATE"})
		}
		if err := pagesQ.Find(&out.Pages).Error; err != nil {
			return nil, err
		}
		castQ := tx.Where("series_id = ?", series.ID).Order("sort_order ASC, id ASC")
		if locked {
			castQ = castQ.Clauses(clause.Locking{Strength: "SHARE"})
		}
		if err := castQ.Find(&out.Cast).Error; err != nil {
			return nil, err
		}
	}
	return out, nil
}
func (r *AIStudioRepository) Canvas(ctx context.Context, author, episode uint64) (*AICanvasSnapshot, error) {
	var out *AICanvasSnapshot
	err := r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var err error
		out, err = loadAICanvas(tx, author, episode, true)
		return err
	})
	return out, err
}
func (r *AIStudioRepository) Earlier(ctx context.Context, series uint64, number float64) ([]models.Episode, error) {
	var out []models.Episode
	err := r.db.WithContext(ctx).Where("series_id = ? AND episode_number < ? AND deleted_at IS NULL", series, number).Order("episode_number ASC, id ASC").Limit(500).Find(&out).Error
	return out, err
}
func (r *AIStudioRepository) Rows(ctx context.Context, author, series, episode uint64) (*models.AISeriesMemory, *models.AIEpisodeSession, error) {
	m := models.AISeriesMemory{SeriesID: series, AuthorID: author, Revision: 1}
	s := models.AIEpisodeSession{EpisodeID: episode, SeriesID: series, AuthorID: author, Revision: 1, Stage: "brainstorm"}
	tx := r.db.WithContext(ctx)
	if err := tx.Clauses(clause.OnConflict{DoNothing: true}).Create(&m).Error; err != nil {
		return nil, nil, err
	}
	if err := tx.Where("series_id = ? AND author_id = ?", series, author).First(&m).Error; err != nil {
		return nil, nil, err
	}
	if err := tx.Clauses(clause.OnConflict{DoNothing: true}).Create(&s).Error; err != nil {
		return nil, nil, err
	}
	if err := tx.Where("episode_id = ? AND series_id = ? AND author_id = ?", episode, series, author).First(&s).Error; err != nil {
		return nil, nil, err
	}
	return &m, &s, nil
}
func (r *AIStudioRepository) MemoryRows(ctx context.Context, author, series uint64) ([]models.AIEpisodeMemory, error) {
	var out []models.AIEpisodeMemory
	err := r.db.WithContext(ctx).Where("series_id = ? AND author_id = ?", series, author).Find(&out).Error
	return out, err
}
func (r *AIStudioRepository) SaveMemory(ctx context.Context, author, series uint64, expected int64, ref string) error {
	return r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := lockAIOwnedSeries(tx, author, series); err != nil {
			return err
		}
		q := tx.Model(&models.AISeriesMemory{}).Where("series_id = ? AND author_id = ? AND revision = ?", series, author, expected).Updates(map[string]any{"payload_ref": ref, "revision": expected + 1})
		if q.Error != nil {
			return q.Error
		}
		if q.RowsAffected != 1 {
			return ErrAIConflict
		}
		return nil
	})
}
func (r *AIStudioRepository) SaveSession(ctx context.Context, s *models.AIEpisodeSession, expected int64) error {
	err := r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := lockAIOwnedIdentity(tx, s.AuthorID, s.SeriesID, s.EpisodeID); err != nil {
			return err
		}
		q := tx.Model(&models.AIEpisodeSession{}).Where("episode_id = ? AND series_id = ? AND author_id = ? AND revision = ?", s.EpisodeID, s.SeriesID, s.AuthorID, expected).Updates(map[string]any{"payload_ref": s.PayloadRef, "stage": s.Stage, "revision": expected + 1, "last_apply_id": s.LastApplyID})
		if q.Error != nil {
			return q.Error
		}
		if q.RowsAffected != 1 {
			return ErrAIConflict
		}
		return nil
	})
	if err == nil {
		s.Revision = expected + 1
	}
	return err
}
func (r *AIStudioRepository) SaveRecap(ctx context.Context, author, series, episode uint64, expectedHash string, recap *models.AIEpisodeMemory) error {
	return r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		snap, err := loadAICanvas(tx, author, episode, true)
		if err != nil {
			return err
		}
		if snap.Series.ID != series || snap.Fingerprint() != expectedHash {
			return ErrAIConflict
		}
		recap.AuthorID, recap.SeriesID, recap.EpisodeID = author, series, episode
		if err := tx.Clauses(clause.OnConflict{Columns: []clause.Column{{Name: "episode_id"}}, DoUpdates: clause.AssignmentColumns([]string{"source_hash", "source_kind", "summary", "tail_text", "quality", "confirmed", "payload_ref", "updated_at"})}).Create(recap).Error; err != nil {
			return err
		}
		return tx.Model(&models.AISeriesMemory{}).Where("series_id = ? AND author_id = ?", series, author).Updates(map[string]any{"revision": gorm.Expr("revision + 1"), "updated_at": time.Now().UTC()}).Error
	})
}

type AIQuotaLimits struct{ ChatFree, ChatPro, ApplyFree, ApplyPro, DigestFree, DigestPro int }

func (l AIQuotaLimits) Limit(bucket string, pro bool) int {
	switch bucket {
	case "chat":
		if pro {
			return l.ChatPro
		}
		return l.ChatFree
	case "apply":
		if pro {
			return l.ApplyPro
		}
		return l.ApplyFree
	case "digest":
		if pro {
			return l.DigestPro
		}
		return l.DigestFree
	}
	return 0
}
func (r *AIStudioRepository) Quota(ctx context.Context, author uint64, day time.Time) (map[string]int, error) {
	var rows []models.AIQuotaDay
	out := map[string]int{}
	err := r.db.WithContext(ctx).Where("author_id = ? AND day = ?", author, day).Find(&rows).Error
	for _, row := range rows {
		out[row.Bucket] = row.Used
	}
	return out, err
}

// Lock the account before owned works, matching erasure/moderation and ensuring
// later AI row FK checks never introduce the opposite User/Series lock order.
func lockAIAccount(tx *gorm.DB, author uint64) error {
	var user models.User
	if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).Where("id = ? AND deleted_at IS NULL", author).First(&user).Error; err != nil {
		return err
	}
	if user.IsRestricted(time.Now()) {
		return gorm.ErrRecordNotFound
	}
	return nil
}

func lockAIOwnedSeries(tx *gorm.DB, author, series uint64) error {
	if err := lockAIAccount(tx, author); err != nil {
		return err
	}
	var parent models.Series
	return tx.Select("id").Clauses(clause.Locking{Strength: "UPDATE"}).Where("id = ? AND author_id = ? AND deleted_at IS NULL", series, author).First(&parent).Error
}

// Every AI identity path shares User -> Series -> Episode, including attachment
// admission and digest-cache reuse which acquire their own user row again later.
func lockAIOwnedIdentity(tx *gorm.DB, author, series, episode uint64) error {
	if err := lockAIOwnedSeries(tx, author, series); err != nil {
		return err
	}
	var child models.Episode
	return tx.Select("id").Clauses(clause.Locking{Strength: "UPDATE"}).Where("id = ? AND series_id = ? AND deleted_at IS NULL", episode, series).First(&child).Error
}
func (r *AIStudioRepository) Reserve(ctx context.Context, job *models.AIJob, limits AIQuotaLimits) (*models.AIJob, bool, error) {
	out := *job
	created := false
	err := r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := lockAIOwnedIdentity(tx, job.AuthorID, job.SeriesID, job.EpisodeID); err != nil {
			return err
		}
		var user models.User
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).Where("id = ? AND deleted_at IS NULL", job.AuthorID).First(&user).Error; err != nil {
			return err
		}
		err := tx.Where("author_id = ? AND request_id = ?", job.AuthorID, job.RequestID).First(&out).Error
		if err == nil {
			if out.RequestHash != job.RequestHash || out.EpisodeID != job.EpisodeID || out.Action != job.Action {
				return ErrAIConflict
			}
			return nil
		}
		if !errors.Is(err, gorm.ErrRecordNotFound) {
			return err
		}
		var active int64
		if err := tx.Model(&models.AIJob{}).Where("author_id = ? AND status IN ?", job.AuthorID, []string{"queued", "running"}).Count(&active).Error; err != nil {
			return err
		}
		if active > 0 {
			return ErrAIActiveJob
		}
		quota := models.AIQuotaDay{AuthorID: job.AuthorID, Day: job.QuotaDay, Bucket: job.Bucket}
		if err := tx.Clauses(clause.OnConflict{DoNothing: true}).Create(&quota).Error; err != nil {
			return err
		}
		if err := tx.Where("author_id = ? AND day = ? AND bucket = ?", job.AuthorID, job.QuotaDay, job.Bucket).First(&quota).Error; err != nil {
			return err
		}
		if quota.Used >= limits.Limit(job.Bucket, user.IsAuthorPro()) {
			return ErrAIQuota
		}
		if err := tx.Model(&models.AIQuotaDay{}).Where("author_id = ? AND day = ? AND bucket = ?", job.AuthorID, job.QuotaDay, job.Bucket).UpdateColumn("used", gorm.Expr("used + 1")).Error; err != nil {
			return err
		}
		out = *job
		if err := tx.Create(&out).Error; err != nil {
			return err
		}
		created = true
		return nil
	})
	return &out, created, err
}
func (r *AIStudioRepository) Job(ctx context.Context, author, episode uint64, id string) (*models.AIJob, error) {
	var out models.AIJob
	err := r.db.WithContext(ctx).Where("id = ? AND author_id = ? AND episode_id = ?", id, author, episode).First(&out).Error
	return &out, err
}
func (r *AIStudioRepository) JobByRequest(ctx context.Context, author, episode uint64, requestID string) (*models.AIJob, error) {
	var out models.AIJob
	err := r.db.WithContext(ctx).Select("ai_generation_logs.*").
		Joins("JOIN cnt_episodes e ON e.id = ai_generation_logs.episode_id AND e.series_id = ai_generation_logs.series_id").
		Joins("JOIN cnt_series s ON s.id = e.series_id").
		Where("ai_generation_logs.request_id = ? AND ai_generation_logs.author_id = ? AND ai_generation_logs.episode_id = ? AND s.author_id = ? AND e.deleted_at IS NULL AND s.deleted_at IS NULL", requestID, author, episode, author).
		First(&out).Error
	return &out, err
}
func (r *AIStudioRepository) ActiveJob(ctx context.Context, author, episode uint64) *models.AIJob {
	var out models.AIJob
	if r.db.WithContext(ctx).Where("author_id = ? AND episode_id = ? AND status IN ?", author, episode, []string{"queued", "running"}).Order("created_at DESC, id DESC").First(&out).Error != nil {
		return nil
	}
	return &out
}
func (r *AIStudioRepository) Claim(ctx context.Context, now time.Time) (*models.AIJob, error) {
	// A lost running lease is terminal: silently repeating a paid request after a
	// process crash could charge twice. Author may explicitly create a new job.
	var expired []models.AIJob
	if err := r.db.WithContext(ctx).Where("status = ? AND lease_until < ?", "running", now).Limit(100).Find(&expired).Error; err != nil {
		return nil, err
	}
	for _, job := range expired {
		job.Status, job.ErrorCode = "failed", "provider_timeout"
		job.Message = "Proses AI terputus. Draf tetap aman dan kuota dikembalikan. Coba lagi bila diperlukan."
		if err := r.Finish(ctx, &job); err != nil && !errors.Is(err, ErrAIConflict) {
			return nil, err
		}
	}
	var out models.AIJob
	err := r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE", Options: "SKIP LOCKED"}).Where("status = ?", "queued").Order("created_at ASC, id ASC").First(&out).Error; err != nil {
			return err
		}
		until := now.Add(3 * time.Minute)
		return tx.Model(&models.AIJob{}).Where("id = ? AND status = ?", out.ID, "queued").Updates(map[string]any{"status": "running", "lease_until": until, "started_at": now}).Error
	})
	out.Status = "running"
	return &out, err
}
func (r *AIStudioRepository) Finish(ctx context.Context, job *models.AIJob) error {
	if job.Status != "failed" && job.Status != "succeeded" {
		return ErrAIConflict
	}
	return r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var current models.AIJob
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).Where("id = ? AND status = ?", job.ID, "running").First(&current).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return ErrAIConflict
			}
			return err
		}
		if err := tx.Model(&models.AIJob{}).Where("id = ? AND status = ?", job.ID, "running").Updates(map[string]any{"status": job.Status, "result_ref": job.ResultRef, "error_code": job.ErrorCode, "message": job.Message, "input_tokens": job.InputTokens, "output_tokens": job.OutputTokens, "model": job.Model, "provider_request_id": job.ProviderRequestID, "finished_at": time.Now().UTC(), "lease_until": nil}).Error; err != nil {
			return err
		}
		if job.Status == "failed" {
			// The terminal transition and refund commit together. Concurrent worker,
			// lease recovery, and completion calls can release this reservation once.
			return tx.Model(&models.AIQuotaDay{}).Where("author_id = ? AND day = ? AND bucket = ?", current.AuthorID, current.QuotaDay, current.Bucket).UpdateColumn("used", gorm.Expr("GREATEST(used - 1, 0)")).Error
		}
		return nil
	})
}
func (r *AIStudioRepository) Cancel(ctx context.Context, author, episode uint64, id string) error {
	return r.db.WithContext(ctx).Model(&models.AIJob{}).Where("id = ? AND author_id = ? AND episode_id = ? AND status IN ?", id, author, episode, []string{"queued", "running"}).Updates(map[string]any{"status": "cancelled", "message": "Proses dibatalkan. Tidak ada perubahan pada kanvas. Kuota permintaan yang sudah dicadangkan tetap terpakai.", "finished_at": time.Now().UTC()}).Error
}
func (r *AIStudioRepository) Attachment(ctx context.Context, author, series uint64, id string) (*models.AIAttachment, error) {
	var out models.AIAttachment
	err := r.db.WithContext(ctx).Where("id = ? AND author_id = ? AND series_id = ? AND expires_at > ?", id, author, series, time.Now().UTC()).First(&out).Error
	return &out, err
}
func (r *AIStudioRepository) SaveAttachment(ctx context.Context, a *models.AIAttachment) error {
	return r.db.WithContext(ctx).Create(a).Error
}
