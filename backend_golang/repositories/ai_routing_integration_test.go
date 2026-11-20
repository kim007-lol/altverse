package repositories

import (
	"context"
	"errors"
	"net"
	"net/netip"
	"os"
	"strings"
	"sync"
	"testing"
	"time"

	"aureader/backend/models"
	"aureader/backend/pkg/aiauthor"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/stdlib"
	"gorm.io/driver/postgres"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
	"gorm.io/gorm/logger"
)

// These tests never consult application .env files and never bootstrap or clear
// schemas. The caller must explicitly supply the already-provisioned owned QC
// database. Ordinary go test runs skip them without ALTVERSE_ROUTING_QC_DSN.
func routingPostgresConfig(dsn string) (*pgx.ConnConfig, error) {
	config, err := pgx.ParseConfig(dsn)
	if err != nil || config.Database != "altverse_qc" || !routingPostgresLoopback(config.Host) {
		return nil, errors.New("routing integration requires the owned loopback altverse_qc database")
	}
	for _, fallback := range config.Fallbacks {
		if !routingPostgresLoopback(fallback.Host) {
			return nil, errors.New("routing integration rejects nonloopback fallback hosts")
		}
	}
	// Pin even localhost to a loopback literal at connect time. Do not allow a
	// DSN fallback, resolver change, or Unix socket to escape the QC boundary.
	config.DialFunc = func(ctx context.Context, network, address string) (net.Conn, error) {
		host, port, splitErr := net.SplitHostPort(address)
		if splitErr != nil || !routingPostgresLoopback(host) {
			return nil, errors.New("routing integration connection rejected")
		}
		if host == "localhost" {
			host = "127.0.0.1"
		}
		return (&net.Dialer{Timeout: 3 * time.Second}).DialContext(ctx, network, net.JoinHostPort(host, port))
	}
	config.ConnectTimeout = 3 * time.Second
	config.RuntimeParams = map[string]string{"application_name": "altverse-routing-integration", "search_path": "public", "statement_timeout": "6000", "lock_timeout": "5000"}
	return config, nil
}
func routingPostgresLoopback(host string) bool {
	if host == "localhost" {
		return true
	}
	address, err := netip.ParseAddr(host)
	return err == nil && address.Unmap().IsLoopback()
}

type routingPostgresFixture struct {
	db       *gorm.DB
	provider models.AIProviderConfig
	key      models.AIProviderCredential
}

func ownedRoutingPostgres(t *testing.T) routingPostgresFixture {
	t.Helper()
	dsn := os.Getenv("ALTVERSE_ROUTING_QC_DSN")
	if dsn == "" {
		t.Skip("opt-in owned PostgreSQL QC: set ALTVERSE_ROUTING_QC_DSN")
	}
	config, err := routingPostgresConfig(dsn)
	if err != nil {
		t.Fatal("routing QC DSN rejected; use only loopback and database altverse_qc")
	}
	connection := stdlib.OpenDB(*config)
	connection.SetMaxOpenConns(12)
	connection.SetMaxIdleConns(4)
	t.Cleanup(func() { _ = connection.Close() })
	db, err := gorm.Open(postgres.New(postgres.Config{Conn: connection}), &gorm.Config{Logger: logger.Default.LogMode(logger.Silent)})
	if err != nil {
		t.Fatal("owned routing QC PostgreSQL unavailable")
	}
	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
	defer cancel()
	var actualDatabase string
	if err := db.WithContext(ctx).Raw("SELECT current_database()").Scan(&actualDatabase).Error; err != nil || actualDatabase != "altverse_qc" {
		t.Fatal("connected database failed the owned routing QC guard")
	}
	uid := uuid.NewString()
	now := time.Now().UTC()
	provider := models.AIProviderConfig{Name: "Owned PG routing " + uid, Kind: "openai_compatible", Endpoint: "https://owned-qc.invalid/v1/chat/completions", Model: "owned-fixture-model", Enabled: true, SupportsVision: true, MaxOutputTokens: 6000, TimeoutSeconds: 30, Revision: 1, CreatedAt: now, UpdatedAt: now}
	if db.WithContext(ctx).Create(&provider).Error != nil {
		t.Fatal("owned routing fixture creation failed; provision the additive routing schema first")
	}
	// Register cleanup immediately; a partially created fixture is still owned.
	t.Cleanup(func() {
		cleanupCtx, cleanupCancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cleanupCancel()
		var leases []models.AIRoutingLease
		if db.WithContext(cleanupCtx).Where("provider_id = ? AND finished_at IS NULL", provider.ID).Find(&leases).Error == nil {
			for _, lease := range leases {
				_ = db.WithContext(cleanupCtx).Model(&models.AIRoutingLease{}).Where("token = ? AND provider_id = ?", lease.Token, provider.ID).Updates(map[string]any{"finished_at": time.Now().UTC(), "status": "cancelled"}).Error
			}
		}
		var current models.AIProviderConfig
		if db.WithContext(cleanupCtx).Where("id = ? AND deleted_at IS NULL", provider.ID).First(&current).Error == nil {
			if NewAIRoutingRepository(db).DeleteProvider(cleanupCtx, current.ID, current.Revision) != nil {
				t.Error("owned routing fixture could not be soft-deleted")
			}
		}
	})
	key := models.AIProviderCredential{ProviderID: provider.ID, UID: uid, Label: "Owned fixture only", Ciphertext: "owned-fictional-ciphertext-" + uid, KeyHash: strings.Repeat("0", 32) + strings.ReplaceAll(uid, "-", ""), MaskedKey: "masked-QC", Enabled: true, MaxConcurrent: 2, Revision: 1, Status: "unknown", CreatedAt: now, UpdatedAt: now}
	if db.WithContext(ctx).Create(&key).Error != nil {
		t.Fatal("owned routing credential fixture creation failed")
	}
	// The tested repository SQL still executes normally, but its candidate query
	// is scoped to this fixture's provider so another QC provider cannot be used.
	callbackName := "owned-routing-scope-" + uid
	if db.Callback().Query().Before("gorm:query").Register(callbackName, func(tx *gorm.DB) {
		if tx.Statement.TableExpr != nil && tx.Statement.TableExpr.SQL == "ai_provider_credentials AS k" {
			tx.Statement.AddClause(clause.Where{Exprs: []clause.Expression{clause.Expr{SQL: "p.id = ?", Vars: []any{provider.ID}}}})
		}
	}) != nil {
		t.Fatal("owned routing query scope could not be installed")
	}
	return routingPostgresFixture{db: db, provider: provider, key: key}
}

func routingPGLease(acquired AIRoutingAcquisition) aiauthor.RouteLease {
	return aiauthor.RouteLease{Token: acquired.Lease.Token, Candidate: aiauthor.RouteCandidate{ID: acquired.Key.ID, ProviderID: acquired.Provider.ID, Revision: acquired.Key.Revision, ProviderRevision: acquired.Provider.Revision}}
}
func routingPGAcquire(t *testing.T, fixture routingPostgresFixture) aiauthor.RouteLease {
	t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), 4*time.Second)
	defer cancel()
	acquired, err := NewAIRoutingRepository(fixture.db).Acquire(ctx, aiauthor.RouteRequirements{MaxOutputTokens: 6000}, 0, 0)
	if err != nil || acquired.Key.ID != fixture.key.ID || acquired.Provider.ID != fixture.provider.ID {
		t.Fatal("owned routing fixture acquisition failed")
	}
	return routingPGLease(acquired)
}
func routingPGFinish(t *testing.T, fixture routingPostgresFixture, lease aiauthor.RouteLease, outcome aiauthor.RouteOutcome) {
	t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), 4*time.Second)
	defer cancel()
	if NewAIRoutingRepository(fixture.db).Finish(ctx, lease, outcome) != nil {
		t.Fatal("owned routing fixture completion failed")
	}
}
func routingPGKey(t *testing.T, fixture routingPostgresFixture) models.AIProviderCredential {
	t.Helper()
	var key models.AIProviderCredential
	if fixture.db.Where("id = ?", fixture.key.ID).First(&key).Error != nil {
		t.Fatal("owned routing fixture read failed")
	}
	return key
}

func TestAIRoutingPostgresDSNGuard(t *testing.T) {
	for _, dsn := range []string{"postgres://owned:fixture@db.example.com/altverse_qc", "postgres://owned:fixture@127.0.0.1/production", "host=127.0.0.1,db.example.com dbname=altverse_qc user=owned password=fixture", "host=/var/run/postgresql dbname=altverse_qc user=owned"} {
		if _, err := routingPostgresConfig(dsn); err == nil {
			t.Fatal("routing integration accepted an unowned destination")
		}
	}
	if _, err := routingPostgresConfig("postgres://owned:fixture@127.0.0.1:60506/altverse_qc?sslmode=disable"); err != nil {
		t.Fatal("explicit owned loopback DSN rejected")
	}
}

func TestAIRoutingPostgresConcurrentAcquisitionCap(t *testing.T) {
	fixture := ownedRoutingPostgres(t)
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	type result struct {
		acquired AIRoutingAcquisition
		err      error
	}
	const workers = 16
	start := make(chan struct{})
	results := make(chan result, workers)
	for range workers {
		go func() {
			<-start
			row, err := NewAIRoutingRepository(fixture.db).Acquire(ctx, aiauthor.RouteRequirements{MaxOutputTokens: 6000}, 0, 0)
			results <- result{row, err}
		}()
	}
	close(start)
	leases := []aiauthor.RouteLease{}
	for range workers {
		select {
		case result := <-results:
			if result.err == nil {
				if result.acquired.Key.ID != fixture.key.ID {
					t.Fatal("fixture query scope escaped")
				}
				leases = append(leases, routingPGLease(result.acquired))
			} else if !errors.Is(result.err, aiauthor.ErrNoRoute) {
				t.Fatal("concurrent owned routing acquisition failed")
			}
		case <-ctx.Done():
			t.Fatal("concurrent owned routing acquisition did not finish")
		}
	}
	if len(leases) < 1 || len(leases) > 2 {
		t.Fatalf("concurrency cap 2 admitted %d calls", len(leases))
	}
	// SKIP LOCKED may reject contenders while the first short transaction holds
	// the only key. Fill its second slot sequentially, then prove the hard cap.
	if len(leases) == 1 {
		leases = append(leases, routingPGAcquire(t, fixture))
	}
	if _, err := NewAIRoutingRepository(fixture.db).Acquire(ctx, aiauthor.RouteRequirements{}, 0, 0); !errors.Is(err, aiauthor.ErrNoRoute) {
		t.Fatal("third simultaneous lease exceeded cap 2")
	}
	if key := routingPGKey(t, fixture); key.TotalRequests != 2 {
		t.Fatal("acquisition counter was not atomic")
	}
	for _, lease := range leases {
		routingPGFinish(t, fixture, lease, aiauthor.RouteOutcome{State: "ready"})
	}
}

type routingPGPhase struct{}

func TestAIRoutingPostgresForeignKeyLockOrder(t *testing.T) {
	fixture := ownedRoutingPostgres(t)
	first := routingPGAcquire(t, fixture)
	ctx, cancel := context.WithTimeout(context.Background(), 8*time.Second)
	defer cancel()
	acquireHeld, providerHeld := make(chan struct{}), make(chan struct{})
	releaseAcquire, releaseFinish := make(chan struct{}), make(chan struct{})
	var acquireSignal, providerSignal, acquireRelease, finishRelease sync.Once
	var workers sync.WaitGroup
	defer func() {
		cancel()
		acquireRelease.Do(func() { close(releaseAcquire) })
		finishRelease.Do(func() { close(releaseFinish) })
		done := make(chan struct{})
		go func() { workers.Wait(); close(done) }()
		select {
		case <-done:
		case <-time.After(3 * time.Second):
			t.Error("owned routing worker did not stop after cancellation")
		}
	}()
	fixture.db.Callback().Create().Before("gorm:create").Register("owned-routing-acquire-barrier", func(tx *gorm.DB) {
		if tx.Statement.Context.Value(routingPGPhase{}) == "acquire" && tx.Statement.Table == "ai_routing_leases" {
			acquireSignal.Do(func() { close(acquireHeld) })
			select {
			case <-releaseAcquire:
			case <-tx.Statement.Context.Done():
				tx.AddError(tx.Statement.Context.Err())
			}
		}
	})
	fixture.db.Callback().Query().After("gorm:query").Register("owned-routing-finish-barrier", func(tx *gorm.DB) {
		if tx.Statement.Context.Value(routingPGPhase{}) == "finish" && tx.Statement.Table == "ai_provider_configs" && tx.Error == nil {
			providerSignal.Do(func() { close(providerHeld) })
			select {
			case <-releaseFinish:
			case <-tx.Statement.Context.Done():
				tx.AddError(tx.Statement.Context.Err())
			}
		}
	})
	type acquiredResult struct {
		row AIRoutingAcquisition
		err error
	}
	acquired, finished := make(chan acquiredResult, 1), make(chan error, 1)
	workers.Add(1)
	go func() {
		defer workers.Done()
		row, err := NewAIRoutingRepository(fixture.db).Acquire(context.WithValue(ctx, routingPGPhase{}, "acquire"), aiauthor.RouteRequirements{}, 0, 0)
		acquired <- acquiredResult{row, err}
	}()
	select {
	case <-acquireHeld:
	case <-ctx.Done():
		t.Fatal("Acquire did not reach the key-held lease INSERT barrier")
	}
	workers.Add(1)
	go func() {
		defer workers.Done()
		finished <- NewAIRoutingRepository(fixture.db).Finish(context.WithValue(ctx, routingPGPhase{}, "finish"), first, aiauthor.RouteOutcome{State: "ready"})
	}()
	select {
	case <-providerHeld:
	case <-ctx.Done():
		t.Fatal("Finish did not reach its provider-held barrier")
	}
	acquireRelease.Do(func() { close(releaseAcquire) })
	var second aiauthor.RouteLease
	select {
	case result := <-acquired:
		if result.err != nil {
			t.Fatal("Acquire could not finish while Finish held the provider row")
		}
		second = routingPGLease(result.row)
	case <-time.After(2 * time.Second):
		t.Fatal("provider lock blocked lease FK KEY SHARE; old provider FOR UPDATE would deadlock")
	}
	finishRelease.Do(func() { close(releaseFinish) })
	select {
	case err := <-finished:
		if err != nil {
			t.Fatal("Finish failed after the credential row was released")
		}
	case <-ctx.Done():
		t.Fatal("Finish remained blocked after Acquire committed")
	}
	routingPGFinish(t, fixture, second, aiauthor.RouteOutcome{State: "ready"})
}

func TestAIRoutingPostgresHealthOrderingAndReplacement(t *testing.T) {
	fixture := ownedRoutingPostgres(t)
	older, limited := routingPGAcquire(t, fixture), routingPGAcquire(t, fixture)
	deadline := time.Now().UTC().Add(2 * time.Minute)
	routingPGFinish(t, fixture, limited, aiauthor.RouteOutcome{State: "rate_limited", RetryAt: deadline})
	routingPGFinish(t, fixture, older, aiauthor.RouteOutcome{State: "ready", InputTokens: 2, OutputTokens: 1})
	key := routingPGKey(t, fixture)
	if key.Status != "rate_limited" || key.CooldownUntil == nil || key.CooldownUntil.Before(deadline.Add(-time.Millisecond)) {
		t.Fatal("older success erased newer rate limit")
	}
	// Only this exact owned fixture is adjusted so a new post-failure probe can
	// demonstrate recovery without waiting for the normal anti-spam interval.
	if fixture.db.Model(&models.AIProviderCredential{}).Where("id = ?", fixture.key.ID).Update("last_used_at", time.Now().UTC().Add(-10*time.Second)).Error != nil {
		t.Fatal("owned fixture probe setup failed")
	}
	probe, err := NewAIRoutingRepository(fixture.db).Acquire(context.Background(), aiauthor.RouteRequirements{}, fixture.key.ID, key.Revision)
	if err != nil {
		t.Fatal("fresh owned recovery probe failed")
	}
	routingPGFinish(t, fixture, routingPGLease(probe), aiauthor.RouteOutcome{State: "ready"})
	older, newer := routingPGAcquire(t, fixture), routingPGAcquire(t, fixture)
	routingPGFinish(t, fixture, newer, aiauthor.RouteOutcome{State: "ready"})
	routingPGFinish(t, fixture, older, aiauthor.RouteOutcome{State: "invalid"})
	if key = routingPGKey(t, fixture); key.Status != "ready" || key.CooldownUntil != nil {
		t.Fatal("older authentication failure poisoned a newer successful health result")
	}
	stale := routingPGAcquire(t, fixture)
	if NewAIRoutingRepository(fixture.db).UpdateKey(context.Background(), fixture.key.ID, key.Revision, map[string]any{"ciphertext": "owned-replacement-fixture", "key_hash": strings.Repeat("f", 64), "masked_key": "masked-new-QC", "status": "unknown", "last_code": "", "cooldown_until": nil}) != nil {
		t.Fatal("owned replacement credential update failed")
	}
	routingPGFinish(t, fixture, stale, aiauthor.RouteOutcome{State: "invalid"})
	if key = routingPGKey(t, fixture); key.Revision != 2 || key.Status != "unknown" || key.Ciphertext != "owned-replacement-fixture" {
		t.Fatal("old revision changed replacement credential health")
	}
	stale = routingPGAcquire(t, fixture)
	updates := map[string]any{"name": fixture.provider.Name, "kind": fixture.provider.Kind, "endpoint": fixture.provider.Endpoint, "model": "owned-model-reconfigured", "enabled": true, "supports_vision": true, "max_output_tokens": 6000, "timeout_seconds": 30}
	if NewAIRoutingRepository(fixture.db).UpdateProvider(context.Background(), fixture.provider.ID, fixture.provider.Revision, updates) != nil {
		t.Fatal("owned provider revision update failed")
	}
	routingPGFinish(t, fixture, stale, aiauthor.RouteOutcome{State: "invalid"})
	if key = routingPGKey(t, fixture); key.Status != "unknown" {
		t.Fatal("old provider revision poisoned the current configuration")
	}
}
