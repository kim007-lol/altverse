package repositories

import "errors"

var ErrExternalRevisionConflict = errors.New("external episode revision changed")

func (r *episodeRepository) HasOtherAuthorExternalURL(normalized string, authorID, excludeID uint64) (bool, error) {
	var count int64
	err := r.db.Table("cnt_episodes e").Joins("JOIN cnt_series s ON s.id = e.series_id").
		Where("e.external_url_normalized = ? AND e.modern_source_type = ? AND e.id <> ? AND s.author_id <> ? AND e.deleted_at IS NULL AND s.deleted_at IS NULL", normalized, "external_link", excludeID, authorID).
		Count(&count).Error
	return count > 0, err
}
