package reader

import (
	"strconv"

	"aureader/backend/controllers"
	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
)

type ClassicReaderController struct {
	svc *services.ClassicReaderService
}

func NewClassicReaderController(svc *services.ClassicReaderService) *ClassicReaderController {
	return &ClassicReaderController{svc: svc}
}

func (h *ClassicReaderController) BookmarkPanel(c *gin.Context) {
	if h.svc == nil {
		helper.ServiceUnavailable(c, "Fitur panel belum siap.")
		return
	}
	userID := uint64(middleware.GetUserID(c))
	role := middleware.GetUserRole(c)
	out, err := h.svc.BookmarkPanel(c.Request.Context(), userID, role, c.Param("panelUid"))
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Panel disimpan", out)
}

func (h *ClassicReaderController) UnbookmarkPanel(c *gin.Context) {
	if h.svc == nil {
		helper.ServiceUnavailable(c, "Fitur panel belum siap.")
		return
	}
	userID := uint64(middleware.GetUserID(c))
	role := middleware.GetUserRole(c)
	out, err := h.svc.UnbookmarkPanel(c.Request.Context(), userID, role, c.Param("panelUid"))
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Bookmark panel dihapus", out)
}

func (h *ClassicReaderController) ListBookmarkedPanels(c *gin.Context) {
	if h.svc == nil {
		helper.ServiceUnavailable(c, "Fitur panel belum siap.")
		return
	}
	userID := uint64(middleware.GetUserID(c))

	var seriesIDPtr *uint64
	if raw := c.Query("series_id"); raw != "" {
		parsed, err := strconv.ParseUint(raw, 10, 64)
		if err != nil || parsed == 0 {
			helper.BadRequest(c, "Parameter series_id tidak valid.", nil)
			return
		}
		seriesIDPtr = &parsed
	}

	limit, _ := strconv.Atoi(c.DefaultQuery("limit", "20"))
	offset, _ := strconv.Atoi(c.DefaultQuery("offset", "0"))
	rows, err := h.svc.ListBookmarkedPanels(c.Request.Context(), userID, seriesIDPtr, limit, offset)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Panel tersimpan", gin.H{"bookmarks": rows})
}

func (h *ClassicReaderController) ListPanelComments(c *gin.Context) {
	if h.svc == nil {
		helper.ServiceUnavailable(c, "Fitur panel belum siap.")
		return
	}
	userID := uint64(middleware.GetUserID(c))
	role := middleware.GetUserRole(c)
	cursor, _ := strconv.ParseUint(c.DefaultQuery("cursor", "0"), 10, 64)
	limit, _ := strconv.Atoi(c.DefaultQuery("limit", "20"))

	out, err := h.svc.ListPanelComments(c.Request.Context(), userID, role, c.Param("panelUid"), cursor, limit)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Komentar panel", out)
}

func (h *ClassicReaderController) CreatePanelComment(c *gin.Context) {
	if h.svc == nil {
		helper.ServiceUnavailable(c, "Fitur panel belum siap.")
		return
	}
	var req struct {
		Body     string  `json:"body" binding:"required"`
		ParentID *uint64 `json:"parent_id"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.BadRequest(c, "Isi komentar wajib diisi.", nil)
		return
	}

	userID := uint64(middleware.GetUserID(c))
	role := middleware.GetUserRole(c)
	created, err := h.svc.CreatePanelComment(c.Request.Context(), userID, role, c.Param("panelUid"), req.Body, req.ParentID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.Created(c, "Komentar ditambahkan", gin.H{"comment": created})
}

func (h *ClassicReaderController) DeletePanelComment(c *gin.Context) {
	if h.svc == nil {
		helper.ServiceUnavailable(c, "Fitur panel belum siap.")
		return
	}
	commentID, err := strconv.ParseUint(c.Param("commentId"), 10, 64)
	if err != nil || commentID == 0 {
		helper.BadRequest(c, "ID komentar tidak valid.", nil)
		return
	}

	userID := uint64(middleware.GetUserID(c))
	role := middleware.GetUserRole(c)
	if err := h.svc.DeletePanelComment(c.Request.Context(), userID, role, commentID); err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Komentar dihapus", nil)
}

func (h *ClassicReaderController) GetSeriesMasterlist(c *gin.Context) {
	if h.svc == nil {
		helper.ServiceUnavailable(c, "Masterlist belum siap.")
		return
	}
	userID := uint64(middleware.GetUserID(c))
	role := middleware.GetUserRole(c)
	out, err := h.svc.GetSeriesMasterlist(c.Request.Context(), c.Param("id"), userID, role)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Masterlist seri", out)
}

