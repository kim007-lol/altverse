package author

import (
	"bytes"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"strconv"
	"strings"

	"aureader/backend/controllers"
	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/pkg/classic"
	"aureader/backend/pkg/media"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
)

// ClassicStudioController exposes Live-Linked Cast CRUD, AU Classic panel
// composer CRUD, slide render-upload sync, and streaming ZIP export.
type ClassicStudioController struct {
	svc services.ClassicStudioService
}

func NewClassicStudioController(svc services.ClassicStudioService) *ClassicStudioController {
	return &ClassicStudioController{svc: svc}
}

func (h *ClassicStudioController) GetSchema(c *gin.Context) {
	helper.OK(c, "Classic schema fetched", classic.SchemaPayload())
}

func (h *ClassicStudioController) ListCharacters(c *gin.Context) {
	seriesID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid series id", nil)
		return
	}
	if h.svc == nil {
		helper.ServiceUnavailable(c, "classic studio service unavailable")
		return
	}
	chars, err := h.svc.ListCharacters(c.Request.Context(), seriesID, uint64(middleware.GetUserID(c)))
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Characters fetched", gin.H{"characters": chars})
}

func (h *ClassicStudioController) UpsertCharacter(c *gin.Context) {
	seriesID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid series id", nil)
		return
	}
	var in services.ClassicCharacterInput
	if err := c.ShouldBindJSON(&in); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}
	if h.svc == nil {
		helper.ServiceUnavailable(c, "classic studio service unavailable")
		return
	}
	char, err := h.svc.UpsertCharacter(c.Request.Context(), seriesID, uint64(middleware.GetUserID(c)), in)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Character saved", gin.H{"character": char})
}

func (h *ClassicStudioController) UpdateCharacter(c *gin.Context) {
	seriesID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid series id", nil)
		return
	}
	charKey := strings.TrimSpace(c.Param("charKey"))
	if charKey == "" || len(charKey) > 64 {
		helper.BadRequest(c, "invalid charKey", nil)
		return
	}
	var in services.ClassicCharacterInput
	if err := c.ShouldBindJSON(&in); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}
	if h.svc == nil {
		helper.ServiceUnavailable(c, "classic studio service unavailable")
		return
	}
	staleUIDs, err := h.svc.UpdateCharacter(c.Request.Context(), seriesID, uint64(middleware.GetUserID(c)), charKey, in)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Character updated", gin.H{"stale_panel_uids": staleUIDs})
}

func (h *ClassicStudioController) DeleteCharacter(c *gin.Context) {
	seriesID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid series id", nil)
		return
	}
	charKey := strings.TrimSpace(c.Param("charKey"))
	if charKey == "" || len(charKey) > 64 {
		helper.BadRequest(c, "invalid charKey", nil)
		return
	}
	if h.svc == nil {
		helper.ServiceUnavailable(c, "classic studio service unavailable")
		return
	}
	staleUIDs, err := h.svc.DeleteCharacter(c.Request.Context(), seriesID, uint64(middleware.GetUserID(c)), charKey)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Character deleted", gin.H{"stale_panel_uids": staleUIDs})
}

func (h *ClassicStudioController) GetEpisodeStudio(c *gin.Context) {
	episodeID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid episode id", nil)
		return
	}
	if h.svc == nil {
		helper.ServiceUnavailable(c, "classic studio service unavailable")
		return
	}
	payload, err := h.svc.GetEpisodeStudio(c.Request.Context(), episodeID, uint64(middleware.GetUserID(c)))
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Classic studio loaded", payload)
}

func (h *ClassicStudioController) UpdateEpisodeSettings(c *gin.Context) {
	episodeID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid episode id", nil)
		return
	}
	var in services.ClassicEpisodeSettingsInput
	if err := c.ShouldBindJSON(&in); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}
	if h.svc == nil {
		helper.ServiceUnavailable(c, "classic studio service unavailable")
		return
	}
	if err := h.svc.UpdateEpisodeSettings(c.Request.Context(), episodeID, uint64(middleware.GetUserID(c)), in); err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.NoContent(c, "Classic episode settings updated")
}

func (h *ClassicStudioController) ListPanels(c *gin.Context) {
	episodeID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid episode id", nil)
		return
	}
	if h.svc == nil {
		helper.ServiceUnavailable(c, "classic studio service unavailable")
		return
	}
	panels, err := h.svc.ListPanels(c.Request.Context(), episodeID, uint64(middleware.GetUserID(c)))
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Panels fetched", gin.H{"panels": panels})
}

func bindAndGuardPanelInput(c *gin.Context) (services.ClassicPanelCreateInput, bool) {
	var in services.ClassicPanelCreateInput
	if err := c.ShouldBindJSON(&in); err != nil {
		helper.UnprocessableEntity(c, err)
		return in, false
	}
	if classic.IsBannedSkin(in.Skin) || classic.IsBannedSkin(in.Mode) {
		helper.UnprocessableEntity(c, gin.H{
			"skin": "Jenis panel atau skin ini dilarang karena berpotensi memalsukan bukti transaksi atau dokumen identitas resmi.",
		})
		return in, false
	}
	if len(in.DocJSON) > 0 && !json.Valid(in.DocJSON) {
		helper.UnprocessableEntity(c, gin.H{"doc_json": "doc_json tidak valid"})
		return in, false
	}
	return in, true
}

func (h *ClassicStudioController) CreatePanel(c *gin.Context) {
	episodeID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid episode id", nil)
		return
	}
	in, ok := bindAndGuardPanelInput(c)
	if !ok {
		return
	}
	if h.svc == nil {
		helper.ServiceUnavailable(c, "classic studio service unavailable")
		return
	}
	panel, err := h.svc.CreatePanel(c.Request.Context(), episodeID, uint64(middleware.GetUserID(c)), in)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.Created(c, "Panel created", gin.H{"panel": panel})
}

func (h *ClassicStudioController) UpdatePanel(c *gin.Context) {
	panelUID := strings.TrimSpace(c.Param("panelId"))
	if panelUID == "" || len(panelUID) > 36 {
		helper.BadRequest(c, "invalid panel id", nil)
		return
	}
	in, ok := bindAndGuardPanelInput(c)
	if !ok {
		return
	}
	if h.svc == nil {
		helper.ServiceUnavailable(c, "classic studio service unavailable")
		return
	}
	panel, err := h.svc.UpdatePanel(c.Request.Context(), uint64(middleware.GetUserID(c)), panelUID, in)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Panel updated", gin.H{"panel": panel})
}

func (h *ClassicStudioController) DuplicatePanel(c *gin.Context) {
	panelUID := strings.TrimSpace(c.Param("panelId"))
	if panelUID == "" || len(panelUID) > 36 {
		helper.BadRequest(c, "invalid panel id", nil)
		return
	}
	if h.svc == nil {
		helper.ServiceUnavailable(c, "classic studio service unavailable")
		return
	}
	panel, err := h.svc.DuplicatePanel(c.Request.Context(), uint64(middleware.GetUserID(c)), panelUID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.Created(c, "Panel duplicated", gin.H{"panel": panel})
}

func (h *ClassicStudioController) DeletePanel(c *gin.Context) {
	panelUID := strings.TrimSpace(c.Param("panelId"))
	if panelUID == "" || len(panelUID) > 36 {
		helper.BadRequest(c, "invalid panel id", nil)
		return
	}
	if h.svc == nil {
		helper.ServiceUnavailable(c, "classic studio service unavailable")
		return
	}
	if err := h.svc.DeletePanel(c.Request.Context(), uint64(middleware.GetUserID(c)), panelUID); err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.NoContent(c, "Panel deleted")
}

type reorderClassicPanelsRequest struct {
	PanelUIDs []string `json:"panel_uids" binding:"required"`
}

func (h *ClassicStudioController) ReorderPanels(c *gin.Context) {
	episodeID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid episode id", nil)
		return
	}
	var req reorderClassicPanelsRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}
	if h.svc == nil {
		helper.ServiceUnavailable(c, "classic studio service unavailable")
		return
	}
	panels, err := h.svc.ReorderPanels(c.Request.Context(), episodeID, uint64(middleware.GetUserID(c)), req.PanelUIDs)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Panels reordered", gin.H{"panels": panels})
}

func (h *ClassicStudioController) MoveOverflowPanels(c *gin.Context) {
	episodeID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid episode id", nil)
		return
	}
	var req services.ClassicMoveOverflowInput
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}
	if h.svc == nil {
		helper.ServiceUnavailable(c, "classic studio service unavailable")
		return
	}
	res, err := h.svc.MoveOverflowPanels(c.Request.Context(), episodeID, uint64(middleware.GetUserID(c)), req)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Overflow slides moved", res)
}

func classicPolicyFromSettings() media.Policy {
	return media.ClassicSlidePolicy()
}

func (h *ClassicStudioController) RenderUploadPanel(c *gin.Context) {
	panelUID := strings.TrimSpace(c.Param("panelId"))
	if panelUID == "" || len(panelUID) > 36 {
		helper.BadRequest(c, "invalid panel id", nil)
		return
	}
	if h.svc == nil {
		helper.ServiceUnavailable(c, "classic studio service unavailable")
		return
	}

	policy := classicPolicyFromSettings()
	file, err := helper.ReadUpload(c, "file", policy.MaxImageBytes)
	if err != nil {
		helper.RejectUpload(c, err, policy)
		return
	}
	docHash := strings.TrimSpace(c.PostForm("doc_hash"))
	panel, err := h.svc.RenderUploadPanel(
		c.Request.Context(),
		uint64(middleware.GetUserID(c)),
		panelUID,
		docHash,
		file.Filename,
		file.Declared,
		file.Bytes,
	)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Panel slide synced", gin.H{"panel": panel})
}

func (h *ClassicStudioController) ExportEpisodeZip(c *gin.Context) {
	episodeID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid episode id", nil)
		return
	}
	if h.svc == nil {
		helper.ServiceUnavailable(c, "classic studio service unavailable")
		return
	}

	lw := &lazyZipResponseWriter{
		c:        c,
		filename: fmt.Sprintf("altverse-episode-%d-slides.zip", episodeID),
	}
	filename, err := h.svc.ExportEpisodeZip(c.Request.Context(), episodeID, uint64(middleware.GetUserID(c)), lw)
	if err != nil {
		if !lw.started {
			controllers.HandleErr(c, err)
		}
		return
	}
	if !lw.started && filename != "" {
		lw.filename = filename
		lw.WriteHeaderOnce()
	}
}

func (h *ClassicStudioController) ListSeriesAssets(c *gin.Context) {
	seriesID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid series id", nil)
		return
	}
	if h.svc == nil {
		helper.ServiceUnavailable(c, "classic studio service unavailable")
		return
	}
	assets, err := h.svc.ListSeriesAssets(c.Request.Context(), seriesID, uint64(middleware.GetUserID(c)), c.Query("asset_type"))
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Classic assets fetched", gin.H{"assets": assets})
}

func (h *ClassicStudioController) UploadSeriesAsset(c *gin.Context) {
	seriesID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid series id", nil)
		return
	}
	if h.svc == nil {
		helper.ServiceUnavailable(c, "classic studio service unavailable")
		return
	}
	policy := media.ClassicSlidePolicy()
	file, err := helper.ReadUpload(c, "file", policy.MaxImageBytes)
	if err != nil {
		helper.RejectUpload(c, err, policy)
		return
	}
	assetType := strings.TrimSpace(c.PostForm("asset_type"))
	label := strings.TrimSpace(c.PostForm("label"))
	var charKeyPtr *string
	if ck := strings.TrimSpace(c.PostForm("char_key")); ck != "" {
		charKeyPtr = &ck
	}
	created, err := h.svc.UploadSeriesAsset(
		c.Request.Context(),
		seriesID,
		uint64(middleware.GetUserID(c)),
		assetType,
		charKeyPtr,
		label,
		file.Filename,
		file.Declared,
		file.Bytes,
	)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.Created(c, "Classic asset uploaded", gin.H{"asset": created})
}

func (h *ClassicStudioController) DeleteSeriesAsset(c *gin.Context) {
	seriesID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid series id", nil)
		return
	}
	assetID, err := strconv.ParseUint(c.Param("assetId"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid asset id", nil)
		return
	}
	if h.svc == nil {
		helper.ServiceUnavailable(c, "classic studio service unavailable")
		return
	}
	if err := h.svc.DeleteSeriesAsset(c.Request.Context(), seriesID, uint64(middleware.GetUserID(c)), assetID); err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Classic asset deleted", gin.H{"deleted": true})
}

func (h *ClassicStudioController) UploadEpisodeSlides(c *gin.Context) {
	episodeID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid episode id", nil)
		return
	}
	var req struct {
		Items []services.UploadSlideInput `json:"items" binding:"required,min=1,max=20"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}
	if h.svc == nil {
		helper.ServiceUnavailable(c, "classic studio service unavailable")
		return
	}
	panels, err := h.svc.UploadEpisodeSlides(c.Request.Context(), episodeID, uint64(middleware.GetUserID(c)), req.Items)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.Created(c, "Upload slides synced", gin.H{"panels": panels})
}

func (h *ClassicStudioController) ExportEpisodeBackup(c *gin.Context) {
	episodeID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil || episodeID == 0 {
		helper.BadRequest(c, "invalid episode id", nil)
		return
	}
	backupSvc, ok := h.svc.(services.ClassicBackupService)
	if !ok {
		helper.ServiceUnavailable(c, "classic backup service unavailable")
		return
	}
	backup, filename, err := backupSvc.ExportEpisodeBackup(c.Request.Context(), episodeID, uint64(middleware.GetUserID(c)))
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	c.Header("X-Backup-Filename", filename)
	helper.OK(c, "Classic backup exported", gin.H{
		"filename": filename,
		"backup":   backup,
	})
}

func (h *ClassicStudioController) RestoreEpisodeBackup(c *gin.Context) {
	episodeID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil || episodeID == 0 {
		helper.BadRequest(c, "invalid episode id", nil)
		return
	}
	backupSvc, ok := h.svc.(services.ClassicBackupService)
	if !ok {
		helper.ServiceUnavailable(c, "classic backup service unavailable")
		return
	}

	rawBody, err := io.ReadAll(io.LimitReader(c.Request.Body, services.ClassicBackupMaxBytes+1))
	if err != nil {
		helper.UnprocessableEntity(c, "Gagal membaca payload backup.")
		return
	}
	if len(rawBody) > services.ClassicBackupMaxBytes {
		helper.UnprocessableEntity(c, "Ukuran file backup melebihi batas maksimal 5 MB.")
		return
	}

	mode := strings.TrimSpace(c.Query("mode"))
	payload := bytes.TrimSpace(rawBody)

	// Support either envelope { "mode": "append"|"replace", "backup": { ... } } OR raw backup JSON with ?mode=
	var envelope struct {
		Mode   string          `json:"mode"`
		Backup json.RawMessage `json:"backup"`
	}
	if err := json.Unmarshal(payload, &envelope); err == nil && len(bytes.TrimSpace(envelope.Backup)) > 0 && !bytes.Equal(bytes.TrimSpace(envelope.Backup), []byte("null")) {
		payload = bytes.TrimSpace(envelope.Backup)
		if mode == "" && strings.TrimSpace(envelope.Mode) != "" {
			mode = strings.TrimSpace(envelope.Mode)
		}
	}

	res, err := backupSvc.RestoreEpisodeBackup(c.Request.Context(), episodeID, uint64(middleware.GetUserID(c)), payload, mode)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Classic backup restored", res)
}

type lazyZipResponseWriter struct {
	c        *gin.Context
	filename string
	started  bool
}

func (w *lazyZipResponseWriter) WriteHeaderOnce() {
	if w.started {
		return
	}
	w.started = true
	w.c.Header("Content-Type", "application/zip")
	w.c.Header("Content-Disposition", fmt.Sprintf(`attachment; filename="%s"`, w.filename))
	w.c.Header("X-Content-Type-Options", "nosniff")
	w.c.Header("Cache-Control", "no-store")
	w.c.Status(http.StatusOK)
}

func (w *lazyZipResponseWriter) Write(p []byte) (int, error) {
	w.WriteHeaderOnce()
	return w.c.Writer.Write(p)
}
