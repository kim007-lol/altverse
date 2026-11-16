package repositories

import (
	"context"
	"errors"
	"sync"
	"time"

	"aureader/backend/models"
	"aureader/backend/pkg/r2"

	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

// MediaObjectRepository manages reference-counted R2 objects for SHA-256 dedup
// and grace-period garbage collection.
type MediaObjectRepository interface {
	FindActiveBySHA256(ctx context.Context, sha256Hex string) (*models.SysMediaObject, error)
	FindByKey(ctx context.Context, r2Key string) (*models.SysMediaObject, error)
	RegisterOrIncrement(ctx context.Context, obj *models.SysMediaObject) (*models.SysMediaObject, error)
	IncrementRefByKey(ctx context.Context, r2Key string) error
	ReleaseRef(ctx context.Context, r2Key string, grace time.Duration) (newRefCount int, pendingGC bool, err error)
	ListDueGC(ctx context.Context, before time.Time, limit int) ([]models.SysMediaObject, error)
	MarkDeleted(ctx context.Context, r2Key string) error
}

type gormMediaObjectRepository struct {
	db *gorm.DB
}

// NewMediaObjectRepository constructs a PostgreSQL-backed MediaObjectRepository.
func NewMediaObjectRepository(db *gorm.DB) MediaObjectRepository {
	return &gormMediaObjectRepository{db: db}
}

func (r *gormMediaObjectRepository) FindActiveBySHA256(ctx context.Context, sha256Hex string) (*models.SysMediaObject, error) {
	if r.db == nil || sha256Hex == "" {
		return nil, nil
	}
	var obj models.SysMediaObject
	err := r.db.WithContext(ctx).
		Where("sha256 = ? AND status = ?", sha256Hex, models.MediaStatusActive).
		Order("id ASC").
		First(&obj).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	return &obj, nil
}

func (r *gormMediaObjectRepository) FindByKey(ctx context.Context, r2Key string) (*models.SysMediaObject, error) {
	if r.db == nil || r2Key == "" {
		return nil, nil
	}
	var obj models.SysMediaObject
	err := r.db.WithContext(ctx).Where("r2_key = ?", r2Key).First(&obj).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	return &obj, nil
}

func (r *gormMediaObjectRepository) RegisterOrIncrement(ctx context.Context, obj *models.SysMediaObject) (*models.SysMediaObject, error) {
	if r.db == nil || obj == nil || obj.R2Key == "" {
		return obj, nil
	}
	var out *models.SysMediaObject
	err := r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if obj.SHA256 != "" {
			var existing models.SysMediaObject
			err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).
				Where("sha256 = ? AND status = ?", obj.SHA256, models.MediaStatusActive).
				Order("id ASC").
				First(&existing).Error
			if err == nil {
				if err := tx.Model(&models.SysMediaObject{}).
					Where("id = ?", existing.ID).
					Updates(map[string]interface{}{
						"ref_count":   gorm.Expr("ref_count + 1"),
						"status":      models.MediaStatusActive,
						"grace_until": nil,
						"updated_at":  time.Now().UTC(),
					}).Error; err != nil {
					return err
				}
				existing.RefCount++
				existing.GraceUntil = nil
				out = &existing
				return nil
			} else if !errors.Is(err, gorm.ErrRecordNotFound) {
				return err
			}
		}

		toSave := *obj
		toSave.Status = models.MediaStatusActive
		if toSave.RefCount <= 0 {
			toSave.RefCount = 1
		}
		toSave.GraceUntil = nil

		if err := tx.Clauses(clause.OnConflict{
			Columns: []clause.Column{{Name: "r2_key"}},
			DoUpdates: clause.Assignments(map[string]interface{}{
				"ref_count":   gorm.Expr("sys_media_objects.ref_count + 1"),
				"status":      models.MediaStatusActive,
				"grace_until": nil,
				"updated_at":  time.Now().UTC(),
			}),
		}).Create(&toSave).Error; err != nil {
			return err
		}
		var reloaded models.SysMediaObject
		if err := tx.Where("r2_key = ?", toSave.R2Key).First(&reloaded).Error; err == nil {
			out = &reloaded
		} else {
			out = &toSave
		}
		return nil
	})
	return out, err
}

func (r *gormMediaObjectRepository) IncrementRefByKey(ctx context.Context, r2Key string) error {
	if r.db == nil || r2Key == "" {
		return nil
	}
	return r.db.WithContext(ctx).Model(&models.SysMediaObject{}).
		Where("r2_key = ?", r2Key).
		Updates(map[string]interface{}{
			"ref_count":   gorm.Expr("ref_count + 1"),
			"status":      models.MediaStatusActive,
			"grace_until": nil,
			"updated_at":  time.Now().UTC(),
		}).Error
}

func (r *gormMediaObjectRepository) ReleaseRef(ctx context.Context, r2Key string, grace time.Duration) (int, bool, error) {
	if r.db == nil || r2Key == "" {
		return 0, false, nil
	}
	if grace <= 0 {
		grace = 24 * time.Hour
	}
	graceUntil := time.Now().UTC().Add(grace)
	type releaseResult struct {
		RefCount int
		Status   string
	}
	var res releaseResult
	tx := r.db.WithContext(ctx).Raw(`
		UPDATE sys_media_objects
		SET ref_count = GREATEST(ref_count - 1, 0),
		    status = CASE WHEN ref_count - 1 <= 0 THEN 'pending_gc' ELSE 'active' END,
		    grace_until = CASE WHEN ref_count - 1 <= 0 THEN ? ELSE NULL END,
		    updated_at = NOW()
		WHERE r2_key = ? AND status <> 'deleted'
		RETURNING ref_count, status
	`, graceUntil, r2Key).Scan(&res)
	if tx.Error != nil {
		return 0, false, tx.Error
	}
	if tx.RowsAffected == 0 {
		return 0, false, nil
	}
	return res.RefCount, res.Status == models.MediaStatusPendingGC, nil
}

func (r *gormMediaObjectRepository) ListDueGC(ctx context.Context, before time.Time, limit int) ([]models.SysMediaObject, error) {
	if r.db == nil {
		return nil, nil
	}
	if limit <= 0 || limit > 500 {
		limit = 100
	}
	var items []models.SysMediaObject
	err := r.db.WithContext(ctx).
		Where("status = ? AND ref_count <= 0 AND grace_until IS NOT NULL AND grace_until <= ?", models.MediaStatusPendingGC, before.UTC()).
		Order("grace_until ASC, id ASC").
		Limit(limit).
		Find(&items).Error
	return items, err
}

func (r *gormMediaObjectRepository) MarkDeleted(ctx context.Context, r2Key string) error {
	if r.db == nil || r2Key == "" {
		return nil
	}
	return r.db.WithContext(ctx).Model(&models.SysMediaObject{}).
		Where("r2_key = ? AND status = ? AND ref_count <= 0", r2Key, models.MediaStatusPendingGC).
		Updates(map[string]interface{}{
			"status":     models.MediaStatusDeleted,
			"updated_at": time.Now().UTC(),
		}).Error
}

// NewR2MediaDedupAdapter adapts MediaObjectRepository to pkg/r2.MediaDedupRegistry.
func NewR2MediaDedupAdapter(repo MediaObjectRepository) r2.MediaDedupRegistry {
	if repo == nil {
		return nil
	}
	return &mediaDedupAdapter{repo: repo}
}

type mediaDedupAdapter struct {
	repo MediaObjectRepository
}

func (a *mediaDedupAdapter) FindActiveBySHA256(ctx context.Context, sha256Hex string) (*r2.MediaRecord, error) {
	obj, err := a.repo.FindActiveBySHA256(ctx, sha256Hex)
	if err != nil || obj == nil {
		return nil, err
	}
	return toR2MediaRecord(obj), nil
}

func (a *mediaDedupAdapter) RegisterOrIncrement(ctx context.Context, rec r2.MediaRecord) (*r2.MediaRecord, error) {
	obj, err := a.repo.RegisterOrIncrement(ctx, &models.SysMediaObject{
		R2Key:    rec.R2Key,
		SHA256:   rec.SHA256,
		MIME:     rec.MIME,
		ByteSize: rec.ByteSize,
		Width:    rec.Width,
		Height:   rec.Height,
		RefCount: rec.RefCount,
		Status:   rec.Status,
	})
	if err != nil || obj == nil {
		return nil, err
	}
	return toR2MediaRecord(obj), nil
}

func toR2MediaRecord(obj *models.SysMediaObject) *r2.MediaRecord {
	return &r2.MediaRecord{
		R2Key:    obj.R2Key,
		SHA256:   obj.SHA256,
		MIME:     obj.MIME,
		ByteSize: obj.ByteSize,
		Width:    obj.Width,
		Height:   obj.Height,
		RefCount: obj.RefCount,
		Status:   obj.Status,
	}
}

// InMemoryMediaObjectRepository provides a thread-safe in-memory store for tests.
type InMemoryMediaObjectRepository struct {
	mu      sync.Mutex
	byKey   map[string]*models.SysMediaObject
	bySHA25 map[string]string
	seq     uint64
}

// NewInMemoryMediaObjectRepository constructs a test-friendly repository.
func NewInMemoryMediaObjectRepository() *InMemoryMediaObjectRepository {
	return &InMemoryMediaObjectRepository{
		byKey:   make(map[string]*models.SysMediaObject),
		bySHA25: make(map[string]string),
	}
}

func cloneMediaObject(obj *models.SysMediaObject) *models.SysMediaObject {
	if obj == nil {
		return nil
	}
	cp := *obj
	if obj.GraceUntil != nil {
		t := *obj.GraceUntil
		cp.GraceUntil = &t
	}
	return &cp
}

func (m *InMemoryMediaObjectRepository) FindActiveBySHA256(_ context.Context, sha256Hex string) (*models.SysMediaObject, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	key, ok := m.bySHA25[sha256Hex]
	if !ok {
		return nil, nil
	}
	row, ok := m.byKey[key]
	if !ok || row.Status != models.MediaStatusActive {
		return nil, nil
	}
	return cloneMediaObject(row), nil
}

func (m *InMemoryMediaObjectRepository) FindByKey(_ context.Context, r2Key string) (*models.SysMediaObject, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	row, ok := m.byKey[r2Key]
	if !ok {
		return nil, nil
	}
	return cloneMediaObject(row), nil
}

func (m *InMemoryMediaObjectRepository) RegisterOrIncrement(_ context.Context, obj *models.SysMediaObject) (*models.SysMediaObject, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if obj == nil || obj.R2Key == "" {
		return obj, nil
	}
	if obj.SHA256 != "" {
		if existingKey, ok := m.bySHA25[obj.SHA256]; ok {
			if existing, ok := m.byKey[existingKey]; ok && existing.Status == models.MediaStatusActive {
				existing.RefCount++
				existing.GraceUntil = nil
				existing.UpdatedAt = time.Now().UTC()
				return cloneMediaObject(existing), nil
			}
		}
	}
	if existing, ok := m.byKey[obj.R2Key]; ok {
		existing.RefCount++
		existing.Status = models.MediaStatusActive
		existing.GraceUntil = nil
		existing.UpdatedAt = time.Now().UTC()
		if existing.SHA256 != "" {
			m.bySHA25[existing.SHA256] = existing.R2Key
		}
		return cloneMediaObject(existing), nil
	}
	m.seq++
	cp := *obj
	cp.ID = m.seq
	cp.Status = models.MediaStatusActive
	if cp.RefCount <= 0 {
		cp.RefCount = 1
	}
	cp.GraceUntil = nil
	cp.CreatedAt = time.Now().UTC()
	cp.UpdatedAt = cp.CreatedAt
	m.byKey[cp.R2Key] = &cp
	if cp.SHA256 != "" {
		m.bySHA25[cp.SHA256] = cp.R2Key
	}
	return cloneMediaObject(&cp), nil
}

func (m *InMemoryMediaObjectRepository) IncrementRefByKey(_ context.Context, r2Key string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if row, ok := m.byKey[r2Key]; ok {
		row.RefCount++
		row.Status = models.MediaStatusActive
		row.GraceUntil = nil
		row.UpdatedAt = time.Now().UTC()
		if row.SHA256 != "" {
			m.bySHA25[row.SHA256] = row.R2Key
		}
	}
	return nil
}

func (m *InMemoryMediaObjectRepository) ReleaseRef(_ context.Context, r2Key string, grace time.Duration) (int, bool, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	row, ok := m.byKey[r2Key]
	if !ok || row.Status == models.MediaStatusDeleted {
		return 0, false, nil
	}
	if row.RefCount > 0 {
		row.RefCount--
	}
	if row.RefCount <= 0 {
		row.RefCount = 0
		row.Status = models.MediaStatusPendingGC
		t := time.Now().UTC().Add(grace)
		row.GraceUntil = &t
		row.UpdatedAt = time.Now().UTC()
		return 0, true, nil
	}
	row.Status = models.MediaStatusActive
	row.GraceUntil = nil
	row.UpdatedAt = time.Now().UTC()
	return row.RefCount, false, nil
}

func (m *InMemoryMediaObjectRepository) ListDueGC(_ context.Context, before time.Time, limit int) ([]models.SysMediaObject, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if limit <= 0 {
		limit = 100
	}
	out := make([]models.SysMediaObject, 0)
	for _, row := range m.byKey {
		if row.Status == models.MediaStatusPendingGC && row.RefCount <= 0 && row.GraceUntil != nil && !row.GraceUntil.After(before.UTC()) {
			out = append(out, *cloneMediaObject(row))
			if len(out) >= limit {
				break
			}
		}
	}
	return out, nil
}

func (m *InMemoryMediaObjectRepository) MarkDeleted(_ context.Context, r2Key string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if row, ok := m.byKey[r2Key]; ok && row.Status == models.MediaStatusPendingGC && row.RefCount <= 0 {
		row.Status = models.MediaStatusDeleted
		row.UpdatedAt = time.Now().UTC()
	}
	return nil
}

