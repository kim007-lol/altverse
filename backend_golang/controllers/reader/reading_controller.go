package reader

import (
	"encoding/json"
	"net/url"
	"strconv"
	"strings"
	"time"

	"aureader/backend/controllers"
	"aureader/backend/dto"
	"aureader/backend/errorhandler"
	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/models"
	"aureader/backend/pkg/modernau"
	"aureader/backend/pkg/platformsettings"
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
	if ep.IsExternalLink() {
		pages = nil
	}

	var liked bool
	var likeCount int64
	var commentsCount int64
	if h.socialSvc != nil {
		if userID > 0 {
			liked, _ = h.socialSvc.IsEpisodeLiked(userID, episodeID)
		}
		likeCount, _ = h.socialSvc.CountEpisodeLikes(episodeID)
		_, commentsCount, _ = h.socialSvc.GetComments(episodeID, 1, 1, 0)
	}

	episodeMetadata := readerEpisodeMetadata(ep)
	episodeMetadata.LikesCount = likeCount
	episodeMetadata.CommentsCount = commentsCount
	resp := gin.H{
		"episode":        &episodeMetadata,
		"locked":         !access.HasAccess(),
		"is_own_episode": access.IsOwn,
		"is_liked":       liked,
		"like_count":     likeCount,
		"comments_count": commentsCount,
		"views_count":    ep.TotalViews,
		"total_views":    ep.TotalViews,
		"series_slug":    series.Slug,
		"age_rating":     series.AgeRating,
	}
	h.attachAuPayload(c, resp, series, ep, access.HasAccess())
	if c.IsAborted() {
		return
	}
	passcodeRequired, _ := resp["modern_passcode_required"].(bool)
	if access.HasAccess() && !passcodeRequired {
		resp["pages"] = pages
		var uidPtr *uint64
		if userID > 0 {
			uidPtr = &userID
		}
		if h.trackingSvc != nil && !ep.IsExternalLink() {
			_ = h.trackingSvc.LogView(episodeID, uidPtr, c.ClientIP())
		}
		if userID > 0 && !ep.IsExternalLink() {
			h.recordRead(userID, access)
		}
	} else if !access.HasAccess() {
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
	var commentsCount int64
	if h.socialSvc != nil {
		if userID > 0 {
			liked, _ = h.socialSvc.IsEpisodeLiked(userID, episodeID)
		}
		likeCount, _ = h.socialSvc.CountEpisodeLikes(episodeID)
		_, commentsCount, _ = h.socialSvc.GetComments(episodeID, 1, 1, 0)
	}

	episodeMetadata := readerEpisodeMetadata(ep)
	episodeMetadata.LikesCount = likeCount
	episodeMetadata.CommentsCount = commentsCount
	resp := gin.H{
		"locked":         !access.HasAccess(),
		"is_own_episode": access.IsOwn,
		"is_liked":       liked,
		"like_count":     likeCount,
		"comments_count": commentsCount,
		"views_count":    ep.TotalViews,
		"total_views":    ep.TotalViews,
		"episode":        &episodeMetadata,
		"series_slug":    series.Slug,
		"age_rating":     series.AgeRating,
	}

	h.attachAuPayload(c, resp, series, ep, access.HasAccess())
	if c.IsAborted() {
		return
	}
	pages, _ := h.episodeSvc.GetPages(episodeID)
	if ep.IsExternalLink() {
		pages = nil
	}
	passcodeRequired, _ := resp["modern_passcode_required"].(bool)
	if access.HasAccess() && !passcodeRequired {
		episodeMetadata.Pages = pages
		resp["pages"] = pages
		ipAddress := c.ClientIP()
		if h.trackingSvc != nil && !ep.IsExternalLink() {
			var uidPtr *uint64
			if userID > 0 {
				uidPtr = &userID
			}
			_ = h.trackingSvc.LogView(episodeID, uidPtr, ipAddress)
		}
		if userID > 0 && !ep.IsExternalLink() {
			h.recordRead(userID, access)
		}
	} else if !access.HasAccess() {
		resp["preview_pages"] = previewPages(pages)
	}

	helper.OK(c, "Episode fetched", resp)
}

// Content belongs in the explicitly gated response fields. Repository preloads
// must not bypass those gates through nested episode/series serialization.
func readerEpisodeMetadata(ep *models.Episode) models.Episode {
	metadata := *ep
	metadata.Pages = nil
	metadata.Series.Characters = nil
	return metadata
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
	access, err := checkEpisodeReadableAccess(c, h.unlockSvc, h.episodeSvc, userID, 0, episodeID)
	if err != nil {
		return nil, err
	}
	ep, err := h.episodeSvc.GetByID(episodeID)
	if err != nil {
		return nil, err
	}
	if ep.IsExternalLink() {
		return nil, errorhandler.NewForbidden("Gunakan sesi baca tautan eksternal agar durasi membaca dapat diverifikasi.")
	}
	return access, nil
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
	if ep.IsExternalLink() && !services.ExternalEpisodeReadable(ep) {
		return false
	}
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
	if h.activitySvc != nil && access != nil && !access.IsOwn {
		h.activitySvc.RefreshBadges(userID)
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
	if access, err := h.ensureTrackable(c, userID, req.EpisodeID); err == nil && h.trackingSvc != nil {
		_ = h.trackingSvc.UpdateProgress(userID, req.EpisodeID, services.UpdateProgressInput{
			LastReadPage:       max(req.LastPage, 1),
			ProgressPercentage: req.Progress,
		})
		if h.activitySvc != nil && access != nil && !access.IsOwn {
			h.activitySvc.RefreshBadges(userID)
		}
		if req.Qualified || (req.DwellMs >= 5000 && req.SlidesViewed >= 3) {
			_ = h.trackingSvc.LogView(req.EpisodeID, &userID, c.ClientIP())
		}
	}
	helper.NoContent(c, "tracked")
}

// TrackView menerima event episode-opened (POST /track/view di root).
func (h *ReadingController) TrackView(c *gin.Context) {
	if h.trackingSvc == nil || h.unlockSvc == nil || h.episodeSvc == nil {
		helper.NoContent(c, "ignored")
		return
	}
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
		ep, err := h.episodeSvc.GetByID(req.EpisodeID)
		if err != nil || ep == nil || ep.IsExternalLink() {
			helper.NoContent(c, "ignored")
			return
		}
		if access.Status == "published" || access.IsOwn || middleware.GetUserRole(c) == "admin" {
			series, seriesErr := h.episodeSvc.GetSeriesByID(access.SeriesID)
			if seriesErr == nil && canAccessSeries(c, series, access) {
				var viewer *uint64
				if userID != 0 {
					viewer = &userID
				}
				_ = h.trackingSvc.LogView(req.EpisodeID, viewer, c.ClientIP())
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
	source := ep.ModernSourceType
	if source == "" {
		source = "studio"
	}
	resp["modern_source_type"] = source
	if !hasAccess {
		return
	}
	if ep.IsExternalLink() {
		if !services.ExternalEpisodeReadable(ep) {
			controllers.HandleErr(c, errorhandler.NewNotFound("Episode tidak ditemukan."))
			c.Abort()
			return
		}
		target, _ := url.Parse(*ep.ExternalURL)
		tier := "custom"
		if platformsettings.ExternalDomainMatches(target.Hostname(), platformsettings.Current().ExternalTrustedDomains) {
			tier = "trusted"
		}
		resp["external_url"] = *ep.ExternalURL
		resp["external_domain"] = target.Hostname()
		resp["external_embeddable"] = ep.ExternalEmbeddable
		resp["external_review_status"] = ep.ExternalReviewStatus
		resp["external_trust_tier"] = tier
		resp["external_warning"] = services.ExternalSourceWarning
		token, err := helper.GenerateExternalReadToken(
			uint64(middleware.GetUserID(c)), ep.SeriesID, ep.ID, ep.ExternalRevision,
			externalReadSource(ep), helper.ExternalReadPeer(c.ClientIP(), c.GetHeader("User-Agent")), time.Now(),
		)
		if err != nil {
			controllers.HandleErr(c, errorhandler.NewServiceUnavailable("Sesi baca belum tersedia. Coba lagi nanti."))
			c.Abort()
			return
		}
		resp["external_read_token"] = token
		resp["external_read_min_seconds"] = helper.ExternalReadMinSeconds
		resp["music_path"] = ep.MusicURL
		resp["music_title"] = ep.MusicTitle
		return
	}
	resp["music_path"] = ep.MusicURL
	resp["music_title"] = ep.MusicTitle
	if ep.ModernPublished != nil {
		svc, ok := h.episodeSvc.(services.ModernStudioService)
		if !ok {
			controllers.HandleErr(c, errorhandler.NewServiceUnavailable("Dokumen terbit belum tersedia."))
			c.Abort()
			return
		}
		document, err := svc.PublishedModern(ep)
		if err != nil {
			controllers.HandleErr(c, err)
			c.Abort()
			return
		}
		if document == nil || len(document["phone"]) == 0 || len(document["script"]) == 0 {
			controllers.HandleErr(c, errorhandler.NewServiceUnavailable("Dokumen cerita belum tersedia."))
			c.Abort()
			return
		}
		safe := modernau.ReaderDocument(document, ep.ModernPublishedRevision)
		originalSafe, validPhone := safe["phone"].(map[string]any)
		if !validPhone || originalSafe == nil {
			controllers.HandleErr(c, errorhandler.NewServiceUnavailable("Dokumen cerita belum tersedia."))
			c.Abort()
			return
		}
		phoneRaw, _ := json.Marshal(safe["phone"])
		phone := sanitizePhoneConfig(string(phoneRaw))
		// Sanitizing an already-safe document must preserve the real lock metadata.
		phone["has_passcode"] = originalSafe["has_passcode"]
		phone["passcode_length"] = originalSafe["passcode_length"]
		if dev, ok := phone["device"].(map[string]any); ok {
			dev["has_passcode"] = originalSafe["has_passcode"]
			dev["passcode_length"] = originalSafe["passcode_length"]
		}
		safe["phone"] = phone
		if phone["has_passcode"] == true {
			phone = lockPhoneConfig(phone)
			phone["revision"] = ep.ModernPublishedRevision
			safe["phone"] = phone
			resp["modern_passcode_required"] = true
			resp["phone_config"] = phone
			resp["revision"] = ep.ModernPublishedRevision
			resp["published_revision"] = ep.ModernPublishedRevision
			return
		}
		resp["modern_document"] = safe
		resp["revision"] = ep.ModernPublishedRevision
		resp["published_revision"] = ep.ModernPublishedRevision
		resp["phone_config"] = phone
		resp["au_script"] = safe["script"]
		if chars, ok := phone["characters"]; ok {
			resp["characters"] = chars
		}
		if cpStr := c.Query("checkpoint"); cpStr != "" {
			if cp, err := strconv.Atoi(cpStr); err == nil && cp >= 0 {
				raw, _ := json.Marshal(safe["script"])
				sliced := sliceScriptByCheckpoint(string(raw), cp)
				safe["script"] = sliced
				resp["au_script"] = sliced
			}
		}
		return
	}
	if series != nil {
		var sanitizedPhone map[string]any
		if series.PhoneConfig != nil && *series.PhoneConfig != "" && series.AuType == "modern" {
			sanitizedPhone = sanitizePhoneConfig(*series.PhoneConfig)
		}
		if sanitizedPhone["has_passcode"] == true {
			resp["phone_config"] = lockPhoneConfig(sanitizedPhone)
			resp["modern_passcode_required"] = true
			resp["legacy_passcode_required"] = true
			return
		}
		if series.Characters != nil {
			resp["characters"] = json.RawMessage(*series.Characters)
		}
		if series.PhoneConfig != nil && *series.PhoneConfig != "" && series.AuType != "classic" {
			if len(sanitizedPhone) > 0 {
				resp["phone_config"] = sanitizedPhone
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

// lockPhoneConfig keeps only device metadata needed to render a lock screen.
// Characters and app payloads are story content; returning them before PIN
// verification would let a reader bypass the visual lock with a direct API
// request even though the script itself is withheld.
func lockPhoneConfig(phone map[string]any) map[string]any {
	if phone == nil {
		return nil
	}
	locked := make(map[string]any, 13)
	for _, key := range []string{"format_version", "revision", "has_passcode", "passcode_length", "passcode_clue", "wallpaper_url", "phone_owner", "appearance", "start_minute", "start_date", "frame"} {
		if value, exists := phone[key]; exists {
			locked[key] = value
		}
	}
	if device, ok := phone["device"].(map[string]any); ok {
		deviceCopy := make(map[string]any, 9)
		for _, key := range []string{"appearance", "start_minute", "start_date", "owner", "passcode_clue", "passcode_length", "has_passcode", "wallpapers", "frame"} {
			if value, exists := device[key]; exists {
				deviceCopy[key] = value
			}
		}
		locked["device"] = deviceCopy
	}
	return locked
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
	rawSeriesParam := strings.TrimSpace(c.Param("id"))
	seriesID, err := strconv.ParseUint(rawSeriesParam, 10, 64)
	if err != nil {
		if h.episodeSvc != nil && rawSeriesParam != "" {
			if resolved, lookupErr := h.episodeSvc.GetSeriesByIdentifier(rawSeriesParam); lookupErr == nil && resolved != nil {
				seriesID = resolved.ID
				err = nil
			}
		}
	}
	if err != nil || seriesID == 0 {
		helper.BadRequest(c, "invalid series id", nil)
		return
	}
	var body struct {
		Passcode  string `json:"passcode"`
		EpisodeID uint64 `json:"episode_id"`
	}
	if err := c.ShouldBindJSON(&body); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}
	var ok bool
	var document modernau.Document
	var revision int64
	var legacy gin.H
	subject := "ip:" + c.ClientIP()
	if userID := middleware.GetUserID(c); userID > 0 {
		subject = "user:" + strconv.FormatUint(uint64(userID), 10)
	}
	verifySeries := func() (bool, error) {
		if svc, supported := h.episodeSvc.(interface {
			VerifySeriesPasscodeForSubject(uint64, string, string) (bool, error)
		}); supported {
			return svc.VerifySeriesPasscodeForSubject(seriesID, body.Passcode, subject)
		}
		return h.episodeSvc.VerifySeriesPasscode(seriesID, body.Passcode)
	}
	if body.EpisodeID > 0 {
		access, accessErr := checkEpisodeReadableAccess(c, h.unlockSvc, h.episodeSvc, uint64(middleware.GetUserID(c)), seriesID, body.EpisodeID)
		if accessErr != nil {
			controllers.HandleErr(c, accessErr)
			return
		}
		ep, episodeErr := h.episodeSvc.GetByID(body.EpisodeID)
		if episodeErr != nil {
			controllers.HandleErr(c, episodeErr)
			return
		}
		if ep == nil || ep.ID != body.EpisodeID || ep.SeriesID != seriesID || !canReadEpisode(c, ep, access) {
			controllers.HandleErr(c, errorhandler.NewNotFound("Episode tidak ditemukan."))
			return
		}
		if ep.IsExternalLink() {
			controllers.HandleErr(c, errorhandler.NewValidation("Episode tautan eksternal tidak menggunakan PIN Studio Modern."))
			return
		}
		if ep.PriceCoins > 0 && !access.IsOwn && !access.Unlocked {
			controllers.HandleErr(c, errorhandler.NewForbidden("Beli episode ini dulu untuk melanjutkan membaca."))
			return
		}
		series, seriesErr := h.episodeSvc.GetSeriesByID(seriesID)
		if seriesErr != nil || series == nil || series.AuType != "modern" || !canAccessSeries(c, series, access) {
			controllers.HandleErr(c, errorhandler.NewNotFound("Episode AU Modern tidak ditemukan."))
			return
		}
		if ep.ModernPublished == nil {
			ok, err = verifySeries()
			if ok && err == nil && series.PhoneConfig != nil && sanitizePhoneConfig(*series.PhoneConfig)["has_passcode"] == true {
				legacy = gin.H{"phone_config": sanitizePhoneConfig(*series.PhoneConfig)}
				if series.Characters != nil && json.Valid([]byte(*series.Characters)) {
					legacy["characters"] = json.RawMessage(*series.Characters)
				}
				if ep.AuScript != nil && json.Valid([]byte(*ep.AuScript)) {
					legacy["au_script"] = json.RawMessage(*ep.AuScript)
				} else {
					legacy["au_script"] = json.RawMessage(`{}`)
				}
			}
		} else {
			svc, ready := h.episodeSvc.(services.ModernPublishedPasscodeService)
			if !ready {
				controllers.HandleErr(c, errorhandler.NewServiceUnavailable("Verifikasi episode belum tersedia."))
				return
			}
			snapshot := *ep
			published := *ep.ModernPublished
			snapshot.ModernPublished = &published
			revision = snapshot.ModernPublishedRevision
			if scoped, supported := svc.(interface {
				VerifyPublishedModernPasscodeForSubject(*models.Episode, string, string) (modernau.Document, bool, error)
			}); supported {
				document, ok, err = scoped.VerifyPublishedModernPasscodeForSubject(&snapshot, body.Passcode, subject)
			} else {
				document, ok, err = svc.VerifyPublishedModernPasscode(&snapshot, body.Passcode)
			}
		}
	} else {
		ok, err = verifySeries()
	}
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	response := gin.H{"valid": ok}
	if ok && (legacy != nil || document != nil) {
		c.Header("Cache-Control", "private, no-store")
	}
	for key, value := range legacy {
		response[key] = value
	}
	if ok && document != nil {
		safe := modernau.ReaderDocument(document, revision)
		response["reader_document"] = safe
		response["revision"] = revision
		response["published_revision"] = revision
	}
	helper.OK(c, "Passcode checked", response)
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
