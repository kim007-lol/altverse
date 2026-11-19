package admin

import (
	"encoding/json"

	"aureader/backend/helper"
	"aureader/backend/pkg/platformsettings"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

// SettingsController exposes the runtime platform settings persisted in
// sys_settings. Values are cached by the platformsettings package and consumed
// by the withdrawal, unlock and tip paths.
type SettingsController struct{ db *gorm.DB }

func NewSettingsController(db *gorm.DB) *SettingsController {
	return &SettingsController{db: db}
}

// GetSettings returns the current platform settings.
func (h *SettingsController) GetSettings(c *gin.Context) {
	helper.OK(c, "Settings fetched", platformsettings.Load(h.db))
}

// UpdateSettings merges the provided fields into the persisted settings.
// Unknown keys are ignored; only the documented fields can be changed.
func (h *SettingsController) UpdateSettings(c *gin.Context) {
	var body struct {
		Settings json.RawMessage `json:"settings" binding:"required"`
	}
	if err := c.ShouldBindJSON(&body); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}

	incoming := make(map[string]any)
	if err := json.Unmarshal(body.Settings, &incoming); err != nil {
		helper.BadRequest(c, "invalid settings JSON", nil)
		return
	}

	current := platformsettings.Load(h.db)
	currentJSON, err := json.Marshal(current)
	if err != nil {
		helper.InternalError(c, "Failed to read settings")
		return
	}
	merged := make(map[string]any)
	if err := json.Unmarshal(currentJSON, &merged); err != nil {
		helper.InternalError(c, "Failed to read settings")
		return
	}
	// Daftar putih: hanya kunci terdokumentasi yang boleh ditimpa dari klien.
	// Kunci media ikut di sini supaya batas upload + kebijakan kompresi yang
	// dibaca GET /author/uploads/limits bisa diubah admin tanpa migrasi DB.
	for _, key := range []string{
		"min_withdrawal_idr",
		"platform_fee_percent",
		"max_tips_per_day",
		"maintenance_mode",
		"coin_to_idr_rate",
		"max_image_mb",
		"max_audio_mb",
		"image_max_edge",
		"image_jpeg_quality",
		"audio_max_seconds",
		"audio_bitrate_kbps",
		"media_compress",
		"coin_packages",
		"author_pro_packages",
		"external_trusted_domains",
		"external_blocked_domains",
		"external_shortener_domains",
		"external_allow_custom_domains",
		"ai_studio_enabled", "ai_free_daily_chat_limit", "ai_pro_daily_chat_limit",
		"ai_free_daily_apply_limit", "ai_pro_daily_apply_limit", "ai_free_daily_digest_limit", "ai_pro_daily_digest_limit",
		"ai_max_prompt_chars", "ai_vision_digest_max_images_per_episode", "ai_max_output_tokens",
	} {
		if v, ok := incoming[key]; ok {
			merged[key] = v
		}
	}

	mergedJSON, err := json.Marshal(merged)
	if err != nil {
		helper.BadRequest(c, "invalid settings JSON", nil)
		return
	}
	var next platformsettings.Settings
	if err := json.Unmarshal(mergedJSON, &next); err != nil {
		helper.BadRequest(c, "invalid settings JSON", nil)
		return
	}

	saved, err := platformsettings.Save(h.db, next)
	if err != nil {
		helper.BadRequest(c, err.Error(), nil)
		return
	}
	helper.OK(c, "Settings updated", saved)
}
