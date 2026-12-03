package models

import (
	"database/sql/driver"
	"encoding/json"
	"fmt"
	"strings"
	"time"
)

const (
	MediaStatusActive    = "active"
	MediaStatusPendingGC = "pending_gc"
	MediaStatusDeleted   = "deleted"

	RenderStatusPending  = "pending"
	RenderStatusRendered = "rendered"
	RenderStatusStale    = "stale"
	RenderStatusFailed   = "failed"
)

// ClassicStringArray stores PostgreSQL TEXT[] values without requiring lib/pq.
type ClassicStringArray []string

// Value formats ClassicStringArray as a PostgreSQL array literal.
func (a ClassicStringArray) Value() (driver.Value, error) {
	if len(a) == 0 {
		return "{}", nil
	}
	var b strings.Builder
	b.WriteByte('{')
	for i, item := range a {
		if i > 0 {
			b.WriteByte(',')
		}
		escaped := strings.ReplaceAll(item, `\`, `\\`)
		escaped = strings.ReplaceAll(escaped, `"`, `\"`)
		b.WriteByte('"')
		b.WriteString(escaped)
		b.WriteByte('"')
	}
	b.WriteByte('}')
	return b.String(), nil
}

// Scan decodes either a PostgreSQL array literal or a JSON string array.
func (a *ClassicStringArray) Scan(src interface{}) error {
	if src == nil {
		*a = ClassicStringArray{}
		return nil
	}
	var raw string
	switch v := src.(type) {
	case string:
		raw = strings.TrimSpace(v)
	case []byte:
		raw = strings.TrimSpace(string(v))
	default:
		return fmt.Errorf("classic_string_array: unsupported scan type %T", src)
	}
	if raw == "" || raw == "{}" || raw == "[]" {
		*a = ClassicStringArray{}
		return nil
	}
	if strings.HasPrefix(raw, "[") {
		var items []string
		if err := json.Unmarshal([]byte(raw), &items); err != nil {
			return err
		}
		*a = ClassicStringArray(items)
		return nil
	}
	if !strings.HasPrefix(raw, "{") || !strings.HasSuffix(raw, "}") {
		return fmt.Errorf("classic_string_array: invalid literal %q", raw)
	}
	inner := raw[1 : len(raw)-1]
	parsed, err := parsePgTextArray(inner)
	if err != nil {
		return err
	}
	*a = parsed
	return nil
}

func parsePgTextArray(inner string) ([]string, error) {
	if inner == "" {
		return []string{}, nil
	}
	var out []string
	var cur strings.Builder
	inQuotes := false
	escaped := false

	for i := 0; i < len(inner); i++ {
		ch := inner[i]
		if escaped {
			cur.WriteByte(ch)
			escaped = false
			continue
		}
		if inQuotes {
			if ch == '\\' {
				escaped = true
				continue
			}
			if ch == '"' {
				inQuotes = false
				continue
			}
			cur.WriteByte(ch)
			continue
		}
		switch ch {
		case '"':
			inQuotes = true
		case ',':
			out = append(out, cur.String())
			cur.Reset()
		default:
			cur.WriteByte(ch)
		}
	}
	if inQuotes {
		return nil, fmt.Errorf("classic_string_array: unterminated quote")
	}
	out = append(out, cur.String())
	return out, nil
}

// SysMediaObject tracks SHA-256 deduplicated R2 media keys and reference counts for GC.
type SysMediaObject struct {
	ID         uint64     `gorm:"primaryKey;autoIncrement"                   json:"id"`
	R2Key      string     `gorm:"column:r2_key;type:varchar(512);uniqueIndex" json:"r2_key"`
	SHA256     string     `gorm:"column:sha256;type:char(64);not null"        json:"sha256"`
	MIME       string     `gorm:"column:mime_type;type:varchar(64);not null"  json:"mime_type"`
	ByteSize   int64      `gorm:"column:byte_size;not null;default:0"       json:"byte_size"`
	Width      int        `gorm:"column:width;not null;default:0"           json:"width"`
	Height     int        `gorm:"column:height;not null;default:0"          json:"height"`
	RefCount   int        `gorm:"column:ref_count;not null;default:1"       json:"ref_count"`
	Status     string     `gorm:"column:status;type:varchar(20);not null"   json:"status"`
	GraceUntil *time.Time `gorm:"column:grace_until"                        json:"grace_until,omitempty"`
	CreatedAt  time.Time  `gorm:"autoCreateTime"                            json:"created_at"`
	UpdatedAt  time.Time  `gorm:"autoUpdateTime"                            json:"updated_at"`
}

func (SysMediaObject) TableName() string { return "sys_media_objects" }

// ClassicCharacter stores a Live-Linked Cast member for an AU Classic series.
type ClassicCharacter struct {
	ID            uint64          `gorm:"primaryKey;autoIncrement"                         json:"id"`
	SeriesID      uint64          `gorm:"column:series_id;not null;index"                  json:"series_id"`
	CharKey       string          `gorm:"column:char_key;type:varchar(64);not null"        json:"char_key"`
	DisplayName   string          `gorm:"column:display_name;type:varchar(120);not null"   json:"display_name"`
	FullName      *string         `gorm:"column:full_name;type:varchar(160)"               json:"full_name,omitempty"`
	Handle        *string         `gorm:"column:handle;type:varchar(80)"                   json:"handle,omitempty"`
	AvatarR2Key   *string         `gorm:"column:avatar_r2_key;type:varchar(512)"           json:"avatar_r2_key,omitempty"`
	AvatarCrop    json.RawMessage `gorm:"column:avatar_crop;type:jsonb"                    json:"avatar_crop,omitempty"`
	AvatarColor   string          `gorm:"column:avatar_color;type:varchar(16);not null"    json:"avatar_color"`
	RoleColor     *string         `gorm:"column:role_color;type:varchar(16)"               json:"role_color,omitempty"`
	RoleTag       *string         `gorm:"column:role_tag;type:varchar(32)"                 json:"role_tag,omitempty"`
	VerifiedTier   string          `gorm:"column:verified_tier;type:varchar(16);not null"          json:"verified_tier"`
	IsProtagonist  bool            `gorm:"column:is_protagonist;not null;default:false"            json:"is_protagonist"`
	Gender         string          `gorm:"column:gender;type:varchar(20);not null;default:'unspecified'" json:"gender"`
	DefaultTheme   string          `gorm:"column:default_theme;type:varchar(16);not null;default:'auto'" json:"default_theme"`
	ContactAliases json.RawMessage `gorm:"column:contact_aliases;type:jsonb;not null;default:'{}'"  json:"contact_aliases,omitempty"`
	SortOrder      int             `gorm:"column:sort_order;not null;default:0"                    json:"sort_order"`
	CreatedAt     time.Time       `gorm:"autoCreateTime"                                  json:"created_at"`
	UpdatedAt     time.Time       `gorm:"autoUpdateTime"                                  json:"updated_at"`
}

func (ClassicCharacter) TableName() string { return "classic_characters" }

// ClassicSeriesAsset references reusable face-claim/scene/wallpaper assets owned by a series.
type ClassicSeriesAsset struct {
	ID        uint64    `gorm:"primaryKey;autoIncrement"               json:"id"`
	SeriesID  uint64    `gorm:"column:series_id;not null;index"        json:"series_id"`
	CharKey   *string   `gorm:"column:char_key;type:varchar(64)"       json:"char_key,omitempty"`
	AssetType string    `gorm:"column:asset_type;type:varchar(24)"     json:"asset_type"`
	Label     *string   `gorm:"column:label;type:varchar(120)"         json:"label,omitempty"`
	R2Key     string    `gorm:"column:r2_key;type:varchar(512)"        json:"r2_key"`
	Width     int       `gorm:"column:width;not null;default:0"        json:"width"`
	Height    int       `gorm:"column:height;not null;default:0"       json:"height"`
	CreatedAt time.Time `gorm:"autoCreateTime"                          json:"created_at"`
}

func (ClassicSeriesAsset) TableName() string { return "classic_series_assets" }

// ClassicPanel represents one studio slide or uploaded carousel photo belonging to an episode.
type ClassicPanel struct {
	ID              uint64             `gorm:"primaryKey;autoIncrement"                         json:"id"`
	ClientUID       *string            `gorm:"column:client_uid;type:varchar(128)" json:"client_uid,omitempty"`
	PanelUID        string             `gorm:"column:panel_uid;type:varchar(36);uniqueIndex"    json:"panel_uid"`
	EpisodeID       uint64             `gorm:"column:episode_id;not null;index"                 json:"episode_id"`
	Position        int                `gorm:"column:position;not null"                         json:"position"`
	SourceKind      string             `gorm:"column:source_kind;type:varchar(16);not null"     json:"source_kind"`
	Mode            string             `gorm:"column:mode;type:varchar(32);not null"            json:"mode"`
	Skin            string             `gorm:"column:skin;type:varchar(48);not null"            json:"skin"`
	SchemaVersion   int                `gorm:"column:schema_version;not null;default:2"         json:"schema_version"`
	DocJSON         json.RawMessage    `gorm:"column:doc_json;type:jsonb;not null"              json:"doc_json"`
	DocHash         string             `gorm:"column:doc_hash;type:char(64);not null"           json:"doc_hash"`
	RenderedDocHash string             `gorm:"column:rendered_doc_hash;type:char(64);not null"  json:"rendered_doc_hash"`
	RenderR2Key     *string            `gorm:"column:render_r2_key;type:varchar(512)"           json:"render_r2_key,omitempty"`
	RenderChecksum  *string            `gorm:"column:render_checksum;type:char(64)"             json:"render_checksum,omitempty"`
	RenderWidth     int                `gorm:"column:render_width;not null;default:0"           json:"render_width"`
	RenderHeight    int                `gorm:"column:render_height;not null;default:0"          json:"render_height"`
	RenderStatus    string             `gorm:"column:render_status;type:varchar(16);not null"   json:"render_status"`
	RenderError     *string            `gorm:"column:render_error"                              json:"render_error,omitempty"`
	CastRefs        ClassicStringArray `gorm:"column:cast_refs;type:text[];not null"           json:"cast_refs"`
	PageID          *uint64            `gorm:"column:page_id;uniqueIndex"                       json:"page_id,omitempty"`
	CreatedAt       time.Time          `gorm:"autoCreateTime"                                  json:"created_at"`
	UpdatedAt       time.Time          `gorm:"autoUpdateTime"                                  json:"updated_at"`
}

func (ClassicPanel) TableName() string { return "classic_panels" }

// ClassicPanelBookmark ties a user bookmark to a stable panel ID across page reorders.
type ClassicPanelBookmark struct {
	UserID    uint64    `gorm:"primaryKey;column:user_id"  json:"user_id"`
	PanelID   uint64    `gorm:"primaryKey;column:panel_id" json:"panel_id"`
	CreatedAt time.Time `gorm:"autoCreateTime"             json:"created_at"`
}

func (ClassicPanelBookmark) TableName() string { return "classic_panel_bookmarks" }

// ClassicPanelComment stores reader comments tied to an individual AU Classic panel.
type ClassicPanelComment struct {
	ID        uint64     `gorm:"primaryKey;autoIncrement"      json:"id"`
	PanelID   uint64     `gorm:"column:panel_id;not null;index" json:"panel_id"`
	UserID    uint64     `gorm:"column:user_id;not null"       json:"user_id"`
	ParentID  *uint64    `gorm:"column:parent_id"              json:"parent_id,omitempty"`
	Body      string     `gorm:"column:body;not null"          json:"body"`
	CreatedAt time.Time  `gorm:"autoCreateTime"                json:"created_at"`
	DeletedAt *time.Time `gorm:"column:deleted_at"             json:"deleted_at,omitempty"`
}

func (ClassicPanelComment) TableName() string { return "classic_panel_comments" }

// ClassicRenderJob audits deferred re-render tasks triggered by roster or ratio changes.
type ClassicRenderJob struct {
	ID        uint64    `gorm:"primaryKey;autoIncrement"          json:"id"`
	PanelID   uint64    `gorm:"column:panel_id;not null;index"    json:"panel_id"`
	Reason    string    `gorm:"column:reason;type:varchar(32)"    json:"reason"`
	Status    string    `gorm:"column:status;type:varchar(20)"    json:"status"`
	Attempts  int       `gorm:"column:attempts;not null;default:0" json:"attempts"`
	LastError *string   `gorm:"column:last_error"                 json:"last_error,omitempty"`
	CreatedAt time.Time `gorm:"autoCreateTime"                    json:"created_at"`
	UpdatedAt time.Time `gorm:"autoUpdateTime"                    json:"updated_at"`
}

func (ClassicRenderJob) TableName() string { return "classic_render_jobs" }
