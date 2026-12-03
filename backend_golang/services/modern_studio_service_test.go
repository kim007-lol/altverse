package services

import (
	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/pkg/media"
	"aureader/backend/pkg/modernau"
	"aureader/backend/repositories"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"strings"
	"testing"
)

type studioStore struct {
	docs   map[string]string
	fail   bool
	writes int
}

func (s *studioStore) StoreAuDocument(_ context.Context, _, _, raw string, _ media.Policy) (string, string, error) {
	if s.fail {
		return "", "", errors.New("storage unavailable")
	}
	s.writes++
	ref := fmt.Sprintf("r2://au-modern/studio/test-%d.json", s.writes)
	s.docs[ref] = raw
	return ref, "", nil
}
func (s *studioStore) ResolveAuDocument(_ context.Context, ref string) (string, error) {
	if s.fail {
		return "", errors.New("storage unavailable")
	}
	raw, ok := s.docs[ref]
	if !ok {
		return "", errors.New("missing object")
	}
	return raw, nil
}

type studioRepo struct {
	*epFakeEpisodeRepo
	fail bool
	race bool
}

func (r *studioRepo) SaveModernDraft(id, series, author uint64, revision int64, ref string, baseline *string) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	if r.fail {
		return errors.New("database unavailable")
	}
	ep := r.eps[id]
	if r.race || ep.ModernRevision != revision {
		return repositories.ErrModernRevisionConflict
	}
	ep.ModernDraft = &ref
	ep.ModernRevision++
	if ep.ModernPublished == nil && baseline != nil {
		ep.ModernPublished = baseline
	}
	return nil
}
func (r *studioRepo) PublishModernDraft(id, series, author uint64, revision int64) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	if r.fail {
		return errors.New("database unavailable")
	}
	ep := r.eps[id]
	if r.race || ep.ModernRevision != revision {
		return repositories.ErrModernRevisionConflict
	}
	ep.ModernPublished = ep.ModernDraft
	ep.ModernPublishedRevision = revision
	ep.Status = "published"
	return nil
}
func studioFixture() (*episodeService, *studioRepo, *studioStore) {
	phone := `{"phone_owner":"Original","story_clock":"00:00","passcode":"1234","app_status":{"notes":"hidden"}}`
	script := `{"checkpoints":[{"id":1,"scenes":[{"type":"chat","text":"Published A"}]}]}`
	repo := &studioRepo{epFakeEpisodeRepo: &epFakeEpisodeRepo{eps: map[uint64]*models.Episode{12: {ID: 12, SeriesID: 5, Status: "published", AuScript: &script}, 13: {ID: 13, SeriesID: 5, Status: "published", AuScript: &script}}}}
	series := &epFakeSeriesRepo{series: &models.Series{ID: 5, AuthorID: 42, AuType: "modern", Status: "published", PhoneConfig: &phone}}
	svc := NewEpisodeService(repo, series, nil, nil).(*episodeService)
	store := &studioStore{docs: map[string]string{}}
	svc.modernStorage = store
	return svc, repo, store
}

const studioNewDoc = `{"format_version":2,"extension":{"preserve":true},"phone":{"format_version":2,"device":{"owner":"Changed","start_minute":0,"passcode":"9876","allow_reader_name":false},"app_status":{"notes":"hidden","instagram":"locked"},"apps":{"mail":{"messages":[{"id":"mail1","subject":"Hi"}]},"voice":{"memos":[{"id":"v","transcript":"remember"}]},"future":{"arbitrary":{"values":[1,2,3]}}}},"script":{"format_version":2,"flow":{"start":"a","scenes":[{"id":"a","type":"choice","messages":[{"sender":"me","text":"Hello","delay_ms":500,"future":7}],"choices":[{"text":"Finish","to":"happy","point":2,"responses":[{"sender":"them","text":"Bye","delay_ms":300}]}]}],"endings":{"happy":{"title":"Done","lines":[{"text":"Final"}],"presentation":"notes","target":"n1"}}}}}`

func TestModernStudioSavePublishIsolationAndLosslessRoundTrip(t *testing.T) {
	svc, repo, _ := studioFixture()
	initial, err := svc.GetModernStudio(12, 42)
	if err != nil || initial.Revision != 0 {
		t.Fatalf("legacy get: %v %v", initial, err)
	}
	saved, err := svc.SaveModernStudio(12, 42, json.RawMessage(studioNewDoc), 0)
	if err != nil {
		t.Fatal(err)
	}
	if saved.Revision != 1 || saved.PublishedRevision != 0 {
		t.Fatalf("wrong revisions: %+v", saved)
	}
	reopened, err := svc.GetModernStudio(12, 42)
	if err != nil {
		t.Fatal(err)
	}
	var want, got any
	_ = json.Unmarshal([]byte(studioNewDoc), &want)
	raw, _ := json.Marshal(reopened.Document)
	_ = json.Unmarshal(raw, &got)
	wantJSON, _ := json.Marshal(want)
	gotJSON, _ := json.Marshal(got)
	if string(wantJSON) != string(gotJSON) {
		t.Fatalf("lossy roundtrip: %s != %s", wantJSON, gotJSON)
	}
	ep, _ := repo.FindByID(12)
	published, err := svc.PublishedModern(ep)
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(string(published["script"]), "Published A") {
		t.Fatal("draft leaked into published content")
	}
	untouched, _ := svc.GetModernStudio(13, 42)
	if strings.Contains(string(untouched.Document["phone"]), "Changed") {
		t.Fatal("episode isolation violated")
	}
	if err = svc.Publish(12, 42); err != nil {
		t.Fatal(err)
	}
	ep, _ = repo.FindByID(12)
	published, _ = svc.PublishedModern(ep)
	if ep.ModernPublishedRevision != 1 || !strings.Contains(string(published["phone"]), "Changed") {
		t.Fatal("publish did not atomically advance snapshot")
	}
	valid, err := svc.VerifyEpisodePasscode(5, 12, "9876")
	if err != nil || !valid {
		t.Fatalf("episode PIN not used: %v %v", valid, err)
	}
	safe := modernau.ReaderDocument(published, 1)
	safeJSON, _ := json.Marshal(safe)
	if strings.Contains(string(safeJSON), "9876") || strings.Contains(string(safeJSON), `"passcode":`) {
		t.Fatal("reader leaked passcode")
	}
}
func TestModernStudioFailuresNeverAdvancePointers(t *testing.T) {
	for _, kind := range []string{"ownership", "stale", "storage", "database", "race"} {
		t.Run(kind, func(t *testing.T) {
			svc, repo, store := studioFixture()
			author := uint64(42)
			revision := int64(0)
			want := 500
			switch kind {
			case "ownership":
				author = 99
				want = 403
			case "stale":
				revision = 2
				want = 409
			case "storage":
				store.fail = true
				want = 503
			case "database":
				repo.fail = true
			case "race":
				repo.race = true
				want = 409
			}
			_, err := svc.SaveModernStudio(12, author, json.RawMessage(studioNewDoc), revision)
			var app *errorhandler.AppError
			if !errors.As(err, &app) || app.Code != want {
				t.Fatalf("want%d got%v", want, err)
			}
			ep, _ := repo.FindByID(12)
			if ep.ModernRevision != 0 || ep.ModernDraft != nil || ep.ModernPublished != nil {
				t.Fatal("failed save changed pointers")
			}
			if (kind == "ownership" || kind == "stale") && store.writes != 0 {
				t.Fatal("unauthorized/stale save wrote objects")
			}
		})
	}
}
func TestModernPublishFailureKeepsSnapshotAndLegacyPatchCannotBypass(t *testing.T) {
	svc, repo, _ := studioFixture()
	if _, err := svc.SaveModernStudio(12, 42, json.RawMessage(studioNewDoc), 0); err != nil {
		t.Fatal(err)
	}
	before, _ := repo.FindByID(12)
	repo.fail = true
	if err := svc.Publish(12, 42); err == nil {
		t.Fatal("publish failure hidden")
	}
	after, _ := repo.FindByID(12)
	if *before.ModernPublished != *after.ModernPublished || after.ModernPublishedRevision != 0 {
		t.Fatal("failed publish changed snapshot")
	}
	raw := "{}"
	if _, err := svc.Update(12, 42, UpdateEpisodeInput{AuScript: &raw}); err == nil {
		t.Fatal("legacy patch bypassed revision/snapshot")
	}
}

func TestExactPublishRevisionDoesNotReplaceReadersSnapshotWithNewerDraft(t *testing.T) {
	svc, repo, _ := studioFixture()
	if _, err := svc.SaveModernStudio(12, 42, json.RawMessage(studioNewDoc), 0); err != nil {
		t.Fatal(err)
	}
	if err := svc.PublishRevision(12, 42, 1); err != nil {
		t.Fatal(err)
	}
	before, _ := repo.FindByID(12)
	newer := strings.ReplaceAll(studioNewDoc, "Changed", "New owner")
	if _, err := svc.SaveModernStudio(12, 42, json.RawMessage(newer), 1); err != nil {
		t.Fatal(err)
	}
	if err := svc.PublishRevision(12, 42, 1); !errors.Is(err, errorhandler.ErrConflict) {
		t.Fatalf("stale confirmed revision must conflict: %v", err)
	}
	after, _ := repo.FindByID(12)
	if after.ModernPublishedRevision != 1 || *before.ModernPublished != *after.ModernPublished {
		t.Fatal("stale publish changed the current reader snapshot")
	}
	repo.race = true
	if err := svc.PublishRevision(12, 42, 2); !errors.Is(err, errorhandler.ErrConflict) {
		t.Fatalf("edit racing publication must conflict inside repository: %v", err)
	}
	repo.race = false
	if err := svc.PublishRevision(12, 42, 2); err != nil {
		t.Fatal(err)
	}
	after, _ = repo.FindByID(12)
	if after.ModernPublishedRevision != 2 || *after.ModernPublished != *after.ModernDraft {
		t.Fatal("publication must expose the exact confirmed revision")
	}
}
func TestModernStudioEnforcesExistingFreeQuota(t *testing.T) {
	svc, _, store := studioFixture()
	var doc map[string]any
	_ = json.Unmarshal([]byte(studioNewDoc), &doc)
	phone := doc["phone"].(map[string]any)
	phone["device"].(map[string]any)["secondary_chat_app"] = "line"
	raw, _ := json.Marshal(doc)
	_, err := svc.SaveModernStudio(12, 42, raw, 0)
	var app *errorhandler.AppError
	if !errors.As(err, &app) || app.Code != 403 {
		t.Fatalf("free quota bypassed: %v", err)
	}
	if store.writes != 0 {
		t.Fatal("quota failure wrote object")
	}
}

func TestSharedModernFixtureSaveReadAndPINContract(t *testing.T) {
	raw, err := os.ReadFile("../../contracts/modern-studio-fixture.json")
	if err != nil {
		t.Fatal(err)
	}
	svc, repo, _ := studioFixture()
	saved, err := svc.SaveModernStudio(12, 42, raw, 0)
	if err != nil {
		t.Fatal(err)
	}
	if saved.Revision != 1 {
		t.Fatal("save revision")
	}
	if err := svc.Publish(12, 42); err != nil {
		t.Fatal(err)
	}
	ep, _ := repo.FindByID(12)
	published, err := svc.PublishedModern(ep)
	if err != nil {
		t.Fatal(err)
	}
	safe := modernau.ReaderDocument(published, ep.ModernPublishedRevision)
	encoded, _ := json.Marshal(safe)
	if strings.Contains(string(encoded), "1700") {
		t.Fatal("fixture PIN leaked")
	}
	for _, field := range []string{"future_app", "future_script", "delay_ms", "media_url", "responses", "presentation", "transcript"} {
		if !strings.Contains(string(encoded), field) {
			t.Fatalf("lost fixture field %s", field)
		}
	}
	reopened, err := svc.GetModernStudio(12, 42)
	if err != nil {
		t.Fatal(err)
	}
	projected, err := modernau.ProjectToV1View(string(published["phone"]), modernau.KindPhone)
	if err != nil {
		t.Fatal(err)
	}
	fixturePhone, _ := json.Marshal(safe["phone"])
	for stage, raw := range map[string][]byte{
		"reopened draft":   reopened.Document["phone"],
		"canonical reader": fixturePhone,
		"legacy reader":    []byte(projected),
	} {
		var view struct {
			AppStatus map[string]string `json:"app_status"`
		}
		if err := json.Unmarshal(raw, &view); err != nil {
			t.Fatalf("%s: %v", stage, err)
		}
		for app, want := range map[string]string{"notes": "active", "instagram": "hidden", "mail": "locked"} {
			if got := view.AppStatus[app]; got != want {
				t.Errorf("%s: %s status = %q, want %q", stage, app, got, want)
			}
		}
	}
	var original any
	_ = json.Unmarshal(raw, &original)
	stored, _ := json.Marshal(saved.Document)
	var roundtrip any
	_ = json.Unmarshal(stored, &roundtrip)
	a, _ := json.Marshal(original)
	b, _ := json.Marshal(roundtrip)
	if string(a) != string(b) {
		t.Fatal("shared fixture is not lossless")
	}
}

func TestIncompleteModernFlowKeepsPreviousReaderSnapshot(t *testing.T) {
	const validScenes = `[{"id":"hello","type":"chat","messages":[{"sender":"them","media_url":"https://example.com/surat.png"}],"next":"call"},{"id":"call","type":"facetime","video_url":"https://example.com/call.mp4","next":"photo"},{"id":"photo","type":"send_photo","photo":"","image_url":"https://example.com/surat.png"}]`
	makeDocument := func(scenes, start string) json.RawMessage {
		return json.RawMessage(fmt.Sprintf(`{"phone":{"format_version":2},"script":{"format_version":2,"flow":{"start":%q,"scenes":%s,"endings":{"ending":{"title":"Tamat"}}}}}`, start, scenes))
	}
	for _, tc := range []struct {
		name   string
		scenes string
		start  string
		want   string
	}{
		{"empty flow", `[]`, "", "minimal satu adegan"},
		{"empty chat", `[{"id":"a","title":"Pembuka","type":"linear","messages":[{"text":"  "}]}]`, "a", "Pembuka masih kosong"},
		{"empty call", `[{"id":"a","title":"Di telepon","type":"incoming_call","text":"  "}]`, "a", "Di telepon belum berisi dialog panggilan"},
		{"empty photo", `[{"id":"a","title":"Surat","type":"image","image_url":"  "}]`, "a", "Surat membutuhkan foto"},
		{"empty reply choices", `[{"id":"a","type":"reply_choices","choices":[]}]`, "a", "minimal satu pilihan"},
		{"blank option text", `[{"id":"a","type":"choice","choices":[{"text":" ","to":"ending"}]}]`, "a", "tidak boleh kosong"},
		{"missing option target", `[{"id":"a","type":"choice","choices":[{"text":"Pergi","to":""}]}]`, "a", "tidak ada"},
		{"ending cannot start flow", `[{"id":"a","type":"chat","text":"Sampai jumpa."}]`, "ending", "Adegan pembuka"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			svc, repo, _ := studioFixture()
			if _, err := svc.SaveModernStudio(12, 42, makeDocument(validScenes, ""), 0); err != nil {
				t.Fatal(err)
			}
			if err := svc.Publish(12, 42); err != nil {
				t.Fatalf("valid media-only scenes did not publish: %v", err)
			}
			before, _ := repo.FindByID(12)
			draft, err := svc.SaveModernStudio(12, 42, makeDocument(tc.scenes, tc.start), 1)
			if err != nil || draft.Revision != 2 {
				t.Fatalf("incomplete draft could not be saved: %v", err)
			}
			var app *errorhandler.AppError
			if err := svc.Publish(12, 42); !errors.As(err, &app) || app.Code != 422 || !strings.Contains(app.Message, tc.want) {
				t.Fatalf("publish: want 422 with %q, got %v", tc.want, err)
			}
			after, _ := repo.FindByID(12)
			if after.ModernPublishedRevision != 1 || *before.ModernPublished != *after.ModernPublished || after.ModernRevision != 2 {
				t.Fatal("failed publication changed reader snapshot or removed the author's draft")
			}
		})
	}
}
func (r *studioRepo) CreateModernClone(ep *models.Episode, author, source uint64, revision int64, free bool) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	if r.fail {
		return errors.New("insert failed")
	}
	if r.eps[source].ModernRevision != revision {
		return repositories.ErrModernRevisionConflict
	}
	if free && len(r.eps) >= 3 {
		return repositories.ErrModernEpisodeQuota
	}
	ep.ID = uint64(len(r.eps) + 20)
	ep.EpisodeNumber = float64(len(r.eps) + 1)
	copy := *ep
	r.eps[ep.ID] = &copy
	return nil
}
func TestModernDuplicateAndContinuationRemainIndependent(t *testing.T) {
	for _, mode := range []string{"duplicate", "continuation"} {
		t.Run(mode, func(t *testing.T) {
			svc, repo, _ := studioFixture()
			if _, err := svc.SaveModernStudio(12, 42, json.RawMessage(studioNewDoc), 0); err != nil {
				t.Fatal(err)
			}
			clone, err := svc.DuplicateModernStudio(12, 42, mode, "")
			if err != nil {
				t.Fatal(err)
			}
			if clone.EpisodeID == 12 || clone.Studio.Revision != 1 || clone.Studio.PublishedRevision != 0 {
				t.Fatal("clone identity/revision")
			}
			ep, _ := repo.FindByID(clone.EpisodeID)
			if ep.Status != "draft" || ep.ModernPublished != nil {
				t.Fatal("clone auto published")
			}
			if !strings.Contains(string(clone.Studio.Document["phone"]), "Changed") {
				t.Fatal("phone not inherited")
			}
			if mode == "continuation" && (!strings.Contains(string(clone.Studio.Document["script"]), "opening") || strings.Contains(string(clone.Studio.Document["script"]), "Finish")) {
				t.Fatal("continuation did not reset script")
			}
			if mode == "duplicate" && !strings.Contains(string(clone.Studio.Document["script"]), "Finish") {
				t.Fatal("duplicate lost graph")
			}
			if _, err := svc.DuplicateModernStudio(12, 42, mode, ""); err == nil {
				t.Fatal("free episode quota bypassed")
			}
		})
	}
}

func TestIncompleteModernDraftSavesButPublishReportsActionableError(t *testing.T) {
	svc, repo, _ := studioFixture()
	raw := json.RawMessage(`{"format_version":2,"phone":{"format_version":2,"device":{"passcode":"12"}},"script":{"format_version":2,"flow":{"start":"a","scenes":[{"id":"a","type":"choice","choices":[]}]}}}`)
	saved, err := svc.SaveModernStudio(12, 42, raw, 0)
	if err != nil || saved.Revision != 1 {
		t.Fatalf("unfinished draft rejected: %v", err)
	}
	err = svc.Publish(12, 42)
	var app *errorhandler.AppError
	if !errors.As(err, &app) || app.Code != 422 || app.Details == nil || !strings.Contains(app.Message, "belum siap") {
		t.Fatalf("publish needs actionable field error: %#v", err)
	}
	ep, _ := repo.FindByID(12)
	if ep.ModernPublishedRevision != 0 {
		t.Fatal("unfinished draft published")
	}
	raw = json.RawMessage(strings.Replace(string(raw), `"passcode":"12"`, `"passcode":"1234"`, 1))
	if _, err := svc.SaveModernStudio(12, 42, raw, 1); err != nil {
		t.Fatal(err)
	}
	err = svc.Publish(12, 42)
	if !errors.As(err, &app) || app.Code != 422 || !strings.Contains(app.Message, "Alur cerita") {
		t.Fatalf("missing choice should block publish: %v", err)
	}
}
func TestUnsafeMediaCannotHideInIncompleteDraft(t *testing.T) {
	svc, _, store := studioFixture()
	raw := json.RawMessage(`{"phone":{"format_version":2},"script":{"format_version":2,"flow":{"scenes":[{"type":"chat","messages":[{"media_url":"javascript:bad"}]}]}}}`)
	_, err := svc.SaveModernStudio(12, 42, raw, 0)
	var app *errorhandler.AppError
	if !errors.As(err, &app) || app.Code != 422 || store.writes != 0 {
		t.Fatalf("unsafe incomplete draft accepted: %v", err)
	}
}
