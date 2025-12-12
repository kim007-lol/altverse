package author

import (
	"aureader/backend/errorhandler"
	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/pkg/l10n"
	"aureader/backend/services"
	"errors"
	"github.com/gin-gonic/gin"
	"net/http"
	"strconv"
)

type AIStudioController struct{ service *services.AIStudioService }

func NewAIStudioController(service *services.AIStudioService) *AIStudioController {
	return &AIStudioController{service}
}
func aiIDs(c *gin.Context) (uint64, uint64, bool) {
	id, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil || id == 0 {
		aiReply(c, nil, &errorhandler.AppError{Code: 422, ErrorCode: "source_changed", Message: "Episode atau series tidak ditemukan."}, 200)
		return 0, 0, false
	}
	return uint64(middleware.GetUserID(c)), id, true
}
func aiReply(c *gin.Context, data any, err error, status int) {
	locale := helper.RequestLocale(c)
	if err == nil {
		c.JSON(status, helper.Response{Success: true, Message: l10n.TranslateMessage(locale, "Perubahan AI diproses."), Data: data})
		return
	}
	code, message, httpStatus := "invalid_output", "Fitur AI belum dapat diproses. Draf tetap aman; coba lagi nanti.", 500
	var app *errorhandler.AppError
	if errors.As(err, &app) {
		httpStatus = app.Code
		message = app.Message
		if app.ErrorCode != "" {
			code = app.ErrorCode
		} else {
			switch httpStatus {
			case 401:
				code = "unauthorized"
			case 403:
				code = "forbidden"
			case 404:
				code = "not_found"
			case 503:
				code = "provider_unavailable"
			}
		}
		if httpStatus == 409 && code == "invalid_output" {
			code = "revision_conflict"
		}
	}
	c.JSON(httpStatus, helper.Response{Success: false, Message: l10n.TranslateMessage(locale, message), Data: gin.H{"code": code}})
}
func aiBind(c *gin.Context, out any) bool {
	c.Request.Body = http.MaxBytesReader(c.Writer, c.Request.Body, 256<<10)
	if c.ShouldBindJSON(out) != nil {
		aiReply(c, nil, &errorhandler.AppError{Code: 422, ErrorCode: "invalid_output", Message: "Data belum dapat dibaca. Periksa isian lalu coba lagi."}, 200)
		return false
	}
	return true
}
func (h *AIStudioController) State(c *gin.Context) {
	a, id, ok := aiIDs(c)
	if !ok {
		return
	}
	data, err := h.service.State(c.Request.Context(), a, id)
	aiReply(c, data, err, 200)
}
func (h *AIStudioController) Memory(c *gin.Context) {
	a, id, ok := aiIDs(c)
	if !ok {
		return
	}
	data, err := h.service.Memory(c.Request.Context(), a, id)
	aiReply(c, data, err, 200)
}
func (h *AIStudioController) SaveMemory(c *gin.Context) {
	a, id, ok := aiIDs(c)
	if !ok {
		return
	}
	var in services.AIMemoryInput
	if !aiBind(c, &in) {
		return
	}
	data, err := h.service.SaveBible(c.Request.Context(), a, id, in)
	aiReply(c, data, err, 200)
}
func (h *AIStudioController) Blueprint(c *gin.Context) {
	a, id, ok := aiIDs(c)
	if !ok {
		return
	}
	var in services.AIBlueprintInput
	if !aiBind(c, &in) {
		return
	}
	data, err := h.service.SaveBlueprint(c.Request.Context(), a, id, in)
	aiReply(c, data, err, 200)
}
func (h *AIStudioController) Start(action string) gin.HandlerFunc {
	return func(c *gin.Context) {
		a, id, ok := aiIDs(c)
		if !ok {
			return
		}
		var in services.AIStartInput
		if !aiBind(c, &in) {
			return
		}
		data, err := h.service.Start(c.Request.Context(), a, id, action, in)
		aiReply(c, data, err, 202)
	}
}
func (h *AIStudioController) Apply(c *gin.Context) {
	a, id, ok := aiIDs(c)
	if !ok {
		return
	}
	var in services.AIApplyInput
	if !aiBind(c, &in) {
		return
	}
	data, err := h.service.Apply(c.Request.Context(), a, id, in)
	aiReply(c, data, err, 200)
}
func (h *AIStudioController) Undo(c *gin.Context) {
	a, id, ok := aiIDs(c)
	if !ok {
		return
	}
	var in services.AIUndoInput
	if !aiBind(c, &in) {
		return
	}
	data, err := h.service.Undo(c.Request.Context(), a, id, in)
	aiReply(c, data, err, 200)
}
func (h *AIStudioController) Recap(c *gin.Context) {
	a, id, ok := aiIDs(c)
	if !ok {
		return
	}
	var in services.AIRecapInput
	if !aiBind(c, &in) {
		return
	}
	data, err := h.service.SaveRecap(c.Request.Context(), a, id, in)
	aiReply(c, data, err, 200)
}
func (h *AIStudioController) Job(c *gin.Context) {
	a, id, ok := aiIDs(c)
	if !ok {
		return
	}
	data, err := h.service.Job(c.Request.Context(), a, id, c.Param("jobId"))
	aiReply(c, data, err, 200)
}
func (h *AIStudioController) JobByRequest(c *gin.Context) {
	a, id, ok := aiIDs(c)
	if !ok {
		return
	}
	data, err := h.service.JobByRequest(c.Request.Context(), a, id, c.Param("requestId"))
	aiReply(c, data, err, 200)
}
func (h *AIStudioController) Cancel(c *gin.Context) {
	a, id, ok := aiIDs(c)
	if !ok {
		return
	}
	data, err := h.service.Cancel(c.Request.Context(), a, id, c.Param("jobId"))
	aiReply(c, data, err, 200)
}
func (h *AIStudioController) Attachment(c *gin.Context) {
	a, id, ok := aiIDs(c)
	if !ok {
		return
	}
	file, err := helper.ReadUpload(c, "file", 5<<20)
	if err != nil {
		aiReply(c, nil, &errorhandler.AppError{Code: 422, ErrorCode: "invalid_output", Message: "Pilih screenshot JPG, PNG, atau WebP maksimal 5 MB."}, 200)
		return
	}
	data, err := h.service.UploadAttachment(c.Request.Context(), a, id, c.PostForm("request_id"), file.Filename, file.Declared, file.Bytes)
	aiReply(c, data, err, 201)
}
