package author

import (
	"aureader/backend/controllers"
	"aureader/backend/errorhandler"
	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/services"
	"encoding/json"
	"github.com/gin-gonic/gin"
	"strconv"
)

func (h *EpisodeController) modernRequest(c *gin.Context) (services.ModernStudioService, uint64, uint64, bool) {
	id, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil || id == 0 {
		helper.BadRequest(c, "Episode tidak ditemukan.", nil)
		return nil, 0, 0, false
	}
	svc, ok := h.episodeSvc.(services.ModernStudioService)
	if !ok {
		controllers.HandleErr(c, errorhandler.NewServiceUnavailable("Studio belum tersedia."))
		return nil, 0, 0, false
	}
	return svc, id, uint64(middleware.GetUserID(c)), true
}
func (h *EpisodeController) GetModernStudio(c *gin.Context) {
	svc, id, authorID, ok := h.modernRequest(c)
	if !ok {
		return
	}
	view, err := svc.GetModernStudio(id, authorID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Draf studio dimuat", view)
}
func (h *EpisodeController) SaveModernStudio(c *gin.Context) {
	svc, id, authorID, ok := h.modernRequest(c)
	if !ok {
		return
	}
	var request struct {
		Document         json.RawMessage `json:"document"`
		ExpectedRevision *int64          `json:"expected_revision"`
	}
	if err := c.ShouldBindJSON(&request); err != nil || request.ExpectedRevision == nil {
		controllers.HandleErr(c, errorhandler.NewValidationWithDetails("Draf belum dapat disimpan. Muat ulang studio agar versi draf dapat diperiksa.", map[string]any{"field": "expected_revision", "reason": "Dokumen dan revisi draf wajib diisi dengan format yang benar."}))
		return
	}
	view, err := svc.SaveModernStudio(id, authorID, request.Document, *request.ExpectedRevision)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Draf studio tersimpan", view)
}

func (h *EpisodeController) DuplicateModernStudio(c *gin.Context) {
	_, id, authorID, ok := h.modernRequest(c)
	if !ok {
		return
	}
	svc, ok := h.episodeSvc.(services.ModernCloneService)
	if !ok {
		controllers.HandleErr(c, errorhandler.NewServiceUnavailable("Salinan studio belum tersedia."))
		return
	}
	var request struct {
		Mode  string `json:"mode"`
		Title string `json:"title"`
	}
	if err := c.ShouldBindJSON(&request); err != nil {
		controllers.HandleErr(c, errorhandler.NewValidation("Permintaan salinan tidak valid."))
		return
	}
	result, err := svc.DuplicateModernStudio(id, authorID, request.Mode, request.Title)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.Created(c, "Salinan studio dibuat", result)
}
