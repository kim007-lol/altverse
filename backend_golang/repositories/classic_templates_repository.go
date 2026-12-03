package repositories

import (
	"aureader/backend/models"
	"context"
	"gorm.io/gorm"
)

type ClassicTemplatesRepository interface {
	SaveClassicTemplates(context.Context, uint64, uint64, string) error
}

func (r *seriesRepository) SaveClassicTemplates(ctx context.Context, id, author uint64, ref string) error {
	result := r.db.WithContext(ctx).Model(&models.Series{}).Where("id = ? AND author_id = ? AND deleted_at IS NULL", id, author).Update("classic_templates", ref)
	if result.Error != nil {
		return result.Error
	}
	if result.RowsAffected != 1 {
		return gorm.ErrRecordNotFound
	}
	return nil
}
