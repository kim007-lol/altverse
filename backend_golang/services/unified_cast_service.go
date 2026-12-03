package services

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"strings"

	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/pkg/classic"
	"aureader/backend/pkg/r2"
	"aureader/backend/repositories"
)

// ClassicCharacterToModernCharacter converts a Classic/Universe cast record to the Modern Studio character map without data loss.
func ClassicCharacterToModernCharacter(c models.ClassicCharacter) map[string]interface{} {
	color := strings.TrimSpace(c.AvatarColor)
	if color == "" {
		color = "#D97706"
	}
	gender := strings.TrimSpace(c.Gender)
	if gender == "" {
		gender = "unspecified"
	}
	theme := strings.TrimSpace(c.DefaultTheme)
	if theme == "" {
		theme = "auto"
	}
	verified := strings.TrimSpace(c.VerifiedTier)
	if verified == "" {
		verified = "none"
	}
	out := map[string]interface{}{
		"id":            strings.TrimSpace(c.CharKey),
		"name":          c.DisplayName,
		"full_name":     derefString(c.FullName),
		"handle":        derefString(c.Handle),
		"avatar_url":    derefString(c.AvatarR2Key),
		"color":         color,
		"role":          derefString(c.RoleTag),
		"is_owner":      c.IsProtagonist,
		"gender":        gender,
		"default_theme": theme,
		"verified_tier": verified,
	}
	if len(c.ContactAliases) > 0 {
		var aliases map[string]string
		if err := json.Unmarshal(c.ContactAliases, &aliases); err == nil && len(aliases) > 0 {
			out["contact_aliases"] = aliases
		}
	}
	return out
}

// UniverseCharacterToClassicModel converts a UniverseCharacter row to a ClassicCharacter struct.
func UniverseCharacterToClassicModel(c models.UniverseCharacter) models.ClassicCharacter {
	return models.ClassicCharacter{
		ID:             c.ID,
		CharKey:        c.CharKey,
		DisplayName:    c.DisplayName,
		FullName:       c.FullName,
		Handle:         c.Handle,
		AvatarR2Key:    c.AvatarR2Key,
		AvatarColor:    c.AvatarColor,
		RoleTag:        c.RoleTag,
		VerifiedTier:   c.VerifiedTier,
		IsProtagonist:  c.IsProtagonist,
		Gender:         c.Gender,
		DefaultTheme:   c.DefaultTheme,
		ContactAliases: c.ContactAliases,
		SortOrder:      c.SortOrder,
		CreatedAt:      c.CreatedAt,
		UpdatedAt:      c.UpdatedAt,
	}
}

// ClassicModelToInput converts a ClassicCharacter model to ClassicCharacterInput.
func ClassicModelToInput(c models.ClassicCharacter) ClassicCharacterInput {
	return ClassicCharacterInput{
		CharKey:        c.CharKey,
		DisplayName:    c.DisplayName,
		FullName:       copyStrPtr(c.FullName),
		Handle:         copyStrPtr(c.Handle),
		AvatarR2Key:    copyStrPtr(c.AvatarR2Key),
		AvatarCrop:     copyRawJSON(c.AvatarCrop),
		AvatarColor:    c.AvatarColor,
		RoleColor:      copyStrPtr(c.RoleColor),
		RoleTag:        copyStrPtr(c.RoleTag),
		VerifiedTier:   c.VerifiedTier,
		IsProtagonist:  c.IsProtagonist,
		Gender:         c.Gender,
		DefaultTheme:   c.DefaultTheme,
		ContactAliases: copyRawJSON(c.ContactAliases),
		SortOrder:      c.SortOrder,
	}
}

// ModernCharacterToClassicInput performs deterministic lossless conversion from a Modern Studio character map to ClassicCharacterInput.
func ModernCharacterToClassicInput(raw map[string]interface{}) ClassicCharacterInput {
	name := firstMapString(raw, "name", "display_name", "displayName")
	key := firstMapString(raw, "id", "char_key", "charKey")
	if key == "" && name != "" {
		slug := slugify(name)
		if slug == "" {
			slug = "char"
		}
		if len(slug) > 60 {
			slug = slug[:60]
		}
		key = "c_" + slug
	}

	fullNameStr := firstMapString(raw, "full_name", "fullName")
	handleStr := firstMapString(raw, "handle", "username")
	avatarStr := firstMapString(raw, "avatar_url", "avatarUrl", "avatar_r2_key", "avatarR2Key")
	color := firstMapString(raw, "color", "avatar_color", "avatarColor")
	if color == "" {
		color = "#D97706"
	}
	roleStr := firstMapString(raw, "role", "role_tag", "roleTag")
	verified := firstMapString(raw, "verified_tier", "verifiedTier")
	if verified == "" {
		verified = "none"
	}
	gender := firstMapString(raw, "gender")
	if gender == "" {
		gender = "unspecified"
	}
	theme := firstMapString(raw, "default_theme", "defaultTheme")
	if theme == "" {
		theme = "auto"
	}
	isProtagonist := firstMapBool(raw, "is_owner", "isOwner", "is_protagonist", "isProtagonist")

	var aliasesRaw json.RawMessage
	if aVal, ok := raw["contact_aliases"]; ok && aVal != nil {
		if b, err := json.Marshal(aVal); err == nil {
			aliasesRaw = b
		}
	} else if aVal, ok := raw["contactAliases"]; ok && aVal != nil {
		if b, err := json.Marshal(aVal); err == nil {
			aliasesRaw = b
		}
	}

	return ClassicCharacterInput{
		CharKey:        key,
		DisplayName:    name,
		FullName:       nonEmptyStrPtr(fullNameStr),
		Handle:         nonEmptyStrPtr(handleStr),
		AvatarR2Key:    nonEmptyStrPtr(avatarStr),
		AvatarColor:    color,
		RoleTag:        nonEmptyStrPtr(roleStr),
		VerifiedTier:   verified,
		IsProtagonist:  isProtagonist,
		Gender:         gender,
		DefaultTheme:   theme,
		ContactAliases: aliasesRaw,
	}
}

// MergeClassicCharactersNonDestructive computes new characters to insert without deleting or overwriting existing char_keys.
func MergeClassicCharactersNonDestructive(existing []models.ClassicCharacter, incoming []ClassicCharacterInput) ([]ClassicCharacterInput, int) {
	seen := make(map[string]bool, len(existing)+len(incoming))
	for _, e := range existing {
		k := strings.TrimSpace(e.CharKey)
		if k != "" {
			seen[k] = true
		}
	}

	toUpsert := make([]ClassicCharacterInput, 0, len(incoming))
	skipped := 0
	for _, inc := range incoming {
		k := classic.StripUnsafeControl(inc.CharKey)
		if k == "" || seen[k] {
			skipped++
			continue
		}
		seen[k] = true
		inc.CharKey = k
		toUpsert = append(toUpsert, inc)
	}
	return toUpsert, skipped
}

// MergeModernCharactersNonDestructive appends non-colliding incoming characters to existing without deleting or mutating existing entries.
func MergeModernCharactersNonDestructive(existing []map[string]interface{}, incoming []map[string]interface{}) ([]map[string]interface{}, int) {
	merged := make([]map[string]interface{}, 0, len(existing)+len(incoming))
	seenIDs := make(map[string]bool, len(existing)+len(incoming))

	for _, e := range existing {
		if e == nil {
			continue
		}
		cp := make(map[string]interface{}, len(e))
		for k, v := range e {
			cp[k] = v
		}
		merged = append(merged, cp)
		if id := strings.ToLower(strings.TrimSpace(firstMapString(e, "id", "char_key"))); id != "" {
			seenIDs[id] = true
		}
	}

	added := 0
	for _, inc := range incoming {
		if inc == nil {
			continue
		}
		id := strings.ToLower(strings.TrimSpace(firstMapString(inc, "id", "char_key")))
		if id != "" && seenIDs[id] {
			continue
		}
		if id != "" {
			seenIDs[id] = true
		}
		cp := make(map[string]interface{}, len(inc))
		for k, v := range inc {
			cp[k] = v
		}
		merged = append(merged, cp)
		added++
	}
	return merged, added
}

type ImportCastInput struct {
	SourceType string   `json:"source_type"`
	SourceID   uint64   `json:"source_id"`
	CharKeys   []string `json:"char_keys,omitempty"`
}

type ImportModernCastInput struct {
	SourceType         string                   `json:"source_type"`
	SourceID           uint64                   `json:"source_id"`
	ExistingCharacters []map[string]interface{} `json:"existing_characters,omitempty"`
	CharKeys           []string                 `json:"char_keys,omitempty"`
}

type ImportClassicCastResult struct {
	ImportedCount int                       `json:"imported_count"`
	SkippedCount  int                       `json:"skipped_count"`
	Characters    []models.ClassicCharacter `json:"characters"`
}

type ImportModernCastResult struct {
	ImportedCount int                      `json:"imported_count"`
	SkippedCount  int                      `json:"skipped_count"`
	Characters    []map[string]interface{} `json:"characters"`
}

type CastSourceSeriesSummary struct {
	ID             uint64  `json:"id"`
	Title          string  `json:"title"`
	AuType         string  `json:"au_type"`
	UniverseID     *uint64 `json:"universe_id"`
	CharacterCount int     `json:"character_count"`
}

type CastSourcesPayload struct {
	Universes []UniverseSummaryDTO      `json:"universes"`
	Series    []CastSourceSeriesSummary `json:"series"`
}

type UnifiedCastService interface {
	ListCastSources(ctx context.Context, authorID uint64) (*CastSourcesPayload, error)
	ImportClassicCharacters(ctx context.Context, targetSeriesID, authorID uint64, in ImportCastInput) (*ImportClassicCastResult, error)
	ImportModernCharacters(ctx context.Context, targetSeriesID, authorID uint64, in ImportModernCastInput) (*ImportModernCastResult, error)
}

type unifiedCastService struct {
	universeRepo          repositories.UniverseRepository
	seriesRepo            repositories.SeriesRepository
	classicRepo           repositories.ClassicStudioRepository
	storage               *r2.Client
	masterlistInvalidator func(seriesID uint64)
}

func NewUnifiedCastService(
	universeRepo repositories.UniverseRepository,
	seriesRepo repositories.SeriesRepository,
	classicRepo repositories.ClassicStudioRepository,
	storage *r2.Client,
) UnifiedCastService {
	return &unifiedCastService{
		universeRepo: universeRepo,
		seriesRepo:   seriesRepo,
		classicRepo:  classicRepo,
		storage:      storage,
	}
}

func (s *unifiedCastService) SetMasterlistInvalidator(fn func(seriesID uint64)) {
	s.masterlistInvalidator = fn
}

func (s *unifiedCastService) parseModernSeriesCharacters(series *models.Series) []map[string]interface{} {
	if series == nil || series.Characters == nil {
		return nil
	}
	resolved := resolveOrClearR2Doc(s.storage, series.Characters)
	if resolved == nil || strings.TrimSpace(*resolved) == "" {
		return nil
	}
	var arr []map[string]interface{}
	if err := json.Unmarshal([]byte(*resolved), &arr); err == nil {
		return arr
	}
	return nil
}

func (s *unifiedCastService) loadSourceAsClassicModels(ctx context.Context, authorID uint64, sourceType string, sourceID uint64) ([]models.ClassicCharacter, []map[string]interface{}, error) {
	if sourceID == 0 {
		return nil, nil, errorhandler.NewValidation("source_id wajib diisi.")
	}
	switch strings.ToLower(strings.TrimSpace(sourceType)) {
	case "universe":
		if s.universeRepo == nil {
			return nil, nil, errorhandler.NewServiceUnavailable("Layanan universe belum tersedia.")
		}
		u, err := s.universeRepo.FindByID(ctx, sourceID)
		if err != nil {
			if errors.Is(err, repositories.ErrUniverseNotFound) {
				return nil, nil, errorhandler.NewNotFound("Universe sumber tidak ditemukan.")
			}
			return nil, nil, err
		}
		if u.AuthorID != authorID {
			return nil, nil, errorhandler.NewForbidden("Universe sumber bukan milik Anda.")
		}
		uChars, err := s.universeRepo.ListCharacters(ctx, u.ID)
		if err != nil {
			return nil, nil, err
		}
		out := make([]models.ClassicCharacter, len(uChars))
		for i, uc := range uChars {
			out[i] = UniverseCharacterToClassicModel(uc)
		}
		return out, nil, nil

	case "series":
		if s.seriesRepo == nil {
			return nil, nil, errorhandler.NewServiceUnavailable("Layanan seri belum tersedia.")
		}
		srcSeries, err := s.seriesRepo.FindByID(sourceID)
		if err != nil || srcSeries == nil {
			return nil, nil, errorhandler.NewNotFound("Seri sumber tidak ditemukan.")
		}
		if srcSeries.AuthorID != authorID {
			return nil, nil, errorhandler.NewForbidden("Seri sumber bukan milik Anda.")
		}
		if srcSeries.AuType == "modern" {
			modChars := s.parseModernSeriesCharacters(srcSeries)
			return nil, modChars, nil
		}
		if s.classicRepo == nil {
			return nil, nil, errorhandler.NewServiceUnavailable("Layanan classic studio belum tersedia.")
		}
		cChars, err := s.classicRepo.ListCharacters(ctx, srcSeries.ID)
		if err != nil {
			return nil, nil, err
		}
		return cChars, nil, nil

	default:
		return nil, nil, errorhandler.NewValidation("source_type harus berupa universe atau series.")
	}
}

func (s *unifiedCastService) ListCastSources(ctx context.Context, authorID uint64) (*CastSourcesPayload, error) {
	universes := []UniverseSummaryDTO{}
	if s.universeRepo != nil {
		rows, err := s.universeRepo.ListByAuthor(ctx, authorID)
		if err != nil {
			return nil, err
		}
		universes = make([]UniverseSummaryDTO, len(rows))
		for i, r := range rows {
			universes[i] = toUniverseSummary(r.Universe, r.SeriesCount, r.CharacterCount)
		}
	}

	seriesSummaries := []CastSourceSeriesSummary{}
	if s.seriesRepo != nil {
		list, _, err := s.seriesRepo.FindByAuthorID(authorID, 1, 200)
		if err != nil {
			return nil, err
		}
		seriesSummaries = make([]CastSourceSeriesSummary, 0, len(list))
		for i := range list {
			item := &list[i]
			charCount := 0
			if item.AuType == "modern" {
				charCount = len(s.parseModernSeriesCharacters(item))
			} else if s.classicRepo != nil {
				if chars, cErr := s.classicRepo.ListCharacters(ctx, item.ID); cErr == nil {
					charCount = len(chars)
				}
			}
			seriesSummaries = append(seriesSummaries, CastSourceSeriesSummary{
				ID:             item.ID,
				Title:          item.Title,
				AuType:         item.AuType,
				UniverseID:     item.UniverseID,
				CharacterCount: charCount,
			})
		}
	}

	return &CastSourcesPayload{
		Universes: universes,
		Series:    seriesSummaries,
	}, nil
}

func (s *unifiedCastService) ImportClassicCharacters(ctx context.Context, targetSeriesID, authorID uint64, in ImportCastInput) (*ImportClassicCastResult, error) {
	if s.seriesRepo == nil || s.classicRepo == nil {
		return nil, errorhandler.NewServiceUnavailable("Layanan impor karakter belum tersedia.")
	}
	targetSeries, err := s.seriesRepo.FindByID(targetSeriesID)
	if err != nil || targetSeries == nil {
		return nil, errorhandler.NewNotFound("Seri tujuan tidak ditemukan.")
	}
	if targetSeries.AuthorID != authorID {
		return nil, errorhandler.NewForbidden("Seri tujuan bukan milik Anda.")
	}
	if targetSeries.AuType != "classic" {
		return nil, errorhandler.NewValidation("Impor classic cast hanya tersedia untuk seri AU Classic.")
	}

	srcClassic, srcModern, err := s.loadSourceAsClassicModels(ctx, authorID, in.SourceType, in.SourceID)
	if err != nil {
		return nil, err
	}

	keyFilter := buildKeyFilter(in.CharKeys)
	incoming := make([]ClassicCharacterInput, 0, len(srcClassic)+len(srcModern))
	for _, c := range srcClassic {
		if len(keyFilter) > 0 && !keyFilter[c.CharKey] {
			continue
		}
		incoming = append(incoming, ClassicModelToInput(c))
	}
	for _, m := range srcModern {
		conv := ModernCharacterToClassicInput(m)
		if len(keyFilter) > 0 && !keyFilter[conv.CharKey] {
			continue
		}
		incoming = append(incoming, conv)
	}

	existing, err := s.classicRepo.ListCharacters(ctx, targetSeriesID)
	if err != nil {
		return nil, err
	}

	toUpsert, skipped := MergeClassicCharactersNonDestructive(existing, incoming)
	if len(existing)+len(toUpsert) > classic.Limits.MaxCharactersPerSeries {
		remainingSlots := classic.Limits.MaxCharactersPerSeries - len(existing)
		if remainingSlots < 0 {
			remainingSlots = 0
		}
		return nil, errorhandler.NewValidation(fmt.Sprintf(
			"Maksimal %d karakter per seri. Sisa slot tersedia: %d karakter.",
			classic.Limits.MaxCharactersPerSeries, remainingSlots,
		))
	}

	normalized := make([]*models.ClassicCharacter, 0, len(toUpsert))
	for i, item := range toUpsert {
		item.SortOrder = len(existing) + i
		norm, nErr := normalizeCharInput(item)
		if nErr != nil {
			return nil, nErr
		}
		norm.SeriesID = targetSeriesID
		normalized = append(normalized, norm)
	}

	for _, char := range normalized {
		if _, _, err := s.classicRepo.UpsertCharacter(ctx, char); err != nil {
			if errors.Is(err, repositories.ErrClassicCharacterLimit) {
				return nil, errorhandler.NewValidation(err.Error())
			}
			return nil, err
		}
	}

	if len(normalized) > 0 && s.masterlistInvalidator != nil {
		s.masterlistInvalidator(targetSeriesID)
	}

	finalChars, err := s.classicRepo.ListCharacters(ctx, targetSeriesID)
	if err != nil {
		return nil, err
	}

	return &ImportClassicCastResult{
		ImportedCount: len(normalized),
		SkippedCount:  skipped,
		Characters:    finalChars,
	}, nil
}

func (s *unifiedCastService) ImportModernCharacters(ctx context.Context, targetSeriesID, authorID uint64, in ImportModernCastInput) (*ImportModernCastResult, error) {
	if s.seriesRepo == nil {
		return nil, errorhandler.NewServiceUnavailable("Layanan impor karakter belum tersedia.")
	}
	targetSeries, err := s.seriesRepo.FindByID(targetSeriesID)
	if err != nil || targetSeries == nil {
		return nil, errorhandler.NewNotFound("Seri tujuan tidak ditemukan.")
	}
	if targetSeries.AuthorID != authorID {
		return nil, errorhandler.NewForbidden("Seri tujuan bukan milik Anda.")
	}

	srcClassic, srcModern, err := s.loadSourceAsClassicModels(ctx, authorID, in.SourceType, in.SourceID)
	if err != nil {
		return nil, err
	}

	keyFilter := buildKeyFilter(in.CharKeys)
	incomingModern := make([]map[string]interface{}, 0, len(srcClassic)+len(srcModern))
	for _, c := range srcClassic {
		if len(keyFilter) > 0 && !keyFilter[c.CharKey] {
			continue
		}
		incomingModern = append(incomingModern, ClassicCharacterToModernCharacter(c))
	}
	for _, m := range srcModern {
		id := firstMapString(m, "id", "char_key")
		if len(keyFilter) > 0 && !keyFilter[id] {
			continue
		}
		incomingModern = append(incomingModern, m)
	}

	existing := in.ExistingCharacters
	if existing == nil {
		existing = s.parseModernSeriesCharacters(targetSeries)
	}

	merged, addedCount := MergeModernCharactersNonDestructive(existing, incomingModern)
	skippedCount := len(incomingModern) - addedCount
	if skippedCount < 0 {
		skippedCount = 0
	}

	return &ImportModernCastResult{
		ImportedCount: addedCount,
		SkippedCount:  skippedCount,
		Characters:    merged,
	}, nil
}

func buildKeyFilter(keys []string) map[string]bool {
	if len(keys) == 0 {
		return nil
	}
	out := make(map[string]bool, len(keys))
	for _, k := range keys {
		trimmed := strings.TrimSpace(k)
		if trimmed != "" {
			out[trimmed] = true
		}
	}
	return out
}

func derefString(p *string) string {
	if p == nil {
		return ""
	}
	return *p
}

func copyStrPtr(p *string) *string {
	if p == nil {
		return nil
	}
	v := *p
	return &v
}

func nonEmptyStrPtr(s string) *string {
	if strings.TrimSpace(s) == "" {
		return nil
	}
	v := s
	return &v
}

func copyRawJSON(raw json.RawMessage) json.RawMessage {
	if len(raw) == 0 {
		return nil
	}
	cp := make(json.RawMessage, len(raw))
	copy(cp, raw)
	return cp
}

func firstMapString(m map[string]interface{}, keys ...string) string {
	for _, k := range keys {
		if v, ok := m[k]; ok && v != nil {
			if s, ok := v.(string); ok {
				if trimmed := strings.TrimSpace(s); trimmed != "" {
					return trimmed
				}
			}
		}
	}
	return ""
}

func firstMapBool(m map[string]interface{}, keys ...string) bool {
	for _, k := range keys {
		if v, ok := m[k]; ok && v != nil {
			if b, ok := v.(bool); ok {
				return b
			}
		}
	}
	return false
}
