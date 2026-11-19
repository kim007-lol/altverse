package dto

import "strings"

type CreateSeriesRequest struct {
	Title           string   `json:"title"        binding:"required,min=1,max=512"`
	Synopsis        *string  `json:"synopsis"`
	Description     *string  `json:"description"`
	CoverURL        *string  `json:"cover_url"`
	BannerURL       *string  `json:"banner_url"`
	SourceURL       *string  `json:"source_url"`
	WattpadURL      *string  `json:"wattpad_url"`
	Status          *string  `json:"status"`
	Type            string   `json:"type"         binding:"omitempty,oneof=manga manhwa manhua webtoon novel"`
	AuType          string   `json:"au_type"      binding:"omitempty,oneof=classic modern"`
	AgeRating       *string  `json:"age_rating"`
	PhoneConfig     *string  `json:"phone_config"`
	Characters      *string  `json:"characters"`
	AuPublishedSlug *string  `json:"au_published_slug"`
	GenreIDs        []uint64 `json:"genre_ids"`
}

func (r CreateSeriesRequest) EffectiveSourceURL() *string {
	if r.SourceURL != nil {
		return r.SourceURL
	}
	return r.WattpadURL
}

type UpdateSeriesRequest struct {
	Title           *string  `json:"title"        binding:"omitempty,min=1,max=512"`
	Synopsis        *string  `json:"synopsis"`
	Description     *string  `json:"description"`
	CoverURL        *string  `json:"cover_url"`
	BannerURL       *string  `json:"banner_url"`
	SourceURL       *string  `json:"source_url"`
	WattpadURL      *string  `json:"wattpad_url"`
	Passcode        *string  `json:"passcode"`
	// Nilai divalidasi lewat NormalizeSeriesStatus supaya kosakata klien
	// (published/archived) bisa diterima tanpa membuat Postgres menolak enum.
	Status          *string  `json:"status"       binding:"omitempty"`
	Type            *string  `json:"type"         binding:"omitempty,oneof=manga manhwa manhua webtoon novel"`
	AuType          *string  `json:"au_type"      binding:"omitempty,oneof=classic modern"`
	AgeRating       *string  `json:"age_rating"`
	PhoneConfig     *string  `json:"phone_config"`
	Characters      *string  `json:"characters"`
	AuPublishedSlug *string  `json:"au_published_slug"`
	GenreIDs        []uint64 `json:"genre_ids"`
}

// NormalizeAgeRating maps UI age-rating variants to canonical values (all, 13+, 17+, 18+).
func NormalizeAgeRating(raw string) (string, bool) {
	v := strings.ToLower(strings.TrimSpace(raw))
	switch v {
	case "", "all", "0+", "su", "semua", "semua umur", "semua umur (su)", "semuanya", "semuanya (0+)", "general":
		return "all", true
	case "13+", "remaja", "remaja (13+)", "teen":
		return "13+", true
	case "17+", "dewasa", "dewasa (17+)", "adult":
		return "17+", true
	case "18+", "mature", "mature (18+)":
		return "18+", true
	default:
		return "", false
	}
}

func (r UpdateSeriesRequest) EffectiveSourceURL() *string {
	if r.SourceURL != nil {
		return r.SourceURL
	}
	return r.WattpadURL
}

// NormalizeSeriesStatus menerjemahkan kosakata status yang dipakai klien
// Flutter ke nilai enum cnt_series_status. Klien memakai published/archived,
// sedangkan kolomnya hanya menerima draft/ongoing/completed/hiatus - nilai asing
// akan ditolak Postgres dengan error 22P02.
func NormalizeSeriesStatus(s string) (string, bool) {
	switch s {
	case "draft", "ongoing", "completed", "hiatus":
		return s, true
	case "published":
		return "ongoing", true
	case "archived":
		return "completed", true
	case "scheduled":
		return "draft", true
	default:
		return "", false
	}
}

type SeriesListQuery struct {
	Page    int    `form:"page"     binding:"omitempty,min=1"`
	PerPage int    `form:"per_page" binding:"omitempty,min=1,max=50"`
	Status  string `form:"status"`
	Type    string `form:"type"`
	Genre   uint64 `form:"genre_id"`
	Search  string `form:"search"`
}
