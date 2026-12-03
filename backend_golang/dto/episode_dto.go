package dto

type CreateEpisodeRequest struct {
	Title            string   `json:"title"          binding:"required,min=1,max=512"`
	EpisodeNumber    *float64 `json:"episode_number" binding:"omitempty,min=0,max=999999.99"`
	CoinPrice        int      `json:"coin_price"     binding:"omitempty,min=0"`
	PriceCoins       *int     `json:"price_coins"    binding:"omitempty,min=0"`
	IsPremium        *bool    `json:"is_premium"`
	ImageURLs        []string `json:"image_urls"`
	AuScript         *string  `json:"au_script"`
	ModernSourceType string   `json:"modern_source_type" binding:"omitempty,oneof=studio external_link"`
	ExternalURL      *string  `json:"external_url" binding:"omitempty,max=1024"`
	MusicPath        *string  `json:"music_path"`
	MusicURL         *string  `json:"music_url"`
	MusicTitle       *string  `json:"music_title" binding:"omitempty,max=255"`
}

type UpdateEpisodeRequest struct {
	ExpectedExternalRevision *int64   `json:"expected_external_revision" binding:"omitempty,min=0"`
	Title                    *string  `json:"title"          binding:"omitempty,min=1,max=512"`
	EpisodeNumber            *float64 `json:"episode_number" binding:"omitempty,min=0,max=999999.99"`
	CoinPrice                *int     `json:"coin_price"     binding:"omitempty,min=0"`
	PriceCoins               *int     `json:"price_coins"    binding:"omitempty,min=0"`
	IsPremium                *bool    `json:"is_premium"`
	Status                   *string  `json:"status"         binding:"omitempty,oneof=draft published scheduled"`
	ImageURLs                []string `json:"image_urls"`
	// Musik latar: klien kirim path (string kosong = hapus musik). Pointer
	// supaya field yang tidak dikirim tidak menimpa nilai lama.
	MusicPath        *string `json:"music_path"`
	MusicURL         *string `json:"music_url"`
	MusicTitle       *string `json:"music_title"`
	AuScript         *string `json:"au_script"`
	ModernSourceType *string `json:"modern_source_type" binding:"omitempty,oneof=studio external_link"`
	ExternalURL      *string `json:"external_url" binding:"omitempty,max=1024"`
}

func (r CreateEpisodeRequest) ResolveMusicPath() *string {
	if r.MusicPath != nil {
		return r.MusicPath
	}
	return r.MusicURL
}

func (r UpdateEpisodeRequest) ResolveMusicPath() *string {
	if r.MusicPath != nil {
		return r.MusicPath
	}
	return r.MusicURL
}

// ResolvePrice maps the (is_premium, coin_price) pair to an effective coin price:
// an explicit is_premium=false forces the price to zero (free episode).
func (r UpdateEpisodeRequest) ResolvePrice() *int {
	if r.IsPremium != nil && !*r.IsPremium {
		zero := 0
		return &zero
	}
	if r.PriceCoins != nil {
		return r.PriceCoins
	}
	return r.CoinPrice
}

// ResolvePrice returns the effective coin price for a new episode.
func (r CreateEpisodeRequest) ResolvePrice() int {
	if r.IsPremium != nil && !*r.IsPremium {
		return 0
	}
	if r.PriceCoins != nil && *r.PriceCoins > 0 {
		return *r.PriceCoins
	}
	return r.CoinPrice
}

type UpdateProgressRequest struct {
	LastReadPage       int     `json:"last_read_page"       binding:"required,min=1"`
	ProgressPercentage float64 `json:"progress_percentage"  binding:"min=0,max=100"`
}
