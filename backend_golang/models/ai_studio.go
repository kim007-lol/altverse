package models

import "time"

// AI payloads are encrypted immutable R2 objects. Rows contain only bounded
// indexing, ownership, revision, usage and operational metadata.
type AISeriesMemory struct {
	SeriesID   uint64    `gorm:"primaryKey" json:"series_id"`
	AuthorID   uint64    `gorm:"not null;index" json:"-"`
	Revision   int64     `gorm:"not null;default:1" json:"revision"`
	PayloadRef string    `gorm:"type:varchar(512);not null;default:''" json:"-"`
	CreatedAt  time.Time `json:"-"`
	UpdatedAt  time.Time `json:"-"`
}

func (AISeriesMemory) TableName() string { return "ai_series_memories" }

type AIEpisodeMemory struct {
	EpisodeID  uint64    `gorm:"primaryKey" json:"episode_id"`
	SeriesID   uint64    `gorm:"not null;index" json:"-"`
	AuthorID   uint64    `gorm:"not null;index" json:"-"`
	SourceHash string    `gorm:"type:char(64);not null" json:"source_hash"`
	SourceKind string    `gorm:"type:varchar(32);not null" json:"source_kind"`
	Summary    string    `gorm:"type:varchar(1600);not null;default:''" json:"summary"`
	TailText   string    `gorm:"type:varchar(2400);not null;default:''" json:"tail_text"`
	Quality    string    `gorm:"type:varchar(16);not null;default:sparse" json:"quality"`
	Confirmed  bool      `gorm:"not null;default:false" json:"confirmed"`
	PayloadRef string    `gorm:"type:varchar(512);not null;default:''" json:"-"`
	UpdatedAt  time.Time `json:"-"`
}

func (AIEpisodeMemory) TableName() string { return "ai_episode_memories" }

type AIEpisodeSession struct {
	EpisodeID   uint64    `gorm:"primaryKey" json:"episode_id"`
	SeriesID    uint64    `gorm:"not null;index" json:"-"`
	AuthorID    uint64    `gorm:"not null;index" json:"-"`
	Revision    int64     `gorm:"not null;default:1" json:"revision"`
	Stage       string    `gorm:"type:varchar(24);not null;default:brainstorm" json:"stage"`
	PayloadRef  string    `gorm:"type:varchar(512);not null;default:''" json:"-"`
	LastApplyID string    `gorm:"type:varchar(36);not null;default:''" json:"-"`
	CreatedAt   time.Time `json:"-"`
	UpdatedAt   time.Time `json:"-"`
}

func (AIEpisodeSession) TableName() string { return "ai_episode_sessions" }

type AIJob struct {
	ID                string     `gorm:"type:varchar(36);primaryKey" json:"id"`
	AuthorID          uint64     `gorm:"not null;index" json:"-"`
	SeriesID          uint64     `gorm:"not null;index" json:"-"`
	EpisodeID         uint64     `gorm:"not null;index" json:"-"`
	RequestID         string     `gorm:"type:varchar(128);not null" json:"-"`
	RequestHash       string     `gorm:"type:char(64);not null" json:"-"`
	DigestHash        string     `gorm:"type:varchar(64);not null;default:''" json:"-"`
	Action            string     `gorm:"type:varchar(16);not null" json:"action"`
	Bucket            string     `gorm:"type:varchar(16);not null" json:"-"`
	QuotaDay          time.Time  `gorm:"type:date;not null" json:"-"`
	Status            string     `gorm:"type:varchar(16);not null;default:queued" json:"status"`
	InputRef          string     `gorm:"type:varchar(512);not null" json:"-"`
	ResultRef         string     `gorm:"type:varchar(512);not null;default:''" json:"-"`
	SessionRevision   int64      `gorm:"not null" json:"-"`
	MemoryRevision    int64      `gorm:"not null" json:"-"`
	CanvasFingerprint string     `gorm:"type:char(64);not null" json:"-"`
	ErrorCode         string     `gorm:"type:varchar(32);not null;default:''" json:"error_code"`
	Message           string     `gorm:"type:varchar(512);not null;default:''" json:"message"`
	InputTokens       int64      `gorm:"not null;default:0" json:"input_tokens"`
	OutputTokens      int64      `gorm:"not null;default:0" json:"output_tokens"`
	Model             string     `gorm:"type:varchar(128);not null;default:''" json:"model"`
	ProviderRequestID string     `gorm:"type:varchar(128);not null;default:''" json:"-"`
	LeaseUntil        *time.Time `json:"-"`
	StartedAt         *time.Time `json:"-"`
	FinishedAt        *time.Time `json:"-"`
	CreatedAt         time.Time  `json:"-"`
	UpdatedAt         time.Time  `json:"-"`
}

func (AIJob) TableName() string { return "ai_generation_logs" }

type AIQuotaDay struct {
	AuthorID uint64    `gorm:"primaryKey"`
	Day      time.Time `gorm:"type:date;primaryKey"`
	Bucket   string    `gorm:"type:varchar(16);primaryKey"`
	Used     int       `gorm:"not null;default:0"`
}

func (AIQuotaDay) TableName() string { return "ai_usage_daily" }

type AIAttachment struct {
	ID          string    `gorm:"type:varchar(36);primaryKey" json:"id"`
	RequestID   string    `gorm:"type:varchar(128);not null;default:''" json:"-"`
	ContentHash string    `gorm:"type:varchar(64);not null;default:''" json:"-"`
	AuthorID    uint64    `gorm:"not null;index" json:"-"`
	SeriesID    uint64    `gorm:"not null" json:"-"`
	EpisodeID   uint64    `gorm:"not null;index" json:"-"`
	PayloadRef  string    `gorm:"type:varchar(512);not null" json:"-"`
	MIME        string    `gorm:"type:varchar(64);not null" json:"mime"`
	ExpiresAt   time.Time `gorm:"not null;index" json:"expires_at"`
	CreatedAt   time.Time `json:"-"`
}

func (AIAttachment) TableName() string { return "ai_private_attachments" }

type AIApply struct {
	ID               string    `gorm:"type:varchar(36);primaryKey" json:"id"`
	AuthorID         uint64    `gorm:"not null;index" json:"-"`
	SeriesID         uint64    `gorm:"not null" json:"-"`
	EpisodeID        uint64    `gorm:"not null;index" json:"-"`
	RequestID        string    `gorm:"type:varchar(128);not null" json:"-"`
	ProposalID       string    `gorm:"type:varchar(36);not null" json:"-"`
	BeforeRef        string    `gorm:"type:varchar(512);not null" json:"-"`
	AfterFingerprint string    `gorm:"type:char(64);not null" json:"-"`
	Undone           bool      `gorm:"not null;default:false" json:"undone"`
	CreatedAt        time.Time `json:"-"`
}

func (AIApply) TableName() string { return "ai_draft_applies" }
