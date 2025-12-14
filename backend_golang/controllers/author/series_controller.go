package author

import (
	"bytes"
	"encoding/json"
	"io"
	"mime/multipart"
	"strconv"
	"strings"

	"aureader/backend/controllers"
	"aureader/backend/dto"
	"aureader/backend/errorhandler"
	"aureader/backend/helper"
	"aureader/backend/middleware"
	"aureader/backend/models"
	"aureader/backend/pkg/media"
	"aureader/backend/pkg/platformsettings"
	"aureader/backend/pkg/r2"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
)

type SeriesController struct {
	seriesSvc services.SeriesService
	storage   *r2.Client // nil bila R2 tidak dikonfigurasi
}

// authorSeriesView menyertakan phone_config untuk author pemilik seri (di
// models.Series diberi json:"-" agar tidak bocor ke pembaca publik).
type authorSeriesView struct {
	models.Series
	PhoneConfig *string `json:"phone_config,omitempty"`
}

func toAuthorSeriesView(s models.Series) authorSeriesView {
	return authorSeriesView{Series: s, PhoneConfig: s.PhoneConfig}
}

func NewSeriesController(seriesSvc services.SeriesService, storage *r2.Client) *SeriesController {
	return &SeriesController{seriesSvc: seriesSvc, storage: storage}
}

func (h *SeriesController) ListMySeries(c *gin.Context) {
	authorID := uint64(middleware.GetUserID(c))
	page, perPage := controllers.PaginationParams(c)

	var (
		series []models.Series
		total  int64
		err    error
	)
	if rawUID := strings.TrimSpace(c.Query("universe_id")); rawUID != "" {
		uid, parseErr := strconv.ParseUint(rawUID, 10, 64)
		if parseErr != nil || uid == 0 {
			helper.BadRequest(c, "universe_id tidak valid.", nil)
			return
		}
		if lister, ok := h.seriesSvc.(services.SeriesUniverseLister); ok {
			series, total, err = lister.ListByAuthorInUniverse(authorID, &uid, page, perPage)
		} else {
			series, total, err = h.seriesSvc.ListByAuthor(authorID, page, perPage)
		}
	} else {
		series, total, err = h.seriesSvc.ListByAuthor(authorID, page, perPage)
	}
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	views := make([]authorSeriesView, len(series))
	for i := range series {
		views[i] = toAuthorSeriesView(series[i])
	}
	helper.Paginated(c, "Series fetched", views, page, perPage, total)
}

func (h *SeriesController) GetSeries(c *gin.Context) {
	id, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "ID seri tidak valid.", nil)
		return
	}
	series, err := h.seriesSvc.GetByID(id)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	if series == nil || series.AuthorID != uint64(middleware.GetUserID(c)) {
		helper.Forbidden(c, "Seri ini bukan milik Anda.")
		return
	}
	helper.OK(c, "Series fetched", toAuthorSeriesView(*series))
}

func (h *SeriesController) CreateSeries(c *gin.Context) {
	if !strings.HasPrefix(c.GetHeader("Content-Type"), "multipart/form-data") {
		var req dto.CreateSeriesRequest
		if err := c.ShouldBindJSON(&req); err != nil {
			helper.UnprocessableEntity(c, err)
			return
		}
		if req.Synopsis == nil && req.Description != nil {
			req.Synopsis = req.Description
		}
		if strings.TrimSpace(req.Title) == "" {
			helper.UnprocessableEntity(c, gin.H{"title": "Judul series wajib diisi."})
			return
		}
		var ageRating string
		if req.AgeRating != nil {
			norm, ok := dto.NormalizeAgeRating(*req.AgeRating)
			if !ok {
				helper.UnprocessableEntity(c, errorhandler.NewValidation("Rating usia tidak valid. Pilih all, 13+, 17+, atau 18+."))
				return
			}
			ageRating = norm
		}

		authorID := uint64(middleware.GetUserID(c))
		series, err := h.seriesSvc.Create(authorID, services.CreateSeriesInput{
			Title:           req.Title,
			Synopsis:        req.Synopsis,
			CoverURL:        req.CoverURL,
			SourceURL:       req.EffectiveSourceURL(),
			Type:            req.Type,
			AuType:          req.AuType,
			AgeRating:       ageRating,
			UniverseID:      req.UniverseID,
			PenName:         req.PenName,
			PhoneConfig:     req.PhoneConfig,
			Characters:      req.Characters,
			AuPublishedSlug: req.AuPublishedSlug,
			GenreIDs:        req.GenreIDs,
		})
		if err != nil {
			controllers.HandleErr(c, err)
			return
		}
		helper.Created(c, "Series created", toAuthorSeriesView(*series))
		return
	}

	input, err := h.createInput(c)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	if strings.TrimSpace(input.Title) == "" {
		helper.UnprocessableEntity(c, gin.H{"title": "Judul series wajib diisi."})
		return
	}

	authorID := uint64(middleware.GetUserID(c))
	series, err := h.seriesSvc.Create(authorID, input)
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.Created(c, "Series created", toAuthorSeriesView(*series))
}

// createInput menerima JSON maupun multipart. Klien Flutter mengirim multipart
// (karena ada file cover) dengan nama field yang berbeda dari DTO - `description`
// alih-alih `synopsis`, `genre` (nama) alih-alih `genre_ids`, dan tanpa `type`.
func (h *SeriesController) createInput(c *gin.Context) (services.CreateSeriesInput, error) {
	if !strings.HasPrefix(c.GetHeader("Content-Type"), "multipart/form-data") {
		var req dto.CreateSeriesRequest
		if err := c.ShouldBindJSON(&req); err != nil {
			return services.CreateSeriesInput{}, errorhandler.NewValidation("Data series belum lengkap.")
		}
		if req.Synopsis == nil && req.Description != nil {
			req.Synopsis = req.Description
		}
		var ageRating string
		if req.AgeRating != nil {
			norm, ok := dto.NormalizeAgeRating(*req.AgeRating)
			if !ok {
				return services.CreateSeriesInput{}, errorhandler.NewValidation("Rating usia tidak valid. Pilih all, 13+, 17+, atau 18+.")
			}
			ageRating = norm
		}
		return services.CreateSeriesInput{
			Title:           req.Title,
			Synopsis:        req.Synopsis,
			CoverURL:        req.CoverURL,
			SourceURL:       req.EffectiveSourceURL(),
			Type:            req.Type,
			AuType:          req.AuType,
			AgeRating:       ageRating,
			UniverseID:      req.UniverseID,
			PenName:         req.PenName,
			PhoneConfig:     req.PhoneConfig,
			Characters:      req.Characters,
			AuPublishedSlug: req.AuPublishedSlug,
			GenreIDs:        req.GenreIDs,
		}, nil
	}

	var input services.CreateSeriesInput
	input.Title = strings.TrimSpace(c.PostForm("title"))
	if v := firstNonEmptyForm(c, "synopsis", "description"); v != "" {
		input.Synopsis = &v
	}
	if src := firstNonEmptyForm(c, "source_url", "wattpad_url", "external_url"); src != "" {
		input.SourceURL = &src
	}
	input.Type = strings.TrimSpace(c.PostForm("type"))
	input.AuType = strings.TrimSpace(c.PostForm("au_type"))
	if rawAge := strings.TrimSpace(c.PostForm("age_rating")); rawAge != "" {
		norm, ok := dto.NormalizeAgeRating(rawAge)
		if !ok {
			return input, errorhandler.NewValidation("Rating usia tidak valid. Pilih all, 13+, 17+, atau 18+.")
		}
		input.AgeRating = norm
	}
	if rawUID := strings.TrimSpace(c.PostForm("universe_id")); rawUID != "" {
		uid, err := strconv.ParseUint(rawUID, 10, 64)
		if err != nil || uid == 0 {
			return input, errorhandler.NewValidation("universe_id tidak valid.")
		}
		input.UniverseID = &uid
	}
	if pn := strings.TrimSpace(c.PostForm("pen_name")); pn != "" {
		input.PenName = &pn
	}
	if pc := strings.TrimSpace(c.PostForm("phone_config")); pc != "" {
		input.PhoneConfig = &pc
	}
	if ch := strings.TrimSpace(c.PostForm("characters")); ch != "" {
		input.Characters = &ch
	}
	if g := strings.TrimSpace(c.PostForm("genre")); g != "" {
		input.GenreNames = []string{g}
	}

	if fh, err := c.FormFile("cover"); err == nil && fh != nil {
		url, err := h.storeCover(c, fh)
		if err != nil {
			return input, err
		}
		input.CoverURL = &url
	}

	return input, nil
}

// storeCover memproses cover lewat pipeline media (sniff + kompresi + batas
// ukuran) lalu menyimpan hasilnya ke prefix covers/.
func (h *SeriesController) storeCover(c *gin.Context, fh *multipart.FileHeader) (string, error) {
	if h.storage == nil {
		return "", errorhandler.NewServiceUnavailable(
			"Unggah cover belum bisa dipakai saat ini. Coba lagi nanti.")
	}
	policy := platformsettings.Current().Media()

	data, err := helper.ReadPart(fh, policy.IngestLimit(media.KindImage))
	if err != nil {
		return "", errorhandler.NewValidation(helper.MediaErrorMessage(err, policy))
	}
	url, _, _, err := h.storage.StoreProcessed(
		c.Request.Context(), "covers", fh.Filename, fh.Header.Get("Content-Type"), data, policy, media.KindImage)
	if err != nil {
		if helper.IsRejectedUpload(err) {
			return "", errorhandler.NewValidation(helper.MediaErrorMessage(err, policy))
		}
		return "", errorhandler.NewServiceUnavailable("Cover gagal diunggah. Coba lagi nanti.")
	}
	return url, nil
}

// firstNonEmptyForm mengambil nilai form pertama yang terisi dari beberapa nama.
func firstNonEmptyForm(c *gin.Context, keys ...string) string {
	for _, k := range keys {
		if v := strings.TrimSpace(c.PostForm(k)); v != "" {
			return v
		}
	}
	return ""
}

func (h *SeriesController) UpdateSeries(c *gin.Context) {
	seriesID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid series id", nil)
		return
	}

	bodyBytes, err := io.ReadAll(io.LimitReader(c.Request.Body, middleware.DefaultJSONBodyLimit+1))
	if err != nil {
		helper.UnprocessableEntity(c, "Format data tidak valid")
		return
	}
	if int64(len(bodyBytes)) > middleware.DefaultJSONBodyLimit {
		helper.UnprocessableEntity(c, gin.H{"body": "Ukuran data permintaan melebihi batas."})
		return
	}
	dec := json.NewDecoder(bytes.NewReader(bodyBytes))
	dec.DisallowUnknownFields()
	var req dto.UpdateSeriesRequest
	if err := dec.Decode(&req); err != nil {
		helper.UnprocessableEntity(c, err)
		return
	}

	if req.Synopsis == nil && req.Description != nil {
		req.Synopsis = req.Description
	}
	if req.Passcode != nil {
		pin := strings.TrimSpace(*req.Passcode)
		if pin != "" {
			if len(pin) < 4 || len(pin) > 8 {
				helper.UnprocessableEntity(c, gin.H{"passcode": "Passcode harus 4 sampai 8 digit angka."})
				return
			}
			for i := 0; i < len(pin); i++ {
				if pin[i] < '0' || pin[i] > '9' {
					helper.UnprocessableEntity(c, gin.H{"passcode": "Passcode hanya boleh berisi angka."})
					return
				}
			}
		}
		var cfg map[string]any
		if req.PhoneConfig != nil && strings.TrimSpace(*req.PhoneConfig) != "" {
			if err := json.Unmarshal([]byte(*req.PhoneConfig), &cfg); err != nil {
				helper.UnprocessableEntity(c, gin.H{"phone_config": "Konfigurasi ponsel bukan JSON yang valid."})
				return
			}
		}
		if cfg == nil {
			cfg = make(map[string]any)
		}
		cfg["passcode"] = pin
		if dev, ok := cfg["device"].(map[string]any); ok {
			dev["passcode"] = pin
		}
		b, _ := json.Marshal(cfg)
		s := string(b)
		req.PhoneConfig = &s
	}

	if req.Title != nil {
		trimmedTitle := strings.TrimSpace(*req.Title)
		if trimmedTitle == "" || len([]rune(trimmedTitle)) > 512 {
			helper.UnprocessableEntity(c, gin.H{"title": "Judul series harus diisi (maksimal 512 karakter)."})
			return
		}
		req.Title = &trimmedTitle
	}
	if req.Type != nil {
		switch *req.Type {
		case "manga", "manhwa", "manhua", "webtoon", "novel":
		default:
			helper.UnprocessableEntity(c, gin.H{"type": "Tipe series tidak valid."})
			return
		}
	}
	if req.AuType != nil {
		switch *req.AuType {
		case "classic", "modern":
		default:
			helper.UnprocessableEntity(c, gin.H{"au_type": "Format AU tidak valid."})
			return
		}
	}
	if req.AgeRating != nil {
		normAge, ok := dto.NormalizeAgeRating(*req.AgeRating)
		if !ok {
			helper.UnprocessableEntity(c, gin.H{"age_rating": "Rating usia tidak valid. Pilih all, 13+, 17+, atau 18+."})
			return
		}
		req.AgeRating = &normAge
	}
	if req.Status != nil {
		normalized, ok := dto.NormalizeSeriesStatus(*req.Status)
		if !ok {
			helper.UnprocessableEntity(c, gin.H{"status": "Status series tidak dikenali."})
			return
		}
		req.Status = &normalized
	}

	authorID := uint64(middleware.GetUserID(c))
	series, err := h.seriesSvc.Update(seriesID, authorID, services.UpdateSeriesInput{
		Title:           req.Title,
		Synopsis:        req.Synopsis,
		CoverURL:        req.CoverURL,
		BannerURL:       req.BannerURL,
		SourceURL:       req.EffectiveSourceURL(),
		Status:          req.Status,
		Type:            req.Type,
		AuType:          req.AuType,
		AgeRating:       req.AgeRating,
		UniverseIDSet:   req.UniverseID.Set,
		UniverseID:      req.UniverseID.Value,
		PenName:         req.PenName,
		PhoneConfig:     req.PhoneConfig,
		Characters:      req.Characters,
		AuPublishedSlug: req.AuPublishedSlug,
		GenreIDs:        req.GenreIDs,
	})
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Series updated", toAuthorSeriesView(*series))
}

// PublishSeries menerbitkan seri: draft -> ongoing (POST /author/series/:id/publish).
// "published" bukan nilai enum cnt_series_status, jadi tidak boleh dipakai di sini.
func (h *SeriesController) PublishSeries(c *gin.Context) {
	seriesID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid series id", nil)
		return
	}
	authorID := uint64(middleware.GetUserID(c))
	published := "ongoing"
	series, err := h.seriesSvc.Update(seriesID, authorID, services.UpdateSeriesInput{
		Status: &published,
	})
	if err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.OK(c, "Series published", series)
}

func (h *SeriesController) DeleteSeries(c *gin.Context) {
	seriesID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		helper.BadRequest(c, "invalid series id", nil)
		return
	}

	authorID := uint64(middleware.GetUserID(c))
	if err := h.seriesSvc.Delete(seriesID, authorID); err != nil {
		controllers.HandleErr(c, err)
		return
	}
	helper.NoContent(c, "Series deleted")
}
