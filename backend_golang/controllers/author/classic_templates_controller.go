package author

import (
	"aureader/backend/controllers"
	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/services"
	"github.com/gin-gonic/gin"
	"strconv"
)

func (h *ClassicStudioController) templateRequest(c *gin.Context) (services.ClassicTemplatesService, uint64, uint64, bool) {
	id, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil || id == 0 {
		helper.BadRequest(c, "invalid series id", nil)
		return nil, 0, 0, false
	}
	svc, ok := h.svc.(services.ClassicTemplatesService)
	if !ok {
		helper.ServiceUnavailable(c, "template service unavailable")
		return nil, 0, 0, false
	}
	return svc, id, uint64(middleware.GetUserID(c)), true
}
func (h *ClassicStudioController) GetClassicTemplates(c *gin.Context) {
	svc, id, author, ok := h.templateRequest(c)
	if !ok {
		return
	}
	view, err := svc.GetClassicTemplates(c.Request.Context(), id, author)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Template seri dimuat", view)
}
func (h *ClassicStudioController) SaveClassicTemplates(c *gin.Context) {
	svc, id, author, ok := h.templateRequest(c)
	if !ok {
		return
	}
	var request services.ClassicTemplatesView
	if err := c.ShouldBindJSON(&request); err != nil || request.Templates == nil {
		helper.UnprocessableEntity(c, "templates harus berupa array")
		return
	}
	view, err := svc.SaveClassicTemplates(c.Request.Context(), id, author, request.Templates)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Template seri disimpan", view)
}
