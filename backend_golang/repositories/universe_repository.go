package repositories

import (
	"context"
	"errors"
	"sort"
	"sync"
	"time"

	"aureader/backend/models"
	"aureader/backend/pkg/classic"

	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

var (
	ErrUniverseNotFound       = errors.New("universe tidak ditemukan")
	ErrUniverseCharacterLimit = errors.New("maksimal 40 karakter per universe")
)

type UniverseWithCounts struct {
	models.Universe
	SeriesCount    int64 `json:"series_count"`
	CharacterCount int64 `json:"character_count"`
}

type UniverseRepository interface {
	ListByAuthor(ctx context.Context, authorID uint64) ([]UniverseWithCounts, error)
	FindByID(ctx context.Context, id uint64) (*models.Universe, error)
	Create(ctx context.Context, u *models.Universe) (*models.Universe, error)
	Update(ctx context.Context, u *models.Universe) (*models.Universe, error)
	SoftDeleteAndDetachSeries(ctx context.Context, id, authorID uint64) error
	ListSeriesByUniverse(ctx context.Context, universeID, authorID uint64) ([]models.Series, error)
	CountSeries(ctx context.Context, universeID uint64) (int64, error)
	CountCharacters(ctx context.Context, universeID uint64) (int64, error)

	ListCharacters(ctx context.Context, universeID uint64) ([]models.UniverseCharacter, error)
	UpsertCharacter(ctx context.Context, char *models.UniverseCharacter) (*models.UniverseCharacter, error)
	DeleteCharacter(ctx context.Context, universeID uint64, charKey string) error
}

type gormUniverseRepository struct {
	db *gorm.DB
}

func NewUniverseRepository(db *gorm.DB) UniverseRepository {
	return &gormUniverseRepository{db: db}
}

func (r *gormUniverseRepository) ListByAuthor(ctx context.Context, authorID uint64) ([]UniverseWithCounts, error) {
	var universes []models.Universe
	if err := r.db.WithContext(ctx).
		Where("author_id = ? AND deleted_at IS NULL", authorID).
		Order("updated_at DESC, id DESC").
		Find(&universes).Error; err != nil {
		return nil, err
	}
	if len(universes) == 0 {
		return []UniverseWithCounts{}, nil
	}

	ids := make([]uint64, len(universes))
	for i := range universes {
		ids[i] = universes[i].ID
	}

	type countRow struct {
		UniverseID uint64 `gorm:"column:universe_id"`
		Cnt        int64  `gorm:"column:cnt"`
	}

	seriesCounts := make(map[uint64]int64, len(ids))
	var sRows []countRow
	if err := r.db.WithContext(ctx).Table("cnt_series").
		Select("universe_id, COUNT(id) AS cnt").
		Where("universe_id IN ? AND author_id = ? AND deleted_at IS NULL", ids, authorID).
		Group("universe_id").
		Scan(&sRows).Error; err != nil {
		return nil, err
	}
	for _, row := range sRows {
		seriesCounts[row.UniverseID] = row.Cnt
	}

	charCounts := make(map[uint64]int64, len(ids))
	var cRows []countRow
	if err := r.db.WithContext(ctx).Table("cnt_universe_characters").
		Select("universe_id, COUNT(id) AS cnt").
		Where("universe_id IN ?", ids).
		Group("universe_id").
		Scan(&cRows).Error; err != nil {
		return nil, err
	}
	for _, row := range cRows {
		charCounts[row.UniverseID] = row.Cnt
	}

	out := make([]UniverseWithCounts, len(universes))
	for i, u := range universes {
		out[i] = UniverseWithCounts{
			Universe:       u,
			SeriesCount:    seriesCounts[u.ID],
			CharacterCount: charCounts[u.ID],
		}
	}
	return out, nil
}

func (r *gormUniverseRepository) FindByID(ctx context.Context, id uint64) (*models.Universe, error) {
	var u models.Universe
	err := r.db.WithContext(ctx).Where("id = ? AND deleted_at IS NULL", id).First(&u).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, ErrUniverseNotFound
	}
	if err != nil {
		return nil, err
	}
	return &u, nil
}

func (r *gormUniverseRepository) Create(ctx context.Context, u *models.Universe) (*models.Universe, error) {
	if u == nil {
		return nil, ErrUniverseNotFound
	}
	cp := *u
	if err := r.db.WithContext(ctx).Create(&cp).Error; err != nil {
		return nil, err
	}
	return &cp, nil
}

func (r *gormUniverseRepository) Update(ctx context.Context, u *models.Universe) (*models.Universe, error) {
	if u == nil || u.ID == 0 {
		return nil, ErrUniverseNotFound
	}
	res := r.db.WithContext(ctx).Model(&models.Universe{}).
		Where("id = ? AND author_id = ? AND deleted_at IS NULL", u.ID, u.AuthorID).
		Updates(map[string]interface{}{
			"name":       u.Name,
			"premise":    u.Premise,
			"cover_url":  u.CoverURL,
			"updated_at": time.Now().UTC(),
		})
	if res.Error != nil {
		return nil, res.Error
	}
	if res.RowsAffected == 0 {
		return nil, ErrUniverseNotFound
	}
	return r.FindByID(ctx, u.ID)
}

func (r *gormUniverseRepository) SoftDeleteAndDetachSeries(ctx context.Context, id, authorID uint64) error {
	return r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		now := time.Now().UTC()
		res := tx.Table("cnt_universes").
			Where("id = ? AND author_id = ? AND deleted_at IS NULL", id, authorID).
			Updates(map[string]interface{}{
				"deleted_at": now,
				"updated_at": now,
			})
		if res.Error != nil {
			return res.Error
		}
		if res.RowsAffected == 0 {
			return ErrUniverseNotFound
		}
		if err := tx.Table("cnt_series").
			Where("universe_id = ? AND author_id = ? AND deleted_at IS NULL", id, authorID).
			Updates(map[string]interface{}{
				"universe_id": nil,
				"updated_at":  now,
			}).Error; err != nil {
			return err
		}
		return nil
	})
}

func (r *gormUniverseRepository) ListSeriesByUniverse(ctx context.Context, universeID, authorID uint64) ([]models.Series, error) {
	var series []models.Series
	err := r.db.WithContext(ctx).
		Preload("Genres").
		Where("universe_id = ? AND author_id = ? AND deleted_at IS NULL", universeID, authorID).
		Order("updated_at DESC, id DESC").
		Find(&series).Error
	if err != nil {
		return nil, err
	}
	if series == nil {
		series = []models.Series{}
	}
	return series, nil
}

func (r *gormUniverseRepository) CountSeries(ctx context.Context, universeID uint64) (int64, error) {
	var count int64
	err := r.db.WithContext(ctx).Table("cnt_series").
		Where("universe_id = ? AND deleted_at IS NULL", universeID).
		Count(&count).Error
	return count, err
}

func (r *gormUniverseRepository) CountCharacters(ctx context.Context, universeID uint64) (int64, error) {
	var count int64
	err := r.db.WithContext(ctx).Table("cnt_universe_characters").
		Where("universe_id = ?", universeID).
		Count(&count).Error
	return count, err
}

func (r *gormUniverseRepository) ListCharacters(ctx context.Context, universeID uint64) ([]models.UniverseCharacter, error) {
	var chars []models.UniverseCharacter
	err := r.db.WithContext(ctx).
		Where("universe_id = ?", universeID).
		Order("sort_order ASC, id ASC").
		Find(&chars).Error
	if err != nil {
		return nil, err
	}
	if chars == nil {
		chars = []models.UniverseCharacter{}
	}
	return chars, nil
}

func (r *gormUniverseRepository) UpsertCharacter(ctx context.Context, char *models.UniverseCharacter) (*models.UniverseCharacter, error) {
	if char == nil || char.UniverseID == 0 || char.CharKey == "" {
		return nil, ErrUniverseNotFound
	}
	var out models.UniverseCharacter
	err := r.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var u models.Universe
		if err := tx.Select("id").Clauses(clause.Locking{Strength: "UPDATE"}).
			Where("id = ? AND deleted_at IS NULL", char.UniverseID).
			First(&u).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				return ErrUniverseNotFound
			}
			return err
		}

		var existing models.UniverseCharacter
		lookupErr := tx.Where("universe_id = ? AND char_key = ?", char.UniverseID, char.CharKey).First(&existing).Error
		if lookupErr != nil && !errors.Is(lookupErr, gorm.ErrRecordNotFound) {
			return lookupErr
		}
		if errors.Is(lookupErr, gorm.ErrRecordNotFound) {
			var count int64
			if err := tx.Model(&models.UniverseCharacter{}).Where("universe_id = ?", char.UniverseID).Count(&count).Error; err != nil {
				return err
			}
			if count >= int64(classic.Limits.MaxCharactersPerSeries) {
				return ErrUniverseCharacterLimit
			}
		}

		toSave := *char
		now := time.Now().UTC()
		if err := tx.Clauses(clause.OnConflict{
			Columns: []clause.Column{{Name: "universe_id"}, {Name: "char_key"}},
			DoUpdates: clause.Assignments(map[string]interface{}{
				"display_name":    char.DisplayName,
				"full_name":       char.FullName,
				"handle":          char.Handle,
				"avatar_r2_key":   char.AvatarR2Key,
				"avatar_color":    char.AvatarColor,
				"role_tag":        char.RoleTag,
				"verified_tier":   char.VerifiedTier,
				"is_protagonist":  char.IsProtagonist,
				"gender":          char.Gender,
				"default_theme":   char.DefaultTheme,
				"contact_aliases": char.ContactAliases,
				"sort_order":      char.SortOrder,
				"updated_at":      now,
			}),
		}).Create(&toSave).Error; err != nil {
			return err
		}
		return tx.Where("universe_id = ? AND char_key = ?", char.UniverseID, char.CharKey).First(&out).Error
	})
	return &out, err
}

func (r *gormUniverseRepository) DeleteCharacter(ctx context.Context, universeID uint64, charKey string) error {
	res := r.db.WithContext(ctx).
		Where("universe_id = ? AND char_key = ?", universeID, charKey).
		Delete(&models.UniverseCharacter{})
	if res.Error != nil {
		return res.Error
	}
	if res.RowsAffected == 0 {
		return ErrUniverseNotFound
	}
	return nil
}

// --- In-Memory Reference Store (for unit tests) ---

type InMemoryUniverseRepository struct {
	mu        sync.Mutex
	seq       uint64
	charSeq   uint64
	universes map[uint64]*models.Universe
	chars     map[uint64]map[string]*models.UniverseCharacter
	series    map[uint64]*models.Series
}

func NewInMemoryUniverseRepository() *InMemoryUniverseRepository {
	return &InMemoryUniverseRepository{
		universes: make(map[uint64]*models.Universe),
		chars:     make(map[uint64]map[string]*models.UniverseCharacter),
		series:    make(map[uint64]*models.Series),
	}
}

// SeedSeries attaches a series pointer for in-memory tests so counts and detach behavior can be verified.
func (m *InMemoryUniverseRepository) SeedSeries(s *models.Series) {
	if s == nil {
		return
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	m.series[s.ID] = s
}

func (m *InMemoryUniverseRepository) ListByAuthor(_ context.Context, authorID uint64) ([]UniverseWithCounts, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	var out []UniverseWithCounts
	for _, u := range m.universes {
		if u.AuthorID != authorID || u.DeletedAt.Valid {
			continue
		}
		var sCount int64
		for _, s := range m.series {
			if s.DeletedAt == nil && s.AuthorID == authorID && s.UniverseID != nil && *s.UniverseID == u.ID {
				sCount++
			}
		}
		cCount := int64(len(m.chars[u.ID]))
		out = append(out, UniverseWithCounts{
			Universe:       *u,
			SeriesCount:    sCount,
			CharacterCount: cCount,
		})
	}
	sort.Slice(out, func(i, j int) bool {
		if !out[i].UpdatedAt.Equal(out[j].UpdatedAt) {
			return out[i].UpdatedAt.After(out[j].UpdatedAt)
		}
		return out[i].ID > out[j].ID
	})
	if out == nil {
		out = []UniverseWithCounts{}
	}
	return out, nil
}

func (m *InMemoryUniverseRepository) FindByID(_ context.Context, id uint64) (*models.Universe, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	u, ok := m.universes[id]
	if !ok || u.DeletedAt.Valid {
		return nil, ErrUniverseNotFound
	}
	cp := *u
	return &cp, nil
}

func (m *InMemoryUniverseRepository) Create(_ context.Context, u *models.Universe) (*models.Universe, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.seq++
	now := time.Now().UTC()
	cp := *u
	cp.ID = m.seq
	cp.CreatedAt = now
	cp.UpdatedAt = now
	m.universes[cp.ID] = &cp
	out := cp
	return &out, nil
}

func (m *InMemoryUniverseRepository) Update(_ context.Context, u *models.Universe) (*models.Universe, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	cur, ok := m.universes[u.ID]
	if !ok || cur.DeletedAt.Valid || cur.AuthorID != u.AuthorID {
		return nil, ErrUniverseNotFound
	}
	cur.Name = u.Name
	cur.Premise = u.Premise
	cur.CoverURL = u.CoverURL
	cur.UpdatedAt = time.Now().UTC()
	out := *cur
	return &out, nil
}

func (m *InMemoryUniverseRepository) SoftDeleteAndDetachSeries(_ context.Context, id, authorID uint64) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	cur, ok := m.universes[id]
	if !ok || cur.DeletedAt.Valid || cur.AuthorID != authorID {
		return ErrUniverseNotFound
	}
	now := time.Now().UTC()
	cur.DeletedAt = gorm.DeletedAt{Time: now, Valid: true}
	cur.UpdatedAt = now
	for _, s := range m.series {
		if s.AuthorID == authorID && s.UniverseID != nil && *s.UniverseID == id {
			s.UniverseID = nil
		}
	}
	return nil
}

func (m *InMemoryUniverseRepository) ListSeriesByUniverse(_ context.Context, universeID, authorID uint64) ([]models.Series, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	out := make([]models.Series, 0)
	for _, s := range m.series {
		if s.DeletedAt == nil && s.AuthorID == authorID && s.UniverseID != nil && *s.UniverseID == universeID {
			out = append(out, *s)
		}
	}
	sort.Slice(out, func(i, j int) bool { return out[i].ID > out[j].ID })
	return out, nil
}

func (m *InMemoryUniverseRepository) CountSeries(_ context.Context, universeID uint64) (int64, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	var count int64
	for _, s := range m.series {
		if s.DeletedAt == nil && s.UniverseID != nil && *s.UniverseID == universeID {
			count++
		}
	}
	return count, nil
}

func (m *InMemoryUniverseRepository) CountCharacters(_ context.Context, universeID uint64) (int64, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	return int64(len(m.chars[universeID])), nil
}

func (m *InMemoryUniverseRepository) ListCharacters(_ context.Context, universeID uint64) ([]models.UniverseCharacter, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	out := make([]models.UniverseCharacter, 0, len(m.chars[universeID]))
	for _, c := range m.chars[universeID] {
		out = append(out, *c)
	}
	sort.Slice(out, func(i, j int) bool {
		if out[i].SortOrder != out[j].SortOrder {
			return out[i].SortOrder < out[j].SortOrder
		}
		return out[i].ID < out[j].ID
	})
	return out, nil
}

func (m *InMemoryUniverseRepository) UpsertCharacter(_ context.Context, char *models.UniverseCharacter) (*models.UniverseCharacter, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	u, ok := m.universes[char.UniverseID]
	if !ok || u.DeletedAt.Valid {
		return nil, ErrUniverseNotFound
	}
	if m.chars[char.UniverseID] == nil {
		m.chars[char.UniverseID] = make(map[string]*models.UniverseCharacter)
	}
	existing, exists := m.chars[char.UniverseID][char.CharKey]
	if !exists && len(m.chars[char.UniverseID]) >= classic.Limits.MaxCharactersPerSeries {
		return nil, ErrUniverseCharacterLimit
	}
	now := time.Now().UTC()
	cp := *char
	if !exists {
		m.charSeq++
		cp.ID = m.charSeq
		cp.CreatedAt = now
	} else {
		cp.ID = existing.ID
		cp.CreatedAt = existing.CreatedAt
	}
	cp.UpdatedAt = now
	m.chars[char.UniverseID][char.CharKey] = &cp
	out := cp
	return &out, nil
}

func (m *InMemoryUniverseRepository) DeleteCharacter(_ context.Context, universeID uint64, charKey string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if _, ok := m.chars[universeID][charKey]; !ok {
		return ErrUniverseNotFound
	}
	delete(m.chars[universeID], charKey)
	return nil
}
