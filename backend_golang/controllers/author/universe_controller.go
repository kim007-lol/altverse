package author

import (
	"strconv"
	"strings"

	"aureader/backend/controllers"
	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
)

type UniverseController struct {
	universeSvc services.UniverseService
	castSvc     services.UnifiedCastService
}

func NewUniverseController(universeSvc services.UniverseService, castSvc services.UnifiedCastService) *UniverseController {
	return &UniverseController{
		universeSvc: universeSvc,
		castSvc:     castSvc,
	}
}

func (h *UniverseController) ListUniverses(c *gin.Context) {
	if h.universeSvc == nil {
		helper.ServiceUnavailable(c, "universe service unavailable")
		return
	}
	authorID := uint64(middleware.GetUserID(c))
	list, err := h.universeSvc.ListByAuthor(c.Request.Context(), authorID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Universes fetched", gin.H{"universes": list})
}

func (h *UniverseController) CreateUniverse(c *gin.Context) {
	if h.universeSvc == nil {
		helper.ServiceUnavailable(c, "universe service unavailable")
		return
	}
	var in services.UniverseInput
	if err := c.ShouldBindJSON(&in); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}
	authorID := uint64(middleware.GetUserID(c))
	created, err := h.universeSvc.Create(c.Request.Context(), authorID, in)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.Created(c, "Universe created", gin.H{"universe": created})
}

func (h *UniverseController) GetUniverse(c *gin.Context) {
	id, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil || id == 0 {
		helper.BadRequest(c, "invalid universe id", nil)
		return
	}
	if h.universeSvc == nil {
		helper.ServiceUnavailable(c, "universe service unavailable")
		return
	}
	detail, err := h.universeSvc.GetDetail(c.Request.Context(), id, uint64(middleware.GetUserID(c)))
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Universe fetched", gin.H{"universe": detail})
}

func (h *UniverseController) UpdateUniverse(c *gin.Context) {
	id, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil || id == 0 {
		helper.BadRequest(c, "invalid universe id", nil)
		return
	}
	var in services.UniverseInput
	if err := c.ShouldBindJSON(&in); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}
	if h.universeSvc == nil {
		helper.ServiceUnavailable(c, "universe service unavailable")
		return
	}
	updated, err := h.universeSvc.Update(c.Request.Context(), id, uint64(middleware.GetUserID(c)), in)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Universe updated", gin.H{"universe": updated})
}

func (h *UniverseController) DeleteUniverse(c *gin.Context) {
	id, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil || id == 0 {
		helper.BadRequest(c, "invalid universe id", nil)
		return
	}
	if h.universeSvc == nil {
		helper.ServiceUnavailable(c, "universe service unavailable")
		return
	}
	if err := h.universeSvc.Delete(c.Request.Context(), id, uint64(middleware.GetUserID(c))); err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.NoContent(c, "Universe deleted")
}

func (h *UniverseController) ListUniverseCharacters(c *gin.Context) {
	id, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil || id == 0 {
		helper.BadRequest(c, "invalid universe id", nil)
		return
	}
	if h.universeSvc == nil {
		helper.ServiceUnavailable(c, "universe service unavailable")
		return
	}
	chars, err := h.universeSvc.ListCharacters(c.Request.Context(), id, uint64(middleware.GetUserID(c)))
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Universe characters fetched", gin.H{"characters": chars})
}

func (h *UniverseController) UpsertUniverseCharacter(c *gin.Context) {
	id, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil || id == 0 {
		helper.BadRequest(c, "invalid universe id", nil)
		return
	}
	var in services.ClassicCharacterInput
	if err := c.ShouldBindJSON(&in); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}
	if h.universeSvc == nil {
		helper.ServiceUnavailable(c, "universe service unavailable")
		return
	}
	saved, err := h.universeSvc.UpsertCharacter(c.Request.Context(), id, uint64(middleware.GetUserID(c)), in)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Universe character saved", gin.H{"character": saved})
}

func (h *UniverseController) DeleteUniverseCharacter(c *gin.Context) {
	id, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil || id == 0 {
		helper.BadRequest(c, "invalid universe id", nil)
		return
	}
	charKey := strings.TrimSpace(c.Param("charKey"))
	if charKey == "" || len(charKey) > 64 {
		helper.BadRequest(c, "invalid charKey", nil)
		return
	}
	if h.universeSvc == nil {
		helper.ServiceUnavailable(c, "universe service unavailable")
		return
	}
	if err := h.universeSvc.DeleteCharacter(c.Request.Context(), id, uint64(middleware.GetUserID(c)), charKey); err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.NoContent(c, "Universe character deleted")
}

func (h *UniverseController) ListCastSources(c *gin.Context) {
	if h.castSvc == nil {
		helper.ServiceUnavailable(c, "unified cast service unavailable")
		return
	}
	payload, err := h.castSvc.ListCastSources(c.Request.Context(), uint64(middleware.GetUserID(c)))
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Cast sources fetched", payload)
}

func (h *UniverseController) ImportClassicCharacters(c *gin.Context) {
	seriesID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil || seriesID == 0 {
		helper.BadRequest(c, "invalid series id", nil)
		return
	}
	var in services.ImportCastInput
	if err := c.ShouldBindJSON(&in); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}
	if h.castSvc == nil {
		helper.ServiceUnavailable(c, "unified cast service unavailable")
		return
	}
	res, err := h.castSvc.ImportClassicCharacters(c.Request.Context(), seriesID, uint64(middleware.GetUserID(c)), in)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Classic characters imported", res)
}

func (h *UniverseController) ImportModernCharacters(c *gin.Context) {
	seriesID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil || seriesID == 0 {
		helper.BadRequest(c, "invalid series id", nil)
		return
	}
	var in services.ImportModernCastInput
	if err := c.ShouldBindJSON(&in); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}
	if h.castSvc == nil {
		helper.ServiceUnavailable(c, "unified cast service unavailable")
		return
	}
	res, err := h.castSvc.ImportModernCharacters(c.Request.Context(), seriesID, uint64(middleware.GetUserID(c)), in)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Modern characters imported", res)
}
