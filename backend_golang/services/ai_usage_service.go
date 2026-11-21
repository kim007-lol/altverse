package services

import (
	"aureader/backend/models"
	"context"
	"time"
)

func (s *AIStudioService) Usage(ctx context.Context) (map[string]any, error) {
	type usage struct {
		Action       string `json:"action"`
		Status       string `json:"status"`
		Requests     int64  `json:"requests"`
		InputTokens  int64  `json:"input_tokens"`
		OutputTokens int64  `json:"output_tokens"`
	}
	type user struct {
		UserID       uint64 `json:"user_id"`
		Requests     int64  `json:"requests"`
		InputTokens  int64  `json:"input_tokens"`
		OutputTokens int64  `json:"output_tokens"`
	}
	var rows []usage
	var users []user
	db := s.repo.DB().WithContext(ctx)
	day := aiDay(time.Now())
	if err := db.Model(&models.AIJob{}).Select("action,status,COUNT(*) AS requests,COALESCE(SUM(input_tokens),0) AS input_tokens,COALESCE(SUM(output_tokens),0) AS output_tokens").Where("created_at >= ?", day).Group("action,status").Scan(&rows).Error; err != nil {
		return nil, err
	}
	if err := db.Model(&models.AIJob{}).Select("author_id AS user_id,COUNT(*) AS requests,COALESCE(SUM(input_tokens),0) AS input_tokens,COALESCE(SUM(output_tokens),0) AS output_tokens").Where("created_at >= ?", day).Group("author_id").Order("requests DESC, author_id ASC").Limit(10).Scan(&users).Error; err != nil {
		return nil, err
	}
	totals := map[string]int64{"requests": 0, "input_tokens": 0, "output_tokens": 0}
	for _, r := range rows {
		totals["requests"] += r.Requests
		totals["input_tokens"] += r.InputTokens
		totals["output_tokens"] += r.OutputTokens
	}
	if rows == nil {
		rows = []usage{}
	}
	if users == nil {
		users = []user{}
	}
	provider := ""
	if s.provider != nil {
		provider = s.provider.Name()
	}
	availability := s.availability(ctx)
	return map[string]any{"configured": availability.Configured, "available": availability.Available, "availability": availability.State, "retry_at": availability.RetryAt, "provider": provider, "rows": rows, "top_users": users, "totals": totals}, nil
}
