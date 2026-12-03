package reader

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"strconv"
	"strings"
	"sync"
	"testing"
	"time"

	"aureader/backend/models"
	"aureader/backend/pkg/media"
	"aureader/backend/pkg/r2"
	"gorm.io/gorm"
)

// This executes the real GORM callbacks and workflow against a serialized
// in-memory transaction pool. SQL shape is checked, not PostgreSQL persistence.
type proofTxPool struct {
	dryRunPool
	mu                      sync.Mutex
	begin, rollback, commit func()
	commitError             func() error
}
type proofTx struct {
	dryRunPool
	pool *proofTxPool
	done bool
}

func (p *proofTxPool) BeginTx(context.Context, *sql.TxOptions) (gorm.ConnPool, error) {
	p.mu.Lock()
	if p.begin != nil {
		p.begin()
	}
	return &proofTx{pool: p}, nil
}
func (p *proofTx) Commit() error {
	if p.done {
		return sql.ErrTxDone
	}
	p.done = true
	if p.pool.commit != nil {
		p.pool.commit()
	}
	var err error
	if p.pool.commitError != nil {
		err = p.pool.commitError()
	}
	p.pool.mu.Unlock()
	return err
}
func (p *proofTx) Rollback() error {
	if p.done {
		return sql.ErrTxDone
	}
	p.done = true
	if p.pool.rollback != nil {
		p.pool.rollback()
	}
	p.pool.mu.Unlock()
	return nil
}

type proofWorkflowState struct {
	mu                                                 sync.Mutex
	order                                              models.TopUp
	registry                                           map[string]models.SysMediaObject
	objects                                            map[string][]byte
	puts                                               int
	newStages                                          int
	deletes                                            []string
	failAttach, zeroAttach, failDelete, otherReference bool
	committed                                          bool
	requireCommittedDelete                             string
	failPut, failCommit, commitAppliedOnError          bool
}

func proofWorkflowFixture(t *testing.T) (*WalletController, *proofWorkflowState) {
	t.Helper()
	db := newDryRunDB(t)
	state := &proofWorkflowState{order: models.TopUp{ID: 17, UserID: 7, MidtransOrderID: "COIN-17", Status: "pending"}, registry: map[string]models.SysMediaObject{}, objects: map[string][]byte{}}
	pool := &proofTxPool{}
	db.Config.ConnPool = pool
	db.Statement.ConnPool = pool
	var beforeOrder models.TopUp
	var beforeRegistry map[string]models.SysMediaObject
	var beforePuts int
	pool.begin = func() {
		state.mu.Lock()
		state.committed = false
		beforeOrder = state.order
		beforePuts = state.puts
		beforeRegistry = map[string]models.SysMediaObject{}
		for k, v := range state.registry {
			beforeRegistry[k] = v
		}
		state.mu.Unlock()
	}
	pool.rollback = func() { state.mu.Lock(); state.order = beforeOrder; state.registry = beforeRegistry; state.mu.Unlock() }
	pool.commit = func() { state.mu.Lock(); state.committed = true; state.mu.Unlock() }
	pool.commitError = func() error {
		state.mu.Lock()
		defer state.mu.Unlock()
		// Inject failure at the upload/pointer commit, not the read-only preflight.
		if !state.failCommit || state.puts == beforePuts {
			return nil
		}
		if !state.commitAppliedOnError {
			state.order = beforeOrder
			state.registry = beforeRegistry
			state.committed = false
		}
		return errors.New("injected commit response failure")
	}
	if err := db.Callback().Query().After("gorm:query").Register("test:proof_query", func(tx *gorm.DB) {
		state.mu.Lock()
		defer state.mu.Unlock()
		switch value := tx.Statement.Dest.(type) {
		case *models.TopUp:
			if _, insideTx := tx.Statement.ConnPool.(*proofTx); insideTx && !strings.Contains(tx.Statement.SQL.String(), "FOR UPDATE") {
				t.Error("replacement must lock the owned order across instances")
			}
			*value = state.order
			tx.RowsAffected = 1
		case *models.SysMediaObject:
			key := fmt.Sprint(tx.Statement.Vars[0])
			record, exists := state.registry[key]
			if !exists {
				tx.AddError(gorm.ErrRecordNotFound)
				return
			}
			*value = record
			tx.RowsAffected = 1
		case *int64:
			key := fmt.Sprint(tx.Statement.Vars[0])
			if state.otherReference || state.order.PaymentURL != nil && strings.HasSuffix(*state.order.PaymentURL, key) {
				*value = 1
			} else {
				*value = 0
			}
			tx.RowsAffected = 1
		}
	}); err != nil {
		t.Fatal(err)
	}
	if err := db.Callback().Create().After("gorm:create").Register("test:proof_stage", func(tx *gorm.DB) {
		state.mu.Lock()
		defer state.mu.Unlock()
		if tx.Statement.Table != "sys_media_objects" {
			t.Errorf("unexpected create: %s", tx.Statement.Table)
			return
		}
		values := tx.Statement.Dest.(map[string]any)
		key := values["r2_key"].(string)
		_, existing := state.registry[key]
		if !existing {
			state.newStages++
		}
		_, stored := state.objects[key]
		if _, insideTx := tx.Statement.ConnPool.(*proofTx); insideTx && !existing && !stored {
			t.Error("new upload staging must commit before the pointer transaction")
		}
		grace := values["grace_until"].(time.Time)
		state.registry[key] = models.SysMediaObject{R2Key: key, SHA256: values["sha256"].(string), MIME: values["mime_type"].(string), ByteSize: values["byte_size"].(int64), Status: values["status"].(string), GraceUntil: &grace}
		tx.RowsAffected = 1
	}); err != nil {
		t.Fatal(err)
	}
	if err := db.Callback().Update().After("gorm:update").Register("test:proof_update", func(tx *gorm.DB) {
		state.mu.Lock()
		defer state.mu.Unlock()
		values := tx.Statement.Dest.(map[string]any)
		if tx.Statement.Table == "trx_top_ups" {
			if !strings.Contains(tx.Statement.SQL.String(), "user_id") || !strings.Contains(tx.Statement.SQL.String(), "status") {
				t.Error("proof attach lost owner/pending predicate")
			}
			if state.failAttach {
				tx.AddError(errors.New("injected attach failure"))
				return
			}
			if state.zeroAttach {
				tx.RowsAffected = 0
				return
			}
			url := values["payment_url"].(string)
			state.order.PaymentURL = &url
			state.order.UpdatedAt = time.Now().UTC()
			tx.RowsAffected = 1
			return
		}
		if tx.Statement.Table == "sys_media_objects" {
			for key, record := range state.registry {
				matched := false
				for _, arg := range tx.Statement.Vars {
					if arg == key {
						matched = true
					}
				}
				if !matched {
					continue
				}
				if status, ok := values["status"].(string); ok {
					record.Status = status
				}
				if count, ok := values["ref_count"].(int); ok {
					record.RefCount = count
				}
				if _, exists := values["grace_until"]; exists && values["grace_until"] == nil {
					record.GraceUntil = nil
				}
				state.registry[key] = record
			}
			tx.RowsAffected = 1
		}
	}); err != nil {
		t.Fatal(err)
	}
	if err := db.Callback().Delete().After("gorm:delete").Register("test:discard_proof_stage", func(tx *gorm.DB) {
		state.mu.Lock()
		defer state.mu.Unlock()
		if tx.Statement.Table != "sys_media_objects" || !strings.Contains(tx.Statement.SQL.String(), "ref_count = 0") {
			t.Errorf("unexpected registry discard: %s", tx.Statement.SQL.String())
			return
		}
		key := fmt.Sprint(tx.Statement.Vars[0])
		record, exists := state.registry[key]
		if exists && record.Status == models.MediaStatusPendingGC && record.RefCount == 0 {
			delete(state.registry, key)
			tx.RowsAffected = 1
		}
	}); err != nil {
		t.Fatal(err)
	}
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, req *http.Request) {
		key := strings.TrimPrefix(req.URL.Path, "/test/")
		state.mu.Lock()
		defer state.mu.Unlock()
		switch req.Method {
		case http.MethodPut:
			intent, exists := state.registry[key]
			if !exists {
				t.Error("object PUT happened before durable staging")
			}
			if intent.GraceUntil == nil || !intent.GraceUntil.After(time.Now().Add(time.Minute)) {
				t.Error("staged proof may be collected while its bounded upload is in flight")
			}
			state.puts++
			state.objects[key], _ = io.ReadAll(req.Body)
			if state.failPut {
				w.WriteHeader(http.StatusForbidden)
				return
			}
		case http.MethodHead:
			data, exists := state.objects[key]
			if !exists {
				w.WriteHeader(404)
				return
			}
			w.Header().Set("Content-Length", strconv.Itoa(len(data)))
			w.Header().Set("Content-Type", "image/png")
		case http.MethodDelete:
			if key == state.requireCommittedDelete && !state.committed {
				t.Error("superseded proof deleted before pointer transaction committed")
			}
			if state.failDelete {
				w.WriteHeader(http.StatusForbidden)
				return
			}
			if state.order.PaymentURL != nil && strings.HasSuffix(*state.order.PaymentURL, key) {
				t.Error("deleted the live proof")
			}
			state.deletes = append(state.deletes, key)
			delete(state.objects, key)
		default:
			t.Errorf("unexpected object operation: %s", req.Method)
			w.WriteHeader(400)
		}
	}))
	t.Cleanup(server.Close)
	storage, err := r2.New(r2.Config{Endpoint: server.URL, AccessKey: "local", SecretKey: "local", Bucket: "test", PublicURL: "https://cdn.example.test"})
	if err != nil {
		t.Fatal(err)
	}
	h := NewWalletController(nil, nil, nil, nil, db, nil)
	h.SetStorage(storage)
	return h, state
}

func replaceFixtureProof(t *testing.T, h *WalletController, s *proofWorkflowState, data string) (proofUploadResult, error) {
	t.Helper()
	s.mu.Lock()
	order := s.order
	s.mu.Unlock()
	return h.replacePreparedTopUpProof(context.Background(), &order, []byte(data), "image/png", media.Report{Kind: media.KindImage, StoredByte: int64(len(data)), OriginalByte: int64(len(data))})
}

func TestProofReplacementDeletesOldAfterCommitAndReusesIdenticalBytes(t *testing.T) {
	h, s := proofWorkflowFixture(t)
	first, err := replaceFixtureProof(t, h, s, "first")
	if err != nil {
		t.Fatal(err)
	}
	if s.puts != 1 || len(s.objects) != 1 {
		t.Fatalf("first upload puts=%d objects=%d", s.puts, len(s.objects))
	}
	duplicate, err := replaceFixtureProof(t, h, s, "first")
	if err != nil {
		t.Fatal(err)
	}
	if duplicate.Key != first.Key || !duplicate.Reused || s.puts != 1 {
		t.Fatalf("identical retry stored another object: %+v puts=%d", duplicate, s.puts)
	}
	s.order.UpdatedAt = time.Now().Add(-11 * time.Second)
	s.requireCommittedDelete = first.Key
	second, err := replaceFixtureProof(t, h, s, "second")
	if err != nil {
		t.Fatal(err)
	}
	if second.Key == first.Key || !second.Replaced || len(s.objects) != 1 || len(s.deletes) != 1 || s.deletes[0] != first.Key {
		t.Fatalf("replacement not cleaned: %+v objects=%v deletes=%v", second, s.objects, s.deletes)
	}
	if s.registry[first.Key].Status != models.MediaStatusDeleted {
		t.Fatal("successful deletion not retired from durable queue")
	}
}

func TestProofReplacementCooldownAndConcurrentRetryNeverAddObjects(t *testing.T) {
	h, s := proofWorkflowFixture(t)
	var wg sync.WaitGroup
	errs := make(chan error, 2)
	for i := 0; i < 2; i++ {
		wg.Add(1)
		go func() { defer wg.Done(); _, err := replaceFixtureProof(t, h, s, "same"); errs <- err }()
	}
	wg.Wait()
	close(errs)
	for err := range errs {
		if err != nil {
			t.Fatal(err)
		}
	}
	if s.puts != 1 || len(s.objects) != 1 || len(s.registry) != 1 {
		t.Fatalf("concurrent duplicate stored extras: puts=%d objects=%d registry=%d", s.puts, len(s.objects), len(s.registry))
	}
	_, err := replaceFixtureProof(t, h, s, "different")
	var cooldown *proofCooldownError
	if !errors.As(err, &cooldown) || cooldown.RetryAfter < 1 || cooldown.RetryAfter > 10 {
		t.Fatalf("missing bounded cooldown: %v", err)
	}
	if s.puts != 1 {
		t.Fatal("cooldown wrote an object")
	}
}

func TestProofIdenticalCooldownAndProcessedRetriesDoNotStageRegistryRows(t *testing.T) {
	h, s := proofWorkflowFixture(t)
	first, err := replaceFixtureProof(t, h, s, "same")
	if err != nil {
		t.Fatal(err)
	}
	for i := 0; i < 8; i++ {
		duplicate, err := replaceFixtureProof(t, h, s, "same")
		if err != nil || !duplicate.Reused || duplicate.Key != first.Key {
			t.Fatalf("identical retry changed proof: result=%+v error=%v", duplicate, err)
		}
		_, err = replaceFixtureProof(t, h, s, "different")
		var cooldown *proofCooldownError
		if !errors.As(err, &cooldown) {
			t.Fatalf("expected cooldown, got %v", err)
		}
	}
	s.order.Status = "approved"
	if _, err := replaceFixtureProof(t, h, s, "processed"); err == nil {
		t.Fatal("processed order accepted another proof")
	}
	if s.newStages != 1 || len(s.registry) != 1 || s.puts != 1 {
		t.Fatalf("retries grew proof storage: staging inserts=%d registry rows=%d object puts=%d", s.newStages, len(s.registry), s.puts)
	}
}

func TestProofStateChangesAfterPreflightDiscardOnlyUnwrittenStage(t *testing.T) {
	for _, kind := range []string{"same proof attached", "different proof cooldown", "order processed"} {
		t.Run(kind, func(t *testing.T) {
			h, s := proofWorkflowFixture(t)
			first, err := replaceFixtureProof(t, h, s, "first")
			if err != nil {
				t.Fatal(err)
			}
			// Preflight sees an order without a proof; a concurrent writer attaches
			// the existing object immediately after the new durable stage commits.
			s.order.PaymentURL = nil
			if err := h.db.Callback().Create().After("test:proof_stage").Register("test:proof_race", func(tx *gorm.DB) {
				s.mu.Lock()
				defer s.mu.Unlock()
				s.order.PaymentURL = &first.URL
				s.order.UpdatedAt = time.Now().UTC()
				if kind == "order processed" {
					s.order.Status = "approved"
				}
			}); err != nil {
				t.Fatal(err)
			}
			data := "first"
			if kind == "different proof cooldown" {
				data = "second"
			}
			result, err := replaceFixtureProof(t, h, s, data)
			if kind == "same proof attached" {
				if err != nil || !result.Reused || result.Key != first.Key {
					t.Fatalf("raced duplicate not reused: %+v %v", result, err)
				}
			} else if err == nil {
				t.Fatal("raced invalid upload was accepted")
			}
			if s.newStages != 2 || len(s.registry) != 1 || s.puts != 1 || len(s.objects) != 1 {
				t.Fatalf("raced preflight leaked a stage or touched objects: stages=%d registry=%d puts=%d objects=%d", s.newStages, len(s.registry), s.puts, len(s.objects))
			}
			if s.registry[first.Key].Status != models.MediaStatusActive {
				t.Fatal("discard removed the live proof registry entry")
			}
		})
	}
}

func TestProofReplacementFailureCleansOrphanAndDurablyRetriesDelete(t *testing.T) {
	h, s := proofWorkflowFixture(t)
	first, err := replaceFixtureProof(t, h, s, "first")
	if err != nil {
		t.Fatal(err)
	}
	s.order.UpdatedAt = time.Now().Add(-11 * time.Second)
	s.failAttach = true
	_, err = replaceFixtureProof(t, h, s, "failed")
	if err == nil {
		t.Fatal("attach error was hidden")
	}
	if *s.order.PaymentURL != first.URL || len(s.objects) != 1 {
		t.Fatalf("failed replacement damaged old proof: url=%v objects=%v", s.order.PaymentURL, s.objects)
	}
	s.failAttach = false
	s.failDelete = true
	second, err := replaceFixtureProof(t, h, s, "second")
	if err != nil {
		t.Fatal(err)
	}
	if *s.order.PaymentURL != second.URL || s.registry[first.Key].Status != models.MediaStatusPendingGC {
		t.Fatal("delete failure lost committed proof or durable retry")
	}
	s.failDelete = false
	h.cleanupQueuedProof(context.Background(), first.Key)
	if _, exists := s.objects[first.Key]; exists || s.registry[first.Key].Status != models.MediaStatusDeleted {
		t.Fatal("durable cleanup retry did not retire old object")
	}
}

func TestProofReplacementRetainsOtherOrderEvidence(t *testing.T) {
	h, s := proofWorkflowFixture(t)
	first, err := replaceFixtureProof(t, h, s, "first")
	if err != nil {
		t.Fatal(err)
	}
	s.order.UpdatedAt = time.Now().Add(-11 * time.Second)
	s.otherReference = true
	_, err = replaceFixtureProof(t, h, s, "second")
	if err != nil {
		t.Fatal(err)
	}
	if _, exists := s.objects[first.Key]; !exists || len(s.deletes) > 0 {
		t.Fatal("replacement deleted another order's evidence")
	}
}

func TestProofReplacementHandlesPutAndCommitFailuresWithoutDeletingLiveProof(t *testing.T) {
	for _, kind := range []string{"put acknowledged as failed", "commit rolled back", "commit outcome ambiguous"} {
		t.Run(kind, func(t *testing.T) {
			h, s := proofWorkflowFixture(t)
			first, err := replaceFixtureProof(t, h, s, "first")
			if err != nil {
				t.Fatal(err)
			}
			s.order.UpdatedAt = time.Now().Add(-11 * time.Second)
			s.failPut = kind == "put acknowledged as failed"
			s.failCommit = kind != "put acknowledged as failed"
			s.commitAppliedOnError = kind == "commit outcome ambiguous"
			_, err = replaceFixtureProof(t, h, s, "second")
			if err == nil {
				t.Fatal("injected failure was hidden")
			}
			if s.commitAppliedOnError {
				if s.order.PaymentURL == nil || *s.order.PaymentURL == first.URL || len(s.objects) != 2 {
					t.Fatalf("ambiguous committed proof was deleted: pointer=%v objects=%v", s.order.PaymentURL, s.objects)
				}
				if s.registry[first.Key].Status != models.MediaStatusPendingGC {
					t.Fatal("committed old proof lost durable cleanup intent")
				}
			} else if s.order.PaymentURL == nil || *s.order.PaymentURL != first.URL || len(s.objects) != 1 {
				t.Fatalf("failed replacement damaged current proof or leaked new object: pointer=%v objects=%v", s.order.PaymentURL, s.objects)
			}
		})
	}
}
