package author

import (
	"errors"
	"io"
	"strconv"

	"aureader/backend/controllers"
	"aureader/backend/dto"
	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/models"
	"aureader/backend/pkg/l10n"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
)

type EpisodeController struct {
	episodeSvc services.EpisodeService
}

type authorEpisodeView struct {
	models.Episode
	AuScript              *string `json:"au_script,omitempty"`
	ExternalURL           *string `json:"external_url,omitempty"`
	ExternalURLNormalized *string `json:"external_url_normalized,omitempty"`
	ExternalReviewReason  *string `json:"external_review_reason,omitempty"`
	MusicPath             *string `json:"music_path"`
	MusicTitle            *string `json:"music_title"`
}

func toAuthorEpisodeView(ep models.Episode, locale ...string) authorEpisodeView {
	reason := ep.ExternalReviewReason
	if reason != nil && len(locale) > 0 && locale[0] != "" {
		tr := l10n.TranslateMessage(locale[0], *reason)
		reason = &tr
	}
	return authorEpisodeView{Episode: ep, AuScript: ep.AuScript, ExternalURL: ep.ExternalURL, ExternalURLNormalized: ep.ExternalURLNormalized, ExternalReviewReason: reason, MusicPath: ep.MusicURL, MusicTitle: ep.MusicTitle}
}

func NewEpisodeController(episodeSvc services.EpisodeService) *EpisodeController {
	return &EpisodeController{episodeSvc: episodeSvc}
}

func (h *EpisodeController) ListEpisodes(c *gin.Context) {
	seriesID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid series id", nil)
		return
	}
	series, err := h.episodeSvc.GetSeriesByID(seriesID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	if series == nil || series.AuthorID != uint64(middleware.GetUserID(c)) {
		helper.Forbidden(c, "Seri ini bukan milik Anda.")
		return
	}
	page, perPage := controllers.PaginationParams(c)
	episodes, total, err := h.episodeSvc.ListBySeries(seriesID, false, page, perPage)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	locale := helper.RequestLocale(c)
	views := make([]authorEpisodeView, len(episodes))
	for i := range episodes {
		views[i] = toAuthorEpisodeView(episodes[i], locale)
	}
	helper.Paginated(c, "Episodes fetched", views, page, perPage, total)
}

// GetEpisode mengembalikan satu episode milik author (termasuk musik) untuk
// layar page editor. Kepemilikan divalidasi di service via authorID.
func (h *EpisodeController) GetEpisode(c *gin.Context) {
	episodeID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid episode id", nil)
		return
	}
	authorID := uint64(middleware.GetUserID(c))
	ep, err := h.episodeSvc.GetOwned(episodeID, authorID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Episode fetched", toAuthorEpisodeView(*ep, helper.RequestLocale(c)))
}

func (h *EpisodeController) CreateEpisode(c *gin.Context) {
	seriesID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid series id", nil)
		return
	}

	var req dto.CreateEpisodeRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}

	authorID := uint64(middleware.GetUserID(c))
	ep, err := h.episodeSvc.Create(seriesID, authorID, services.CreateEpisodeInput{
		Title:            req.Title,
		EpisodeNumber:    req.EpisodeNumber,
		PriceCoins:       req.ResolvePrice(),
		ImageURLs:        req.ImageURLs,
		AuScript:         req.AuScript,
		ModernSourceType: req.ModernSourceType, ExternalURL: req.ExternalURL, MusicPath: req.ResolveMusicPath(), MusicTitle: req.MusicTitle,
	})
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.Created(c, "Episode created", toAuthorEpisodeView(*ep, helper.RequestLocale(c)))
}

func (h *EpisodeController) UpdateEpisode(c *gin.Context) {
	episodeID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid episode id", nil)
		return
	}

	var req dto.UpdateEpisodeRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}

	authorID := uint64(middleware.GetUserID(c))
	ep, err := h.episodeSvc.Update(episodeID, authorID, services.UpdateEpisodeInput{
		ExpectedExternalRevision: req.ExpectedExternalRevision,
		Title:                    req.Title,
		EpisodeNumber:            req.EpisodeNumber,
		PriceCoins:               req.ResolvePrice(),
		Status:                   req.Status,
		ImageURLs:                req.ImageURLs,
		MusicPath:                req.ResolveMusicPath(),
		MusicTitle:               req.MusicTitle,
		AuScript:                 req.AuScript,
		ModernSourceType:         req.ModernSourceType, ExternalURL: req.ExternalURL,
	})
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Episode updated", toAuthorEpisodeView(*ep, helper.RequestLocale(c)))
}

func (h *EpisodeController) PublishEpisode(c *gin.Context) {
	episodeID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "Episode tidak ditemukan.", nil)
		return
	}
	authorID := uint64(middleware.GetUserID(c))
	var input struct {
		ExpectedRevision *int64 `json:"expected_revision"`
	}
	if c.Request.Body != nil {
		if err := c.ShouldBindJSON(&input); err != nil && !errors.Is(err, io.EOF) {
			helper.BadRequest(c, "Versi draf tidak terbaca. Muat ulang studio sebelum menerbitkan.", nil)
			return
		}
	}
	if input.ExpectedRevision == nil {
		err = h.episodeSvc.Publish(episodeID, authorID)
	} else {
		err = h.episodeSvc.PublishRevision(episodeID, authorID, *input.ExpectedRevision)
	}
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.NoContent(c, "Episode published")
}

func (h *EpisodeController) DeleteEpisode(c *gin.Context) {
	episodeID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid episode id", nil)
		return
	}
	authorID := uint64(middleware.GetUserID(c))
	if err := h.episodeSvc.Delete(episodeID, authorID); err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.NoContent(c, "Episode deleted")
}
