package reader

import (
	"encoding/json"
	"strconv"
	"strings"

	"aureader/backend/controllers"
	"aureader/backend/dto"
	"aureader/backend/errorhandler"
	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/models"
	"aureader/backend/pkg/modernau"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
)

// previewPageCount is how many pages a reader sees for free on a locked episode.
const previewPageCount = 1

type ReadingController struct {
	episodeSvc  services.EpisodeService
	trackingSvc services.TrackingService
	unlockSvc   services.UnlockService
	socialSvc   services.SocialService
	activitySvc services.ActivityService
}

func NewReadingController(
	episodeSvc services.EpisodeService,
	trackingSvc services.TrackingService,
	unlockSvc services.UnlockService,
	socialSvc services.SocialService,
	activitySvc services.ActivityService,
) *ReadingController {
	return &ReadingController{
		episodeSvc:  episodeSvc,
		trackingSvc: trackingSvc,
		unlockSvc:   unlockSvc,
		socialSvc:   socialSvc,
		activitySvc: activitySvc,
	}
}

// ReadEpisode melayani GET /episodes/:id/read. Route ini dulu mengembalikan
// seluruh halaman tanpa cek akses, sehingga paywall episode premium bisa
// dilewati - sekarang memakai aturan yang sama dengan ReadEpisodeNested.
func (h *ReadingController) ReadEpisode(c *gin.Context) {
	episodeID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "Episode tidak ditemukan.", nil)
		return
	}

	ep, err := h.episodeSvc.GetByID(episodeID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}

	userID := uint64(middleware.GetUserID(c))
	access, err := h.unlockSvc.GetAccess(userID, episodeID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	// Episode draft/scheduled bukan konten publik, meski id-nya ditebak.
	series, seriesErr := h.episodeSvc.GetSeriesByID(ep.SeriesID)
	if seriesErr != nil || series == nil || !canReadEpisode(c, ep, access) ||
		(series.Status == "draft" && !access.IsOwn && middleware.GetUserRole(c) != "admin") {
		helper.NotFound(c, "Episode tidak ditemukan.")
		return
	}

	pages, err := h.episodeSvc.GetPages(episodeID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}

	resp := gin.H{"episode": ep, "locked": !access.HasAccess(), "series_slug": series.Slug}
	h.attachAuPayload(c, resp, series, ep, access.HasAccess())
	if access.HasAccess() {
		resp["pages"] = pages
		var uidPtr *uint64
		if userID > 0 {
			uidPtr = &userID
		}
		if h.trackingSvc != nil {
			_ = h.trackingSvc.LogView(episodeID, uidPtr, c.ClientIP())
		}
		if userID > 0 {
			h.recordRead(userID, access)
		}
	} else {
		resp["preview_pages"] = previewPages(pages)
	}

	helper.OK(c, "Episode fetched", resp)
}

// ReadEpisodeNested serves the reader's episode view at
// GET /reader/series/:id/episodes/:episodeId. It enforces the paywall: premium
// episodes the reader has not unlocked return only a short preview plus metadata.
func (h *ReadingController) ReadEpisodeNested(c *gin.Context) {
	seriesParam := c.Param("id")
	series, err := h.episodeSvc.GetSeriesByIdentifier(seriesParam)
	if err != nil || series == nil {
		helper.NotFound(c, "Series tidak ditemukan.")
		return
	}
	seriesID := series.ID

	episodeParam := c.Param("episodeId")
	ep, err := h.episodeSvc.GetBySeriesAndIdentifier(seriesID, episodeParam)
	if err != nil || ep == nil {
		controllers.HandleErr(c, err)
		return
	}
	episodeID := ep.ID

	// Jangan biarkan episode dari seri lain dibaca lewat id seri yang salah.
	if ep.SeriesID != seriesID {
		helper.NotFound(c, "Episode tidak ditemukan.")
		return
	}

	userID := uint64(middleware.GetUserID(c))
	access, err := h.unlockSvc.GetAccess(userID, episodeID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	series, seriesErr := h.episodeSvc.GetSeriesByID(ep.SeriesID)
	if seriesErr != nil || series == nil || !canReadEpisode(c, ep, access) ||
		(series.Status == "draft" && !access.IsOwn && middleware.GetUserRole(c) != "admin") {
		helper.NotFound(c, "Episode tidak ditemukan.")
		return
	}

	var liked bool
	var likeCount int64
	if h.socialSvc != nil {
		if userID > 0 {
			liked, _ = h.socialSvc.IsEpisodeLiked(userID, episodeID)
		}
		likeCount, _ = h.socialSvc.CountEpisodeLikes(episodeID)
	}

	resp := gin.H{
		"locked":         !access.HasAccess(),
		"is_own_episode": access.IsOwn,
		"is_liked":       liked,
		"like_count":     likeCount,
		"episode":        ep,
		"series_slug":    series.Slug,
	}

	h.attachAuPayload(c, resp, series, ep, access.HasAccess())
	pages, _ := h.episodeSvc.GetPages(episodeID)
	if access.HasAccess() {
		ep.Pages = pages
		resp["episode"] = ep
		resp["pages"] = pages
		ipAddress := c.ClientIP()
		if h.trackingSvc != nil {
			var uidPtr *uint64
			if userID > 0 {
				uidPtr = &userID
			}
			_ = h.trackingSvc.LogView(episodeID, uidPtr, ipAddress)
		}
		if userID > 0 {
			h.recordRead(userID, access)
		}
	} else {
		resp["preview_pages"] = previewPages(pages)
	}

	helper.OK(c, "Episode fetched", resp)
}

// recordRead mencatat aktivitas baca untuk misi/XP/badge. Membaca episode
// milik sendiri tidak dihitung supaya author tidak mem-farm XP dari karyanya.
func (h *ReadingController) recordRead(userID uint64, access *services.AccessInfo) {
	if h.activitySvc == nil || access.IsOwn {
		return
	}
	h.activitySvc.Record(userID, "read_episode")
}

// checkEpisodeReadableAccess adalah pintu verifikasi tunggal agar episode draft,
// series draft, IDOR series mismatch, dan episode berbayar yang belum dibuka
// tidak pernah bisa dibaca atau dimutasi progresnya.
func checkEpisodeReadableAccess(
	c *gin.Context,
	unlockSvc services.UnlockService,
	episodeSvc services.EpisodeService,
	userID, expectedSeriesID, episodeID uint64,
) (*services.AccessInfo, error) {
	if unlockSvc == nil {
		return nil, errorhandler.NewInternalError("Layanan akses episode belum siap.")
	}
	access, err := unlockSvc.GetAccess(userID, episodeID)
	if err != nil {
		return nil, err
	}
	if expectedSeriesID > 0 && access.SeriesID != expectedSeriesID {
		return nil, errorhandler.NewNotFound("Episode tidak ditemukan.")
	}
	if access.Status != "published" && !access.IsOwn && middleware.GetUserRole(c) != "admin" {
		return nil, errorhandler.NewNotFound("Episode tidak ditemukan.")
	}
	if episodeSvc != nil {
		series, err := episodeSvc.GetSeriesByID(access.SeriesID)
		if err != nil || !canAccessSeries(c, series, access) {
			return nil, errorhandler.NewNotFound("Episode tidak ditemukan.")
		}
	}
	if !access.HasAccess() {
		return nil, errorhandler.NewForbidden("Beli episode ini dulu untuk melanjutkan membaca.")
	}
	return access, nil
}

// ensureTrackable memastikan episode tayang dan user punya akses penuh sebelum
// progres baca disimpan. Tanpa ini, progres episode premium yang belum dibeli
// (atau episode draft) bisa dicatat dan mengotori histori/badge.
func (h *ReadingController) ensureTrackable(c *gin.Context, userID, episodeID uint64) (*services.AccessInfo, error) {
	return checkEpisodeReadableAccess(c, h.unlockSvc, h.episodeSvc, userID, 0, episodeID)
}

// canAccessSeries hides draft-parent content from everyone except the owner and
// admin. Tracking must use the same gate as the reader endpoints so private
// drafts cannot pollute public view counters or reading history.
func canAccessSeries(c *gin.Context, series *models.Series, access *services.AccessInfo) bool {
	if series == nil {
		return false
	}
	return series.Status != "draft" || access.IsOwn || middleware.GetUserRole(c) == "admin"
}

// canReadEpisode memastikan episode sudah tayang, kecuali yang membaca adalah
// pemilik seri atau admin. Tanpa cek ini episode draft bisa dibaca lengkap
// hanya dengan menebak id-nya.
func canReadEpisode(c *gin.Context, ep *models.Episode, access *services.AccessInfo) bool {
	if ep.Status == "published" {
		return true
	}
	return access.IsOwn || middleware.GetUserRole(c) == "admin"
}

// previewPages returns at most 1 preview page if episode has >= 2 pages; 0 if <= 1.
func previewPages(pages []models.Page) []models.Page {
	if len(pages) < 2 {
		return []models.Page{}
	}
	return []models.Page{pages[0]}
}

// UpdateProgress menyimpan posisi baca. Dipakai dua rute: yang datar
// (POST /episodes/:id/progress) dan yang bersarang
// (POST /reader/series/:id/episodes/:episodeId/progress), jadi id episode
// diambil dari :episodeId lebih dulu.
func (h *ReadingController) UpdateProgress(c *gin.Context) {
	idParam := c.Param("episodeId")
	seriesParam := c.Param("id")
	var episodeID uint64

	if idParam != "" && seriesParam != "" {
		if series, sErr := h.episodeSvc.GetSeriesByIdentifier(seriesParam); sErr == nil && series != nil {
			if ep, epErr := h.episodeSvc.GetBySeriesAndIdentifier(series.ID, idParam); epErr == nil && ep != nil {
				episodeID = ep.ID
			}
		}
	}
	if episodeID == 0 {
		if idParam == "" {
			idParam = seriesParam
		}
		var err error
		episodeID, err = strconv.ParseUint(idParam, 10, 64)
		if err != nil {
			helper.BadRequest(c, "invalid episode id", nil)
			return
		}
	}

	var req dto.UpdateProgressRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}

	userID := uint64(middleware.GetUserID(c))
	access, err := h.ensureTrackable(c, userID, episodeID)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	// Hanya rute bersarang yang memakai :id sebagai seri. Pada rute datar
	// /episodes/:id/progress, :id adalah episode dan tidak boleh dibandingkan
	// dengan series id episode tersebut.
	if c.Param("episodeId") != "" {
		series, sErr := h.episodeSvc.GetSeriesByIdentifier(seriesParam)
		if sErr != nil || series == nil || access.SeriesID != series.ID {
			helper.NotFound(c, "Episode tidak ditemukan.")
			return
		}
	}

	if err := h.trackingSvc.UpdateProgress(userID, episodeID, services.UpdateProgressInput{
		LastReadPage:       req.LastReadPage,
		ProgressPercentage: req.ProgressPercentage,
	}); err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.NoContent(c, "Progress saved")
}

// TrackRead menerima event page-turn dari klien (POST /track/read di root).
// Best-effort: sukses/gagal sama-sama balas 204 supaya klien tak spam log.
func (h *ReadingController) TrackRead(c *gin.Context) {
	var req struct {
		EpisodeID    uint64  `json:"episode_id"`
		LastPage     int     `json:"last_page"`
		Progress     float64 `json:"progress"`
		DwellMs      int64   `json:"dwell_ms"`
		SlidesViewed int     `json:"slides_viewed"`
		Qualified    bool    `json:"qualified"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		helper.BadRequest(c, "Payload telemetri tidak valid.", nil)
		return
	}
	if req.DwellMs < 0 || req.SlidesViewed < 0 || req.Progress < 0 || req.Progress > 100 {
		helper.BadRequest(c, "Nilai telemetri baca di luar batas wajar.", nil)
		return
	}
	if req.EpisodeID == 0 {
		helper.NoContent(c, "ignored")
		return
	}
	if req.DwellMs > 86400000 {
		req.DwellMs = 86400000
	}
	if req.SlidesViewed > 500 {
		req.SlidesViewed = 500
	}

	userID := uint64(middleware.GetUserID(c))
	// Event telemetri tetap best-effort: progress hanya disimpan untuk episode
	// yang benar-benar boleh dibaca user ini.
	if _, err := h.ensureTrackable(c, userID, req.EpisodeID); err == nil && h.trackingSvc != nil {
		_ = h.trackingSvc.UpdateProgress(userID, req.EpisodeID, services.UpdateProgressInput{
			LastReadPage:       max(req.LastPage, 1),
			ProgressPercentage: req.Progress,
		})
		if req.Qualified || (req.DwellMs >= 5000 && req.SlidesViewed >= 3) {
			_ = h.trackingSvc.LogView(req.EpisodeID, &userID, c.ClientIP())
		}
	}
	helper.NoContent(c, "tracked")
}

// TrackView menerima event episode-opened (POST /track/view di root).
func (h *ReadingController) TrackView(c *gin.Context) {
	var req struct {
		EpisodeID uint64 `json:"episode_id"`
	}
	if err := c.ShouldBindJSON(&req); err != nil || req.EpisodeID == 0 {
		helper.NoContent(c, "ignored")
		return
	}
	userID := uint64(middleware.GetUserID(c))
	// View episode draft hanya boleh menambah counter bila pembacanya pemilik
	// seri atau admin; preview episode terkunci tetap dihitung sebagai view.
	if access, err := h.unlockSvc.GetAccess(userID, req.EpisodeID); err == nil {
		if access.Status == "published" || access.IsOwn || middleware.GetUserRole(c) == "admin" {
			series, seriesErr := h.episodeSvc.GetSeriesByID(access.SeriesID)
			if seriesErr == nil && canAccessSeries(c, series, access) {
				_ = h.trackingSvc.LogView(req.EpisodeID, &userID, c.ClientIP())
			}
		}
	}
	helper.NoContent(c, "tracked")
}

// attachAuPayload menyertakan metadata AU (au_type, characters, phone_config
// tanpa passcode, serta au_script yang dipotong per checkpoint).
func (h *ReadingController) attachAuPayload(
	c *gin.Context,
	resp gin.H,
	series *models.Series,
	ep *models.Episode,
	hasAccess bool,
) {
	if series != nil {
		resp["au_type"] = series.AuType
	}
	if !hasAccess {
		return
	}
	if series != nil {
		if series.Characters != nil {
			resp["characters"] = json.RawMessage(*series.Characters)
		}
		if series.PhoneConfig != nil && *series.PhoneConfig != "" && series.AuType != "classic" {
			if sanitized := sanitizePhoneConfig(*series.PhoneConfig); len(sanitized) > 0 {
				resp["phone_config"] = sanitized
			}
		}
	}
	if ep.AuScript == nil || *ep.AuScript == "" {
		return
	}
	if cpStr := c.Query("checkpoint"); cpStr != "" {
		if cpIdx, err := strconv.Atoi(cpStr); err == nil && cpIdx >= 0 {
			resp["au_script"] = sliceScriptByCheckpoint(*ep.AuScript, cpIdx)
			return
		}
	}
	resp["au_script"] = json.RawMessage(*ep.AuScript)
}

// sanitizePhoneConfig menghapus kode PIN rahasia dari phone_config sebelum
// dikirim ke pembaca, dan menggantinya dengan panjang digit serta flag kunci.
//
// Dokumen formatVersion 2 diproyeksikan lebih dulu ke bentuk datar yang dibaca
// player yang sudah berjalan. Bila proyeksi gagal atau dokumennya versi lama,
// jalur lama di bawah yang menangani, sehingga cerita yang sudah terbit tidak
// pernah kehilangan data.
func sanitizePhoneConfig(raw string) map[string]any {
	// Jalur v2 hanya dipakai bila dokumennya benar-benar v2. Untuk dokumen
	// lama, jalur di bawah yang menangani, supaya metadata passcode tetap
	// dihitung dari bentuk datar yang mereka pakai.
	if isV2PhoneDoc(raw) {
		if view, err := modernau.ProjectToV1View(raw, modernau.KindPhone); err == nil {
			var projected map[string]any
			if json.Unmarshal([]byte(view), &projected) == nil && len(projected) > 0 {
				// Proyeksi v2 sudah tidak membawa passcode, tapi tetapkan
				// ulang metadata di sini sebagai pengaman tunggal: apa pun
				// jalurnya, pembaca hanya boleh melihat panjang dan petunjuk.
				enrichPasscodeMeta(projected)
				return projected
			}
		}
	}

	var m map[string]any
	if err := json.Unmarshal([]byte(raw), &m); err != nil || len(m) == 0 {
		return nil
	}
	// Data lama mungkin masih menyimpan alias petunjuk tanpa pernah disimpan ulang.
	clue, _ := m["passcode_clue"].(string)
	if clue == "" {
		if dev, ok := m["device"].(map[string]any); ok {
			clue, _ = dev["passcode_clue"].(string)
			if clue == "" {
				clue, _ = dev["passcode_hint"].(string)
			}
		}
		if clue == "" {
			clue, _ = m["passcode_hint"].(string)
		}
		if clue != "" {
			m["passcode_clue"] = clue
		}
	}
	enrichPasscodeMeta(m)
	return m
}

// isV2PhoneDoc melaporkan apakah dokumen sudah memakai skema formatVersion 2.
func isV2PhoneDoc(raw string) bool {
	var probe struct {
		FormatVersion int `json:"format_version"`
	}
	if err := json.Unmarshal([]byte(raw), &probe); err != nil {
		return false
	}
	return probe.FormatVersion == modernau.CurrentFormatVersion
}

// enrichPasscodeMeta membuang passcode dari peta dan menggantinya dengan
// has_passcode serta passcode_length. Satu-satunya tempat aturan ini
// diterapkan, supaya tidak ada jalur yang lupa melakukannya.
//
// Dokumen v2 sudah membawa has_passcode dan passcode_length dari proyeksi,
// jadi nilai itu dipertahankan. Hanya dokumen lama yang menghitung ulang dari
// key passcode. Tanpa penjagaan ini, proyeksi v2 yang sudah benar akan
// ditimpa menjadi has_passcode=false.
func enrichPasscodeMeta(m map[string]any) {
	if m == nil {
		return
	}
	pin, hasPinKey := m["passcode"].(string)
	delete(m, "passcode")

	if dev, ok := m["device"].(map[string]any); ok {
		if devPin, ok := dev["passcode"].(string); ok {
			if !hasPinKey {
				pin = devPin
				hasPinKey = true
			}
			delete(dev, "passcode")
		}
	}

	if hasPinKey {
		pin = strings.TrimSpace(pin)
		m["has_passcode"] = pin != ""
		m["passcode_length"] = len(pin)
		return
	}
	// Tidak ada key passcode. Pertahankan metadata yang sudah ada, dan isi
	// nilai aman bila belum ada sama sekali.
	if _, ok := m["has_passcode"]; !ok {
		m["has_passcode"] = false
	}
	if _, ok := m["passcode_length"]; !ok {
		m["passcode_length"] = 0
	}
}

// sliceScriptByCheckpoint mengembalikan hanya checkpoint <= maxIndex (0-based)
// agar adegan akhir tidak bocor sebelum waktunya.
func sliceScriptByCheckpoint(raw string, maxIndex int) any {
	var m map[string]any
	if err := json.Unmarshal([]byte(raw), &m); err != nil {
		return json.RawMessage(raw)
	}
	if cps, ok := m["checkpoints"].([]any); ok && maxIndex+1 < len(cps) {
		m["checkpoints"] = cps[:maxIndex+1]
	}
	return m
}

// VerifyPasscode memvalidasi sandi lockscreen AU Modern di server
// (POST /reader/series/:id/verify-passcode).
func (h *ReadingController) VerifyPasscode(c *gin.Context) {
	seriesID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid series id", nil)
		return
	}
	var body struct {
		Passcode string `json:"passcode"`
	}
	if err := c.ShouldBindJSON(&body); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}
	ok, err := h.episodeSvc.VerifySeriesPasscode(seriesID, body.Passcode)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Passcode checked", gin.H{"valid": ok})
}

func (h *ReadingController) GetHistory(c *gin.Context) {
	userID := uint64(middleware.GetUserID(c))
	page, perPage := controllers.PaginationParams(c)
	histories, total, err := h.trackingSvc.GetReadingHistory(userID, page, perPage)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.Paginated(c, "History fetched", histories, page, perPage, total)
}
