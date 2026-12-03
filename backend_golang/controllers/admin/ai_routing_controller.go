package admin

import (
	"context"
	"encoding/json"
	"io"
	"net/http"
	"strconv"

	"aureader/backend/controllers"
	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/services"
	"github.com/gin-gonic/gin"
)

type AIRoutingAdminService interface {
	List(context.Context) (services.AIRoutingList, error)
	CreateProvider(context.Context, services.AIRoutingProviderInput) (services.AIRoutingProviderView, error)
	UpdateProvider(context.Context, uint64, services.AIRoutingProviderInput) error
	DeleteProvider(context.Context, uint64, int64) error
	CreateKey(context.Context, uint64, services.AIRoutingKeyInput) (services.AIRoutingKeyView, error)
	UpdateKey(context.Context, uint64, services.AIRoutingKeyInput) error
	DeleteKey(context.Context, uint64, int64) error
	Test(context.Context, uint64, int64) (map[string]any, error)
}
type AIRoutingController struct{ service AIRoutingAdminService }

func NewAIRoutingController(service AIRoutingAdminService) *AIRoutingController {
	return &AIRoutingController{service: service}
}
func (h *AIRoutingController) ready(c *gin.Context) bool {
	c.Header("Cache-Control", "no-store, private")
	c.Header("Pragma", "no-cache")
	// Defense in depth: credential endpoints remain admin-only even if mounted
	// accidentally outside the protected group during a future routing change.
	if middleware.GetUserRole(c) != "admin" {
		helper.Forbidden(c, "Hanya admin yang dapat mengelola penyedia AI.")
		return false
	}
	if h.service == nil {
		helper.ServiceUnavailable(c, "Pengelolaan penyedia AI belum tersedia.")
		return false
	}
	return true
}
func routingID(c *gin.Context) (uint64, bool) {
	id, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil || id == 0 {
		helper.BadRequest(c, "Identitas penyedia atau key tidak valid.", nil)
		return 0, false
	}
	return id, true
}
func bindAIRouting(c *gin.Context, out any) bool {
	c.Request.Body = http.MaxBytesReader(c.Writer, c.Request.Body, 12<<10)
	decoder := json.NewDecoder(c.Request.Body)
	decoder.DisallowUnknownFields()
	if err := decoder.Decode(out); err != nil {
		helper.UnprocessableEntity(c, map[string]string{"configuration": "Isian konfigurasi tidak valid atau terlalu besar. Periksa formulir lalu coba lagi."})
		return false
	}
	if err := decoder.Decode(&struct{}{}); err != io.EOF {
		helper.UnprocessableEntity(c, map[string]string{"configuration": "Kirim satu formulir konfigurasi yang lengkap."})
		return false
	}
	return true
}
func (h *AIRoutingController) List(c *gin.Context) {
	if !h.ready(c) {
		return
	}
	data, err := h.service.List(c.Request.Context())
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Daftar penyedia AI", data)
}
func (h *AIRoutingController) CreateProvider(c *gin.Context) {
	if !h.ready(c) {
		return
	}
	var in services.AIRoutingProviderInput
	if !bindAIRouting(c, &in) {
		return
	}
	data, err := h.service.CreateProvider(c.Request.Context(), in)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.Created(c, "Penyedia tersimpan dan konfigurasi langsung berlaku.", data)
}
func (h *AIRoutingController) UpdateProvider(c *gin.Context) {
	if !h.ready(c) {
		return
	}
	id, ok := routingID(c)
	if !ok {
		return
	}
	var in services.AIRoutingProviderInput
	if !bindAIRouting(c, &in) {
		return
	}
	if err := h.service.UpdateProvider(c.Request.Context(), id, in); err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.NoContent(c, "Konfigurasi penyedia langsung berlaku untuk permintaan berikutnya.")
}
func (h *AIRoutingController) DeleteProvider(c *gin.Context) {
	if !h.ready(c) {
		return
	}
	id, ok := routingID(c)
	if !ok {
		return
	}
	var in struct {
		ExpectedRevision int64 `json:"expected_revision"`
	}
	if !bindAIRouting(c, &in) {
		return
	}
	if err := h.service.DeleteProvider(c.Request.Context(), id, in.ExpectedRevision); err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.NoContent(c, "Penyedia dihapus dari rotasi dan kredensialnya dilepas.")
}
func (h *AIRoutingController) CreateKey(c *gin.Context) {
	if !h.ready(c) {
		return
	}
	id, ok := routingID(c)
	if !ok {
		return
	}
	var in services.AIRoutingKeyInput
	if !bindAIRouting(c, &in) {
		return
	}
	data, err := h.service.CreateKey(c.Request.Context(), id, in)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.Created(c, "API key tersimpan aman dan langsung ikut rotasi bila diaktifkan.", data)
}
func (h *AIRoutingController) UpdateKey(c *gin.Context) {
	if !h.ready(c) {
		return
	}
	id, ok := routingID(c)
	if !ok {
		return
	}
	var in services.AIRoutingKeyInput
	if !bindAIRouting(c, &in) {
		return
	}
	if err := h.service.UpdateKey(c.Request.Context(), id, in); err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.NoContent(c, "API key diperbarui. Konfigurasi baru langsung berlaku.")
}
func (h *AIRoutingController) DeleteKey(c *gin.Context) {
	if !h.ready(c) {
		return
	}
	id, ok := routingID(c)
	if !ok {
		return
	}
	var in struct {
		ExpectedRevision int64 `json:"expected_revision"`
	}
	if !bindAIRouting(c, &in) {
		return
	}
	if err := h.service.DeleteKey(c.Request.Context(), id, in.ExpectedRevision); err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.NoContent(c, "API key dihapus dan tidak lagi dipilih untuk permintaan baru.")
}
func (h *AIRoutingController) Test(c *gin.Context) {
	if !h.ready(c) {
		return
	}
	id, ok := routingID(c)
	if !ok {
		return
	}
	var in struct {
		ExpectedRevision int64 `json:"expected_revision"`
	}
	if !bindAIRouting(c, &in) {
		return
	}
	data, err := h.service.Test(c.Request.Context(), id, in.ExpectedRevision)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Pemeriksaan key selesai. Status berdasarkan respons provider, bukan perkiraan saldo.", data)
}
