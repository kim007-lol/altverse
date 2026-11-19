package admin

import (
	"aureader/backend/helper"
	"aureader/backend/services"
	"github.com/gin-gonic/gin"
)

type AIStudioController struct{ service *services.AIStudioService }

func NewAIStudioController(service *services.AIStudioService) *AIStudioController {
	return &AIStudioController{service}
}
func (h *AIStudioController) Usage(c *gin.Context) {
	data, err := h.service.Usage(c.Request.Context())
	if err != nil {
		helper.InternalError(c, "Statistik AI belum dapat dimuat.")
		return
	}
	helper.OK(c, "Pemakaian AI hari ini", data)
}
