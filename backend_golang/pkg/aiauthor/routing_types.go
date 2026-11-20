package aiauthor

import (
	"context"
	"errors"
	"fmt"
	"time"
)

var (
	ErrNoRoute            = errors.New("no eligible AI route")
	ErrRoutingUnavailable = errors.New("Layanan AI sedang belum tersedia untuk permintaan ini. Coba lagi nanti.")
)

// Secrets belong only to the server transport boundary. JSON and debug output
// intentionally omit the secret even if a caller accidentally formats a lease.
type RouteCandidate struct {
	ID, ProviderID             uint64
	Revision, ProviderRevision int64
	Kind, Endpoint, Model      string
	Secret                     string `json:"-"`
	SupportsVision             bool
	MaxOutputTokens            int
	Timeout                    time.Duration
}

func (r RouteCandidate) String() string {
	return fmt.Sprintf("AI route key=%d provider=%d revision=%d", r.ID, r.ProviderID, r.Revision)
}
func (r RouteCandidate) GoString() string { return r.String() }

type RouteRequirements struct {
	Vision                bool
	MaxOutputTokens       int
	ExcludeKeys           []uint64
	ExcludeProviders      []uint64
	DeprioritizeProviders []uint64
}
type RouteLease struct {
	Token     string `json:"-"`
	Candidate RouteCandidate
}
type RouteOutcome struct {
	State, Code               string
	HTTPStatus                int
	RetryAt                   time.Time
	InputTokens, OutputTokens int
	ProviderRequestID         string
}
type RoutingStore interface {
	Configured(context.Context) (managed, configured bool, err error)
	Acquire(context.Context, RouteRequirements) (RouteLease, error)
	Finish(context.Context, RouteLease, RouteOutcome) error
}
type RouterConfig struct {
	TotalTimeout       time.Duration
	MaxAttempts        int
	AllowLocalEndpoint bool
}
