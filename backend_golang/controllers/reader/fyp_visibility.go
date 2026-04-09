package reader

import (
	"context"

	"aureader/backend/models"
	"aureader/backend/pkg/accountstate"
)

// Recheck cached cards against current moderation state on every public read.
// This also closes the cross-instance cache-invalidation window.
func (h *DiscoverController) filterFYPVisibility(ctx context.Context, sections fypSections) fypSections {
	if h.db == nil {
		return sections // Lightweight controller test adapters have no cache DB.
	}
	ids := []uint64{}
	for _, list := range [][]models.Series{sections.Featured, sections.Trending, sections.Recommended, sections.NewReleases, sections.Latest} {
		for _, series := range list {
			ids = append(ids, series.ID)
		}
	}
	visible := map[uint64]bool{}
	if len(ids) > 0 {
		var allowed []uint64
		if err := h.db.WithContext(ctx).Table("cnt_series").Where("id IN ? AND deleted_at IS NULL AND status <> 'draft'", ids).
			Where(accountstate.SeriesAuthorSQL("cnt_series")).Pluck("id", &allowed).Error; err != nil {
			return fypSections{}
		}
		for _, id := range allowed {
			visible[id] = true
		}
	}
	filter := func(list []models.Series) []models.Series {
		out := make([]models.Series, 0, len(list))
		for _, series := range list {
			if visible[series.ID] {
				out = append(out, series)
			}
		}
		return out
	}
	sections.Featured, sections.Trending = filter(sections.Featured), filter(sections.Trending)
	sections.Recommended, sections.NewReleases, sections.Latest = filter(sections.Recommended), filter(sections.NewReleases), filter(sections.Latest)
	authorIDs := []uint64{}
	for _, author := range sections.PopularAuthors {
		authorIDs = append(authorIDs, author.ID)
	}
	allowedAuthors := map[uint64]bool{}
	if len(authorIDs) > 0 {
		var allowed []uint64
		if err := h.db.WithContext(ctx).Table("usr_users").Where("id IN ?", authorIDs).
			Where(accountstate.ActiveSQL("usr_users")).Pluck("id", &allowed).Error; err != nil {
			return fypSections{}
		}
		for _, id := range allowed {
			allowedAuthors[id] = true
		}
	}
	authors := make([]authorCard, 0, len(sections.PopularAuthors))
	for _, author := range sections.PopularAuthors {
		if allowedAuthors[author.ID] {
			authors = append(authors, author)
		}
	}
	sections.PopularAuthors = authors
	return sections
}
