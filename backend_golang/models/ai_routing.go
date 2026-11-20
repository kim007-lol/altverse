package models

import (
	"fmt"
	"time"
)

// Routing rows contain bounded configuration and encrypted credentials only.
// Never serialize these persistence models directly in an HTTP response.
type AIRoutingSettings struct {
	ID        int       `gorm:"primaryKey" json:"-"`
	Managed   bool      `json:"-"`
	UpdatedAt time.Time `json:"-"`
}

func (AIRoutingSettings) TableName() string { return "ai_routing_settings" }

type AIProviderConfig struct {
	ID              uint64     `gorm:"primaryKey" json:"-"`
	Name            string     `json:"-"`
	Kind            string     `json:"-"`
	Endpoint        string     `json:"-"`
	Model           string     `json:"-"`
	Enabled         bool       `json:"-"`
	SupportsVision  bool       `json:"-"`
	MaxOutputTokens int        `json:"-"`
	TimeoutSeconds  int        `json:"-"`
	Revision        int64      `json:"-"`
	CreatedAt       time.Time  `json:"-"`
	UpdatedAt       time.Time  `json:"-"`
	DeletedAt       *time.Time `json:"-"`
}

func (AIProviderConfig) TableName() string { return "ai_provider_configs" }

type AIProviderCredential struct {
	ID                  uint64     `gorm:"primaryKey" json:"-"`
	ProviderID          uint64     `json:"-"`
	UID                 string     `json:"-"`
	Label               string     `json:"-"`
	Ciphertext          string     `json:"-"`
	KeyHash             string     `json:"-"`
	MaskedKey           string     `json:"-"`
	Enabled             bool       `json:"-"`
	MaxConcurrent       int        `json:"-"`
	Revision            int64      `json:"-"`
	Status              string     `json:"-"`
	LastCode            string     `json:"-"`
	CooldownUntil       *time.Time `json:"-"`
	LastUsedAt          *time.Time `json:"-"`
	LastSuccessAt       *time.Time `json:"-"`
	LastFailureAt       *time.Time `json:"-"`
	ConsecutiveFailures int        `json:"-"`
	TotalRequests       int64      `json:"-"`
	Successes           int64      `json:"-"`
	Failures            int64      `json:"-"`
	InputTokens         int64      `json:"-"`
	OutputTokens        int64      `json:"-"`
	CreatedAt           time.Time  `json:"-"`
	UpdatedAt           time.Time  `json:"-"`
	DeletedAt           *time.Time `json:"-"`
}

func (AIProviderCredential) TableName() string { return "ai_provider_credentials" }
func (k AIProviderCredential) String() string {
	return fmt.Sprintf("AI credential id=%d provider=%d revision=%d", k.ID, k.ProviderID, k.Revision)
}
func (k AIProviderCredential) GoString() string { return k.String() }

type AIRoutingLease struct {
	Token            string     `gorm:"primaryKey" json:"-"`
	KeyID            uint64     `json:"-"`
	ProviderID       uint64     `json:"-"`
	KeyRevision      int64      `json:"-"`
	ProviderRevision int64      `json:"-"`
	StartedAt        time.Time  `json:"-"`
	ExpiresAt        time.Time  `json:"-"`
	FinishedAt       *time.Time `json:"-"`
	Status           string     `json:"-"`
}

func (AIRoutingLease) TableName() string { return "ai_routing_leases" }
