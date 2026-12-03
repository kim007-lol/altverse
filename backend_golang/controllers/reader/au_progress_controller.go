package reader

import (
	"encoding/json"
	"errors"
	"math"
	"strings"

	"aureader/backend/controllers"
	"aureader/backend/errorhandler"
	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/models"
	"aureader/backend/repositories"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

// AuProgressController menyinkronkan posisi baca AU antara perangkat.
//
// Auto-save di klien (SharedPreferences dan localStorage) tetap menjadi jalur
// cepat supaya membaca tidak pernah tersendat jaringan. Endpoint ini adalah
// jaring pengamannya: pembaca yang mulai di ponsel lalu membuka web melanjutkan
// dari titik yang sama.
type AuProgressController struct {
	db         *gorm.DB
	unlockSvc  services.UnlockService
	episodeSvc services.EpisodeService
}

func NewAuProgressController(db *gorm.DB, unlockSvc services.UnlockService, episodeSvc services.EpisodeService) *AuProgressController {
	return &AuProgressController{db: db, unlockSvc: unlockSvc, episodeSvc: episodeSvc}
}

// AuProgressState adalah posisi baca pembaca. Bentuknya sengaja longgar dan
// disimpan sebagai JSONB, karena field-nya bertambah seiring fitur baru tanpa
// perlu migrasi kolom.
//
// Mode "modern" memakai checkpoint, scene, dan state ponsel.
// Mode "classic" memakai posisi blok dan offset gulir.
type AuProgressState struct {
	FlowState        json.RawMessage `json:"flow_state,omitempty"`
	Revision         int64           `json:"revision,omitempty"`
	Mode             string          `json:"mode"` // modern | classic
	CheckpointIdx    int             `json:"checkpoint_idx,omitempty"`
	SceneIdx         int             `json:"scene_idx,omitempty"`
	RevealedMessages int             `json:"revealed_messages,omitempty"`
	PinUnlocked      bool            `json:"pin_unlocked,omitempty"`
	ActiveApp        string          `json:"active_app,omitempty"`
	PhoneScreen      string          `json:"phone_screen,omitempty"`
	UnlockedNotes    []string        `json:"unlocked_notes,omitempty"`
	LastReadBlock    int             `json:"last_read_block,omitempty"`
	ScrollOffset     float64         `json:"scroll_offset,omitempty"`
	ProgressPercent  float64         `json:"progress_percent,omitempty"`
}

// validateAuProgressMode memastikan mode hanya salah satu dari yang didukung.
// Pesannya ramah pengguna karena bisa muncul di antarmuka.
func validateAuProgressMode(mode string) error {
	switch strings.TrimSpace(mode) {
	case "modern", "classic":
		return nil
	}
	return errorhandler.NewValidation("Jenis progres bacaan tidak dikenali.")
}

// validateAuProgressState memeriksa mode sekaligus batas wajar setiap field
// numerik dan string agar state rusak/ekstrem tidak mencemari database.
func validateAuProgressState(state *AuProgressState) error {
	if state == nil {
		return errorhandler.NewValidation("Data progres bacaan tidak boleh kosong.")
	}
	if state.Revision < 0 || len(state.FlowState) > 1<<20 {
		return errorhandler.NewValidation("Ukuran atau revisi progres alur tidak valid.")
	}
	if len(state.FlowState) > 0 {
		var flow map[string]any
		if json.Unmarshal(state.FlowState, &flow) != nil || flow == nil {
			return errorhandler.NewValidation("Progres alur harus berupa objek JSON.")
		}
	}
	if err := validateAuProgressMode(state.Mode); err != nil {
		return err
	}
	if state.CheckpointIdx < 0 || state.CheckpointIdx > 500 ||
		state.SceneIdx < 0 || state.SceneIdx > 5000 ||
		state.RevealedMessages < 0 || state.RevealedMessages > 50000 ||
		state.LastReadBlock < 0 || state.LastReadBlock > 50000 {
		return errorhandler.NewValidation("Posisi progres bacaan di luar batas yang wajar.")
	}
	if math.IsNaN(state.ScrollOffset) || math.IsInf(state.ScrollOffset, 0) ||
		state.ScrollOffset < 0 || state.ScrollOffset > 1e7 ||
		math.IsNaN(state.ProgressPercent) || math.IsInf(state.ProgressPercent, 0) ||
		state.ProgressPercent < 0 || state.ProgressPercent > 100 {
		return errorhandler.NewValidation("Persentase atau posisi gulir tidak valid.")
	}
	if len(state.ActiveApp) > 64 || len(state.PhoneScreen) > 64 || len(state.UnlockedNotes) > 500 {
		return errorhandler.NewValidation("Ukuran state ponsel melebihi batas.")
	}
	for _, noteID := range state.UnlockedNotes {
		if len(noteID) > 128 {
			return errorhandler.NewValidation("Identitas catatan tersimpan terlalu panjang.")
		}
	}
	return nil
}

// resolveTargets mengurai parameter :id (numerik/slug) dan :episodeId
// (episode_number/id) menjadi ID numerik database untuk Get dan Save.
func (h *AuProgressController) resolveTargets(c *gin.Context) (uint64, uint64, error) {
	seriesParam := c.Param("id")
	var seriesID uint64
	if id, err := parseUintParam(c, "id"); err == nil {
		seriesID = id
	} else if h.episodeSvc != nil {
		series, sErr := h.episodeSvc.GetSeriesByIdentifier(seriesParam)
		if sErr != nil || series == nil {
			return 0, 0, errorhandler.NewNotFound("Series tidak ditemukan.")
		}
		seriesID = series.ID
	} else {
		return 0, 0, err
	}

	epParam := c.Param("episodeId")
	// Canonical players pass a database id. A number-first shared URL such as
	// episode 12 can point elsewhere, so callers state this intent explicitly.
	if c.Query("by") == "id" {
		episodeID, err := parsePositiveUint(epParam)
		return seriesID, episodeID, err
	}
	if h.episodeSvc != nil {
		if ep, epErr := h.episodeSvc.GetBySeriesAndIdentifier(seriesID, epParam); epErr == nil && ep != nil {
			return seriesID, ep.ID, nil
		}
	}
	episodeID, err := parseUintParam(c, "episodeId")
	if err != nil {
		return 0, 0, err
	}
	return seriesID, episodeID, nil
}

// Get mengembalikan progres baca tersimpan untuk satu episode.
//
// Balasan 200 dengan au_state null berarti pembaca belum pernah menyinkronkan
// progres. Itu bukan error; klien memakai state lokalnya.
func (h *AuProgressController) Get(c *gin.Context) {
	if h.db == nil {
		controllers.HandleErr(c, errorhandler.NewInternalError("Penyimpanan progres belum siap."))
		return
	}
	userID := uint64(middleware.GetUserID(c))
	seriesID, episodeID, err := h.resolveTargets(c)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	if _, err := checkEpisodeReadableAccess(c, h.unlockSvc, h.episodeSvc, userID, seriesID, episodeID); err != nil {
		controllers.HandleErr(c, err)
		return
	}

	var row models.ReadingHistory
	err = h.db.
		Where("user_id = ? AND episode_id = ?", userID, episodeID).
		First(&row).Error
	if err != nil {
		if err == gorm.ErrRecordNotFound {
			helper.OK(c, "Belum ada progres bacaan tersimpan", gin.H{"au_state": nil})
			return
		}
		controllers.HandleErr(c, errorhandler.NewInternalError("Progres bacaan tidak bisa dimuat."))
		return
	}

	if row.AuState == nil || strings.TrimSpace(*row.AuState) == "" {
		helper.OK(c, "Belum ada progres bacaan tersimpan", gin.H{"au_state": nil})
		return
	}

	var state AuProgressState
	if err := json.Unmarshal([]byte(*row.AuState), &state); err != nil {
		// State rusak diperlakukan sama seperti belum ada state. Klien akan
		// memakai state lokalnya, jadi pembaca tidak kehilangan posisi.
		helper.OK(c, "Progres bacaan tersimpan tidak terbaca", gin.H{"au_state": nil})
		return
	}
	var episode models.Episode
	if err := h.db.Select("id", "modern_published", "modern_published_revision").
		Where("id = ? AND series_id = ? AND deleted_at IS NULL", episodeID, seriesID).First(&episode).Error; err != nil {
		controllers.HandleErr(c, errorhandler.NewInternalError("Versi bacaan tidak bisa diperiksa."))
		return
	}
	if episode.ModernPublished != nil && (state.Mode != "modern" || state.Revision != episode.ModernPublishedRevision) {
		helper.OK(c, "Cerita telah diperbarui. Mulai dari versi bacaan terbaru.", gin.H{"au_state": nil, "revision": episode.ModernPublishedRevision})
		return
	}
	helper.OK(c, "Progres bacaan dimuat", gin.H{
		"au_state":   state,
		"updated_at": row.UpdatedAt,
	})
}

// Save menyimpan progres baca untuk satu episode.
//
// Idempoten: kiriman berulang menimpa state lama. Dipanggil dengan debounce
// dari klien, jadi tidak perlu membedakan create dan update di sisi pemanggil.
func (h *AuProgressController) Save(c *gin.Context) {
	if h.db == nil {
		controllers.HandleErr(c, errorhandler.NewInternalError("Penyimpanan progres belum siap."))
		return
	}
	userID := uint64(middleware.GetUserID(c))
	seriesID, episodeID, err := h.resolveTargets(c)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}

	var state AuProgressState
	if err := c.ShouldBindJSON(&state); err != nil {
		controllers.HandleErr(c, errorhandler.NewValidation("Progres bacaan bukan format yang dikenali."))
		return
	}
	if err := validateAuProgressState(&state); err != nil {
		controllers.HandleErr(c, err)
		return
	}
	state.Mode = strings.TrimSpace(state.Mode)

	access, err := checkEpisodeReadableAccess(c, h.unlockSvc, h.episodeSvc, userID, seriesID, episodeID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}

	raw, err := json.Marshal(state)
	if err != nil {
		controllers.HandleErr(c, errorhandler.NewInternalError("Progres bacaan tidak bisa disimpan."))
		return
	}
	payload := string(raw)

	row := models.ReadingHistory{
		UserID:       userID,
		EpisodeID:    episodeID,
		LastReadPage: max(1, state.CheckpointIdx+1),
		AuState:      &payload,
	}
	if state.ProgressPercent > 0 {
		row.ProgressPercentage = state.ProgressPercent
	}

	allowDraft := access.IsOwn || middleware.GetUserRole(c) == "admin"
	if err := repositories.SaveAUProgress(h.db, &row, seriesID, strings.TrimSpace(state.Mode), state.Revision, allowDraft); err != nil {
		if errors.Is(err, repositories.ErrAUProgressRevision) {
			controllers.HandleErr(c, errorhandler.NewConflict("Cerita telah diperbarui. Muat ulang bacaan sebelum menyinkronkan progres."))
			return
		}
		if errors.Is(err, gorm.ErrRecordNotFound) {
			controllers.HandleErr(c, errorhandler.NewNotFound("Episode tidak ditemukan."))
			return
		}
		controllers.HandleErr(c, errorhandler.NewInternalError("Progres bacaan tidak bisa disimpan."))
		return
	}
	helper.OK(c, "Progres bacaan tersimpan", gin.H{"saved": true})
}

// parsePositiveUint membaca string sebagai angka positif tanpa tanda. Pesan
// error dibuat ramah pengguna karena bisa muncul di antarmuka pembaca.
//
// Dipisah dari parseUintParam supaya logikanya bisa diuji tanpa gin.Context.
func parsePositiveUint(raw string) (uint64, error) {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return 0, errorhandler.NewValidation("Alamat episode tidak lengkap.")
	}
	var n uint64
	for _, ch := range trimmed {
		if ch < '0' || ch > '9' {
			return 0, errorhandler.NewValidation("Alamat episode tidak dikenali.")
		}
		// Jaga supaya angka raksasa tidak overflow diam-diam.
		if n > (1<<63)/10 {
			return 0, errorhandler.NewValidation("Alamat episode tidak dikenali.")
		}
		n = n*10 + uint64(ch-'0')
	}
	if n == 0 {
		return 0, errorhandler.NewValidation("Alamat episode tidak dikenali.")
	}
	return n, nil
}

// parseUintParam membaca parameter path sebagai angka positif.
func parseUintParam(c *gin.Context, name string) (uint64, error) {
	return parsePositiveUint(c.Param(name))
}
