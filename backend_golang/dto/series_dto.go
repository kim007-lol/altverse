package dto

type CreateSeriesRequest struct {
	Title       string   `json:"title"        binding:"required,min=1,max=512"`
	Synopsis    *string  `json:"synopsis"`
	CoverURL    *string  `json:"cover_url"`
	BannerURL   *string  `json:"banner_url"`
	Type        string   `json:"type"         binding:"omitempty,oneof=manga manhwa manhua webtoon novel"`
	AuType      string   `json:"au_type"      binding:"omitempty,oneof=classic modern"`
	PhoneConfig *string  `json:"phone_config"`
	Characters  *string  `json:"characters"`
	GenreIDs    []uint64 `json:"genre_ids"`
}

type UpdateSeriesRequest struct {
	Title     *string `json:"title"     binding:"omitempty,min=1,max=512"`
	Synopsis  *string `json:"synopsis"`
	CoverURL  *string `json:"cover_url"`
	BannerURL *string `json:"banner_url"`
	// Nilai divalidasi lewat NormalizeSeriesStatus supaya kosakata klien
	// (published/archived) bisa diterima tanpa membuat Postgres menolak enum.
	Status      *string  `json:"status"       binding:"omitempty"`
	Type        *string  `json:"type"         binding:"omitempty,oneof=manga manhwa manhua webtoon novel"`
	AuType      *string  `json:"au_type"      binding:"omitempty,oneof=classic modern"`
	PhoneConfig *string  `json:"phone_config"`
	Characters  *string  `json:"characters"`
	GenreIDs    []uint64 `json:"genre_ids"`
}

// NormalizeSeriesStatus menerjemahkan kosakata status yang dipakai klien
// Flutter ke nilai enum cnt_series_status. Klien memakai published/archived,
// sedangkan kolomnya hanya menerima draft/ongoing/completed/hiatus — nilai asing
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
