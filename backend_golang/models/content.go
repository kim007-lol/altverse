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
	ID         uint64  `gorm:"primaryKey;autoIncrement"                     json:"id"`
	AuthorID   uint64  `gorm:"not null;index"                               json:"author_id"`
	UniverseID *uint64 `gorm:"column:universe_id;index"                     json:"universe_id"`
	PenName    string  `gorm:"column:pen_name;type:varchar(120);not null;default:''" json:"pen_name"`
	Title      string  `gorm:"type:varchar(512);not null"                   json:"title"`
	Slug       string  `gorm:"type:varchar(512);not null;unique"           json:"slug"`
	Synopsis   *string `gorm:"type:text"                                    json:"synopsis"`
	CoverURL   *string `gorm:"type:varchar(512)"                            json:"cover_url"`
	BannerURL  *string `gorm:"type:varchar(512)"                            json:"banner_url"`
	SourceURL  *string `gorm:"column:source_url;type:varchar(1024)"         json:"source_url"`
	Type       string  `gorm:"type:cnt_series_type;not null;default:manga"            json:"type"`
	Status     string  `gorm:"type:cnt_series_status;not null;default:draft;index"    json:"status"`
	AgeRating  string  `gorm:"type:varchar(16);not null;default:all"                  json:"age_rating"`
	TotalViews int64   `gorm:"not null;default:0;index:idx_series_views,sort:desc"    json:"total_views"`
	TotalLikes int64   `gorm:"not null;default:0"                                     json:"total_likes"`

	// AuType mengunci format serial sejak dibuat: classic | modern.
	AuType string `gorm:"type:varchar(20);not null;default:classic;index" json:"au_type"`
	// PhoneConfig memuat passcode, jadi tidak boleh ikut ke klien pembaca.
	PhoneConfig      *string `gorm:"type:jsonb" json:"-"`
	ClassicTemplates *string `gorm:"type:jsonb" json:"-"`
	Characters       *string `gorm:"type:jsonb" json:"characters,omitempty"`
	// AuSchemaVersion mencatat versi skema PhoneConfig yang tersimpan.
	// 0 berarti dokumen v1 lama; normalizer di pkg/modernau yang menaikkannya
	// ke versi terkini saat dibaca.
	AuSchemaVersion int `gorm:"not null;default:0" json:"au_schema_version"`
	// AuPublishedSlug adalah alamat publik cerita AU Modern. Dipisah dari
	// meta.id internal supaya slug bisa berubah tanpa merusak progres pembaca.
	AuPublishedSlug *string `gorm:"type:varchar(63)" json:"au_published_slug,omitempty"`
	// AuRevision naik setiap kali struktur cerita berubah.
	AuRevision int `gorm:"not null;default:0" json:"au_revision"`
	// Statistik ringkas episode untuk Series Hub author (diisi saat ListByAuthor).
	EpisodesCount      int64    `gorm:"->" json:"episodes_count"`
	LastEpisodeNumber  float64  `gorm:"->" json:"last_episode_number"`
	DraftEpisodeID     *uint64  `gorm:"->" json:"draft_episode_id,omitempty"`
	DraftEpisodeNumber *float64 `gorm:"->" json:"draft_episode_number,omitempty"`

	// Field turunan untuk tampilan pembaca. Diisi handler (bukan kolom DB),
	// jadi tidak pernah ikut ditulis kembali ke cnt_series.
	//   IsLiked              → true bila viewer sudah menyukai seri ini
	//   IsFollowingAuthor    → true bila viewer sudah mengikuti author seri.
	//                          WAJIB diisi: tanpa ini UI menampilkan tombol
	//                          "Follow" pada author yang sudah diikuti, dan
	//                          ketukan berikutnya justru meng-unfollow.
	//   AuthorFollowersCount → jumlah follower author, dipakai kartu author
	//                          di halaman detail seri
	IsLiked              bool                    `gorm:"-" json:"is_liked"`
	IsBookmarked         bool                    `gorm:"-" json:"is_bookmarked"`
	IsFollowingAuthor    bool                    `gorm:"-" json:"is_following"`
	AuthorFollowersCount int64                   `gorm:"-" json:"followers_count"`
	LastReadEpisode      *LastReadEpisodeSummary `gorm:"-" json:"last_read_episode,omitempty"`

	CreatedAt time.Time  `gorm:"autoCreateTime"                               json:"created_at"`
	UpdatedAt time.Time  `gorm:"autoUpdateTime"                               json:"updated_at"`
	DeletedAt *time.Time `gorm:"index"                                        json:"deleted_at,omitempty"`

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
	// Modern documents contain only R2 pointers; draft and publication advance independently.
	ModernDraft             *string `gorm:"type:jsonb" json:"-"`
	ModernPublished         *string `gorm:"type:jsonb" json:"-"`
	ModernRevision          int64   `gorm:"not null;default:0" json:"-"`
	ModernPublishedRevision int64   `gorm:"not null;default:0" json:"-"`
	ModernSourceType        string  `gorm:"type:varchar(20);not null;default:studio" json:"modern_source_type"`
	ExternalURL             *string `gorm:"type:varchar(1024)" json:"-"`
	ExternalURLNormalized   *string `gorm:"type:varchar(1024);index" json:"-"`
	ExternalEmbeddable      bool    `gorm:"not null;default:false" json:"external_embeddable"`
	ExternalReviewStatus    string  `gorm:"type:varchar(20);not null;default:approved" json:"external_review_status"`
	ExternalReviewReason    *string `gorm:"type:varchar(1024)" json:"-"`
	ExternalRevision        int64   `gorm:"not null;default:0" json:"external_revision"`
	// AuSchemaVersion mencatat versi skema AuScript yang tersimpan.
	AuSchemaVersion    int        `gorm:"not null;default:0"                       json:"au_schema_version"`
	ClassicAspectRatio string     `gorm:"column:classic_aspect_ratio;type:varchar(10);not null;default:'4:5'" json:"classic_aspect_ratio,omitempty"`
	ClassicSettings    *string    `gorm:"column:classic_settings;type:jsonb"       json:"classic_settings,omitempty"`
	TotalViews         int64      `gorm:"not null;default:0"                       json:"total_views"`
	MusicURL           *string    `gorm:"type:varchar(512)"                              json:"-"`
	MusicTitle         *string    `gorm:"type:varchar(255)"                              json:"-"`
	CreatedAt          time.Time  `gorm:"autoCreateTime"                                 json:"created_at"`
	UpdatedAt          time.Time  `gorm:"autoUpdateTime"                                 json:"updated_at"`
	DeletedAt          *time.Time `gorm:"index"                                          json:"deleted_at,omitempty"`

	// IsPremium is derived (not stored): true when the episode costs coins.
	// Populated automatically after every read via the AfterFind hook.
	IsPremium bool `gorm:"-" json:"is_premium"`

	// IsUnlocked and IsLocked are populated per viewer on episode listing responses.
	IsUnlocked bool `gorm:"-" json:"is_unlocked"`
	IsLocked   bool `gorm:"-" json:"is_locked"`

	// PagesCount juga turunan; diisi repository saat melisting episode supaya
	// layar author bisa menampilkan jumlah halaman tanpa query per baris.
	PagesCount int `gorm:"-" json:"pages_count"`

	// CommentsCount dan LikesCount turunan; diisi repository saat melisting
	// episode (satu query agregat, bukan per baris) supaya daftar episode bisa
	// menampilkan jumlah komentar dan suka.
	CommentsCount int64 `gorm:"-" json:"comments_count"`
	LikesCount    int64 `gorm:"-" json:"likes_count"`

	// IsRead, IsLastRead, dan ReadProgress diisi per viewer pada daftar episode
	// agar pembaca langsung melihat episode mana yang sudah & terakhir dibaca.
	IsRead       bool    `gorm:"-" json:"is_read"`
	IsLastRead   bool    `gorm:"-" json:"is_last_read"`
	ReadProgress float64 `gorm:"-" json:"read_progress,omitempty"`

	Series Series `gorm:"foreignKey:SeriesID"  json:"series,omitempty"`
	Pages  []Page `gorm:"foreignKey:EpisodeID" json:"pages,omitempty"`
}

// LastReadEpisodeSummary meringkas episode terakhir yang dibaca user pada sebuah
// seri agar halaman detail seri bisa menampilkan tombol Lanjutkan Membaca.
type LastReadEpisodeSummary struct {
	EpisodeID          uint64    `json:"episode_id"`
	EpisodeNumber      float64   `json:"episode_number"`
	Title              string    `json:"title"`
	LastReadPage       int       `json:"last_read_page"`
	ProgressPercentage float64   `json:"progress_percentage"`
	LastReadAt         time.Time `json:"last_read_at"`
}

func (Episode) TableName() string { return "cnt_episodes" }

func (e Episode) IsExternalLink() bool { return e.ModernSourceType == "external_link" }
func (e Episode) ExternalApproved() bool {
	return !e.IsExternalLink() || (e.ExternalReviewStatus == "approved" && e.ExternalURL != nil && *e.ExternalURL != "")
}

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
	PanelID    *uint64   `gorm:"column:panel_id"            json:"panel_id,omitempty"`
	PanelUID   *string   `gorm:"column:panel_uid;type:varchar(36)" json:"panel_uid,omitempty"`
	Width      int       `gorm:"column:width;not null;default:0"  json:"width,omitempty"`
	Height     int       `gorm:"column:height;not null;default:0" json:"height,omitempty"`
	MimeType   *string   `gorm:"column:mime_type;type:varchar(64)" json:"mime_type,omitempty"`
	CreatedAt  time.Time `gorm:"autoCreateTime"             json:"created_at"`

	Episode Episode `gorm:"foreignKey:EpisodeID" json:"-"`
}

func (Page) TableName() string { return "cnt_pages" }
