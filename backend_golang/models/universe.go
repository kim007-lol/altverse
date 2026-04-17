package models

import (
	"encoding/json"
	"time"

	"gorm.io/gorm"
)

// Universe groups related series and shared cast members under a single story world owned by an author.
type Universe struct {
	ID        uint64         `gorm:"primaryKey;autoIncrement"                                          json:"id"`
	AuthorID  uint64         `gorm:"column:author_id;not null;index:idx_cnt_universes_author_deleted" json:"author_id"`
	Name      string         `gorm:"column:name;type:varchar(160);not null"                           json:"name"`
	Premise   string         `gorm:"column:premise;type:text;not null;default:''"                     json:"premise"`
	CoverURL  string         `gorm:"column:cover_url;type:text;not null;default:''"                   json:"cover_url"`
	CreatedAt time.Time      `gorm:"autoCreateTime"                                                   json:"created_at"`
	UpdatedAt time.Time      `gorm:"autoUpdateTime"                                                   json:"updated_at"`
	DeletedAt gorm.DeletedAt `gorm:"index:idx_cnt_universes_author_deleted"                           json:"deleted_at,omitempty"`
}

func (Universe) TableName() string { return "cnt_universes" }

// UniverseCharacter stores a reusable cast profile belonging to a Universe.
type UniverseCharacter struct {
	ID             uint64          `gorm:"primaryKey;autoIncrement"                                              json:"id"`
	UniverseID     uint64          `gorm:"column:universe_id;not null;uniqueIndex:uq_cnt_universe_char_key"      json:"universe_id"`
	CharKey        string          `gorm:"column:char_key;type:varchar(64);not null;uniqueIndex:uq_cnt_universe_char_key" json:"char_key"`
	DisplayName    string          `gorm:"column:display_name;type:varchar(120);not null"                        json:"display_name"`
	FullName       *string         `gorm:"column:full_name;type:varchar(160)"                                    json:"full_name,omitempty"`
	Handle         *string         `gorm:"column:handle;type:varchar(80)"                                        json:"handle,omitempty"`
	AvatarR2Key    *string         `gorm:"column:avatar_r2_key;type:text"                                        json:"avatar_r2_key,omitempty"`
	AvatarColor    string          `gorm:"column:avatar_color;type:varchar(24);not null;default:'#D97706'"       json:"avatar_color"`
	RoleTag        *string         `gorm:"column:role_tag;type:varchar(60)"                                      json:"role_tag,omitempty"`
	VerifiedTier   string          `gorm:"column:verified_tier;type:varchar(16);not null;default:'none'"         json:"verified_tier"`
	IsProtagonist  bool            `gorm:"column:is_protagonist;not null;default:false"                          json:"is_protagonist"`
	Gender         string          `gorm:"column:gender;type:varchar(24);not null;default:'unspecified'"         json:"gender"`
	DefaultTheme   string          `gorm:"column:default_theme;type:varchar(16);not null;default:'auto'"         json:"default_theme"`
	ContactAliases json.RawMessage `gorm:"column:contact_aliases;type:jsonb;not null;default:'{}'"               json:"contact_aliases,omitempty"`
	SortOrder      int             `gorm:"column:sort_order;not null;default:0"                                  json:"sort_order"`
	CreatedAt      time.Time       `gorm:"autoCreateTime"                                                        json:"created_at"`
	UpdatedAt      time.Time       `gorm:"autoUpdateTime"                                                        json:"updated_at"`
}

func (UniverseCharacter) TableName() string { return "cnt_universe_characters" }
