package author

import (
	"aureader/backend/controllers"
	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/pkg/l10n"
	"aureader/backend/services"
	"github.com/gin-gonic/gin"
)

func (h *EpisodeController) CheckExternalURL(c *gin.Context) {
	var input struct {
		ExternalURL string `json:"external_url" binding:"required,max=1024"`
	}
	if err := c.ShouldBindJSON(&input); err != nil {
		helper.UnprocessableEntity(c, "Tempel URL HTTPS publik yang ingin diperiksa.")
		return
	}
	service, ok := h.episodeSvc.(services.ExternalEpisodeService)
	if !ok {
		helper.ServiceUnavailable(c, "Pemeriksaan tautan belum tersedia.")
		return
	}
	result, err := service.CheckExternalURL(c.Request.Context(), uint64(middleware.GetUserID(c)), 0, input.ExternalURL)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	if result != nil {
		locale := helper.RequestLocale(c)
		result.ReviewReason = l10n.TranslateMessage(locale, result.ReviewReason)
		result.Warning = l10n.TranslateMessage(locale, result.Warning)
	}
	helper.OK(c, "Tautan diperiksa; persetujuan isi tetap menunggu admin.", result)
}
