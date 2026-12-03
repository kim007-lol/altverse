package author

import (
	"net/http"

	"aureader/backend/pkg/modernau"

	"github.com/gin-gonic/gin"
)

// AuSchemaController menyajikan kontrak skema AU Modern. Kedua UI, Flutter dan
// web, membacanya dari sini. Dengan begitu aturan skema tidak pernah ditulis
// dua kali dan tidak pernah berbeda antar UI.
//
// Endpoint ini statis dan tidak menyentuh database, jadi aman dipanggil setiap
// Studio dibuka.
type AuSchemaController struct{}

// Get mengembalikan versi skema, katalog tipe adegan, katalog aplikasi, dan
// batas kuota per paket.
//
// Batas kuota di sini adalah CERMINAN dari aturan yang ditegakkan di
// services.validateModernQuota. Ini hanya untuk memberi tahu UI lebih awal
// supaya author tidak menulis 10 checkpoint lalu ditolak saat menyimpan.
// Server tetap menegakkan aturan sebenarnya saat simpan.
func (h *AuSchemaController) Get(c *gin.Context) {
	c.JSON(http.StatusOK, gin.H{
		"format_version":     modernau.CurrentFormatVersion,
		"scene_types":        modernau.SceneTypes,
		"author_scene_types": modernau.AuthorSceneTypes,
		"apps":               modernau.KnownApps,
		"limits": gin.H{
			"free": gin.H{
				"max_checkpoints":    3,
				"max_scenes":         15,
				"allows_call_audio":  false,
				"max_chat_apps":      1,
				"allows_second_chat": false,
			},
			"pro": gin.H{
				"max_checkpoints":    nil, // tanpa batas
				"max_scenes":         nil,
				"allows_call_audio":  true,
				"max_chat_apps":      2,
				"allows_second_chat": true,
			},
		},
		// Batas teknis yang berlaku untuk semua paket. Bukan kuota bisnis,
		// tapi batas agar dokumen tidak membengkak di luar kewajaran.
		"document_limits": gin.H{
			"max_title":      120,
			"max_city":       2000,
			"max_desc":       10000,
			"max_slug":       63,
			"max_device":     100,
			"max_page_title": 200,
			"passcode_min":   4,
			"passcode_max":   8,
			"homescreen_max": 12,
			"dock_max":       4,
		},
	})
}
