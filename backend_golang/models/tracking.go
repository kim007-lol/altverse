package models

import (
	"time"

	"gorm.io/gorm"
)

type ReadingHistory struct {
	UserID             uint64    `gorm:"primaryKey;not null"                    json:"user_id"`
	EpisodeID          uint64    `gorm:"primaryKey;not null;index"              json:"episode_id"`
	SeriesID           uint64    `gorm:"-"                                      json:"series_id,omitempty"`
	Series             *Series   `gorm:"-"                                      json:"series,omitempty"`
	LastReadPage       int       `gorm:"not null;default:1"                     json:"last_read_page"`
	ProgressPercentage float64   `gorm:"type:numeric(5,2);not null;default:0"   json:"progress_percentage"`
	LastReadAt         time.Time `gorm:"not null;default:now()"                 json:"last_read_at"`
	CreatedAt          time.Time `gorm:"autoCreateTime"                         json:"created_at"`
	UpdatedAt          time.Time `gorm:"autoUpdateTime"                         json:"updated_at"`

	// AuState menyimpan posisi baca AU lengkap: checkpoint, indeks adegan,
	// jumlah pesan yang sudah terbaca, status PIN, catatan yang terbuka, atau
	// offset gulir untuk AU Classic. Nullable dan berbentuk bebas (JSONB) karena
	// field-nya bertambah seiring fitur baru tanpa perlu migrasi kolom.
	// Nil berarti klien belum pernah menyinkronkan progres ke server.
	AuState *string `gorm:"type:jsonb" json:"au_state,omitempty"`

	User    User    `gorm:"foreignKey:UserID"    json:"user,omitempty"`
	Episode Episode `gorm:"foreignKey:EpisodeID" json:"episode,omitempty"`
}

func (ReadingHistory) TableName() string { return "trc_reading_histories" }

func (h *ReadingHistory) AfterFind(*gorm.DB) error {
	if h.Episode.SeriesID > 0 {
		h.SeriesID = h.Episode.SeriesID
		if h.Episode.Series.ID > 0 {
			h.Series = &h.Episode.Series
		}
	}
	return nil
}

type ViewLog struct {
	ID        uint64    `gorm:"primaryKey;autoIncrement"   json:"id"`
	EpisodeID uint64    `gorm:"not null;index"             json:"episode_id"`
	UserID    *uint64   `gorm:"index"                      json:"user_id"`
	IPAddress *string   `gorm:"type:varchar(45)"           json:"ip_address"`
	ViewedAt  time.Time `gorm:"not null;default:now();index" json:"viewed_at"`

	Episode Episode `gorm:"foreignKey:EpisodeID" json:"-"`
	User    *User   `gorm:"foreignKey:UserID"    json:"user,omitempty"`
}

func (ViewLog) TableName() string { return "trc_views_log" }
