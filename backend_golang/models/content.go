package models

import (
	"time"

	"gorm.io/gorm"
)

type Genre struct {
	ID uint64 `gorm:"primaryKey;autoIncrement"              json:"id"`
	// UNIQUE constraint kolom di migrasi SQL → tag `unique` (lihat User.Email).
	Name      string    `gorm:"type:varchar(100);not null;unique" json:"name"`
	Slug      string    `gorm:"type:varchar(100);not null;unique" json:"slug"`
	CreatedAt time.Time `gorm:"autoCreateTime"                        json:"created_at"`

	Series []Series `gorm:"many2many:cnt_series_genres;" json:"-"`
}

func (Genre) TableName() string { return "cnt_genres" }

type Series struct {
	ID         uint64     `gorm:"primaryKey;autoIncrement"                     json:"id"`
	AuthorID   uint64     `gorm:"not null;index"                               json:"author_id"`
	Title      string     `gorm:"type:varchar(512);not null"                   json:"title"`
	Slug       string     `gorm:"type:varchar(512);not null;unique"           json:"slug"`
	Synopsis   *string    `gorm:"type:text"                                    json:"synopsis"`
	CoverURL   *string    `gorm:"type:varchar(512)"                            json:"cover_url"`
	BannerURL  *string    `gorm:"type:varchar(512)"                            json:"banner_url"`
	Type       string     `gorm:"type:cnt_series_type;not null;default:manga"            json:"type"`
	Status     string     `gorm:"type:cnt_series_status;not null;default:draft;index"    json:"status"`
	TotalViews int64      `gorm:"not null;default:0;index:idx_series_views,sort:desc"    json:"total_views"`
	TotalLikes int64      `gorm:"not null;default:0"                                     json:"total_likes"`

	// AuType mengunci format serial sejak dibuat: classic | modern.
	AuType string `gorm:"type:varchar(20);not null;default:classic;index" json:"au_type"`
	// PhoneConfig memuat passcode, jadi tidak boleh ikut ke klien pembaca.
	PhoneConfig *string `gorm:"type:jsonb" json:"-"`
	Characters  *string `gorm:"type:jsonb" json:"characters,omitempty"`
	// Statistik ringkas episode untuk Series Hub author (diisi saat ListByAuthor).
	EpisodesCount      int64    `gorm:"->" json:"episodes_count"`
	LastEpisodeNumber  float64  `gorm:"->" json:"last_episode_number"`
	DraftEpisodeID     *uint64  `gorm:"->" json:"draft_episode_id,omitempty"`
	DraftEpisodeNumber *float64 `gorm:"->" json:"draft_episode_number,omitempty"`

	CreatedAt  time.Time  `gorm:"autoCreateTime"                               json:"created_at"`
	UpdatedAt  time.Time  `gorm:"autoUpdateTime"                               json:"updated_at"`
	DeletedAt  *time.Time `gorm:"index"                                        json:"deleted_at,omitempty"`

	Author   User      `gorm:"foreignKey:AuthorID"          json:"author,omitempty"`
	Genres   []Genre   `gorm:"many2many:cnt_series_genres;" json:"genres,omitempty"`
	Episodes []Episode `gorm:"foreignKey:SeriesID"          json:"-"`
}

func (Series) TableName() string { return "cnt_series" }

type Episode struct {
	ID            uint64     `gorm:"primaryKey;autoIncrement"                       json:"id"`
	SeriesID      uint64     `gorm:"not null;index"                                 json:"series_id"`
	Title         string     `gorm:"type:varchar(512);not null"                     json:"title"`
	EpisodeNumber float64    `gorm:"type:numeric(8,2);not null"                     json:"episode_number"`
	PriceCoins    int        `gorm:"not null;default:0"                             json:"coin_price"`
	Status        string     `gorm:"type:cnt_episode_status;not null;default:draft;index" json:"status"`
	PublishedAt   *time.Time `                                                       json:"published_at"`
	// AuScript: blok (classic) atau checkpoint (modern). Dikirim ke pembaca
	// hanya lewat endpoint yang memotong per checkpoint.
	AuScript *string `gorm:"type:jsonb" json:"-"`
	TotalViews    int64      `gorm:"not null;default:0"                             json:"total_views"`
	MusicURL      *string    `gorm:"type:varchar(512)"                              json:"music_path"`
	MusicTitle    *string    `gorm:"type:varchar(255)"                              json:"music_title"`
	CreatedAt     time.Time  `gorm:"autoCreateTime"                                 json:"created_at"`
	UpdatedAt     time.Time  `gorm:"autoUpdateTime"                                 json:"updated_at"`
	DeletedAt     *time.Time `gorm:"index"                                          json:"deleted_at,omitempty"`

	// IsPremium is derived (not stored): true when the episode costs coins.
	// Populated automatically after every read via the AfterFind hook.
	IsPremium bool `gorm:"-" json:"is_premium"`

	// PagesCount juga turunan; diisi repository saat melisting episode supaya
	// layar author bisa menampilkan jumlah halaman tanpa query per baris.
	PagesCount int `gorm:"-" json:"pages_count"`

	Series Series `gorm:"foreignKey:SeriesID"  json:"-"`
	Pages  []Page `gorm:"foreignKey:EpisodeID" json:"pages,omitempty"`
}

func (Episode) TableName() string { return "cnt_episodes" }

// AfterFind derives transient fields the client expects but that aren't columns.
func (e *Episode) AfterFind(*gorm.DB) error {
	e.IsPremium = e.PriceCoins > 0
	return nil
}

type Page struct {
	ID         uint64    `gorm:"primaryKey;autoIncrement"   json:"id"`
	EpisodeID  uint64    `gorm:"not null;index"             json:"episode_id"`
	PageNumber int       `gorm:"not null"                   json:"page_number"`
	ImageURL   string    `gorm:"type:varchar(512);not null" json:"image_path"`
	CreatedAt  time.Time `gorm:"autoCreateTime"             json:"created_at"`

	Episode Episode `gorm:"foreignKey:EpisodeID" json:"-"`
}

func (Page) TableName() string { return "cnt_pages" }
