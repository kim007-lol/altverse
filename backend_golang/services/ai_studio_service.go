package services

import (
	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/pkg/aiauthor"
	"aureader/backend/pkg/platformsettings"
	"aureader/backend/pkg/r2"
	"aureader/backend/repositories"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"gorm.io/gorm"
	"regexp"
	"strings"
	"time"
	"unicode/utf8"
)

type AIPrivateObjectStore interface {
	Put(context.Context, aiauthor.Scope, []byte) (string, error)
	Get(context.Context, aiauthor.Scope, string) ([]byte, error)
	Delete(context.Context, aiauthor.Scope, string) error
}
type AIStudioService struct {
	repo     *repositories.AIStudioRepository
	provider aiauthor.Provider
	private  AIPrivateObjectStore
	storage  *r2.Client
	episodes EpisodeService
}

func NewAIStudioService(db *gorm.DB, provider aiauthor.Provider, private AIPrivateObjectStore, storage *r2.Client, episodes EpisodeService) *AIStudioService {
	return &AIStudioService{repositories.NewAIStudioRepository(db), provider, private, storage, episodes}
}
func aiError(status int, code, message string) error {
	return &errorhandler.AppError{Code: status, ErrorCode: code, Message: message, Details: map[string]any{"code": code}}
}
func aiConflict() error {
	return aiError(409, "revision_conflict", "Draf atau ingatan sudah berubah. Muat ulang sebelum melanjutkan.")
}
func aiScope(author, series, episode uint64) aiauthor.Scope {
	return aiauthor.Scope{AuthorID: author, SeriesID: series, EpisodeID: episode}
}
func aiClip(s string, n int) string {
	r := []rune(strings.TrimSpace(s))
	if len(r) > n {
		r = r[:n]
	}
	return string(r)
}
func aiDay(now time.Time) time.Time {
	loc := time.FixedZone("WIB", 7*3600)
	t := now.In(loc)
	return time.Date(t.Year(), t.Month(), t.Day(), 0, 0, 0, 0, loc)
}
func aiLimits(s platformsettings.Settings) repositories.AIQuotaLimits {
	return repositories.AIQuotaLimits{
		ChatFree: s.AIFreeDailyChatLimit, ChatPro: s.AIProDailyChatLimit,
		ApplyFree: s.AIFreeDailyApplyLimit, ApplyPro: s.AIProDailyApplyLimit,
		DigestFree: s.AIFreeDailyDigestLimit, DigestPro: s.AIProDailyDigestLimit,
	}
}

var aiRequestID = regexp.MustCompile(`^[A-Za-z0-9:_-]{1,128}$`)

func validateAIStart(in AIStartInput, action string, maxPrompt int) error {
	maxPrompt = aiEffectivePromptChars(maxPrompt)
	if !aiRequestID.MatchString(in.RequestID) || in.ExpectedSessionRevision == nil || in.ExpectedMemoryRevision == nil || *in.ExpectedSessionRevision < 1 || *in.ExpectedMemoryRevision < 1 || len(in.ExpectedCanvasFingerprint) != 64 {
		return aiError(422, "revision_conflict", "Versi studio dan identitas permintaan wajib diisi. Muat ulang studio lalu coba lagi.")
	}
	if len(in.AttachmentIDs) > 5 {
		return aiError(422, "invalid_output", "Pilih maksimal 5 screenshot per permintaan.")
	}
	if utf8.RuneCountInString(in.Message) > maxPrompt || utf8.RuneCountInString(in.Instruction) > maxPrompt {
		return aiError(422, "invalid_output", fmt.Sprintf("Instruksi maksimal %d karakter. Ringkas instruksi lalu coba lagi.", maxPrompt))
	}
	if action == "chat" && strings.TrimSpace(in.Message) == "" {
		return aiError(422, "invalid_output", "Tulis pesan atau ide yang ingin dibahas.")
	}
	if action == "inline" && (strings.TrimSpace(in.TargetID) == "" || strings.TrimSpace(in.Instruction) == "") {
		return aiError(422, "invalid_output", "Pilih panel atau adegan lalu tulis bantuan yang diinginkan.")
	}
	if action == "generate" && in.InsertMode != "append" && in.InsertMode != "replace_empty" {
		return aiError(422, "invalid_output", "Pilih Tambahkan ke Bawah atau Isi Kanvas Kosong.")
	}
	return nil
}
func validateAIBlueprint(b *AIBlueprint) error {
	if b == nil || len(b.Beats) > 12 || utf8.RuneCountInString(b.Title) > 120 || utf8.RuneCountInString(b.Summary) > 1600 {
		return aiError(422, "invalid_output", "Blueprint maksimal 12 bagian dengan judul dan ringkasan singkat.")
	}
	if b.Approved && len(b.Beats) == 0 {
		return aiError(422, "invalid_output", "Tambahkan minimal satu bagian sebelum menyetujui blueprint.")
	}
	seen := map[string]bool{}
	for _, beat := range b.Beats {
		if !aiRequestID.MatchString(beat.ID) || seen[beat.ID] || strings.TrimSpace(beat.Title) == "" || utf8.RuneCountInString(beat.Title) > 120 || utf8.RuneCountInString(beat.Description) > 1600 || len(beat.CharacterKeys) > 40 {
			return aiError(422, "invalid_output", "Setiap bagian memerlukan ID unik, judul, dan deskripsi maksimal 1.600 karakter.")
		}
		seen[beat.ID] = true
	}
	return nil
}
func aiBlankBible() map[string]string {
	return map[string]string{"premise": "", "tone": "", "world_rules": "", "pinned_notes": "", "character_notes": "", "open_threads": ""}
}

func aiSourceFingerprint(snap *repositories.AICanvasSnapshot, ex aiauthor.Extraction) string {
	hash, _ := aiauthor.Fingerprint(struct{ Database, Content, Extractor string }{snap.Fingerprint(), ex.SourceHash, aiauthor.ExtractorVersion})
	return hash
}
func validateAIBible(input map[string]string) (map[string]string, error) {
	out := aiBlankBible()
	total := 0
	for key, value := range input {
		if _, ok := out[key]; !ok {
			return nil, aiError(422, "invalid_output", "Bagian ingatan tidak dikenal.")
		}
		if utf8.RuneCountInString(value) > 4000 {
			return nil, aiError(422, "context_too_large", "Setiap bagian ingatan maksimal 4.000 karakter.")
		}
		out[key] = strings.TrimSpace(value)
		total += utf8.RuneCountInString(value)
	}
	if total > 12000 {
		return nil, aiError(422, "context_too_large", "Ingatan series maksimal 12.000 karakter. Ringkas catatan tanpa menghapus fakta penting.")
	}
	return out, nil
}
func (s *AIStudioService) availability(ctx context.Context) aiauthor.ProviderAvailability {
	if s.provider == nil || s.private == nil || s.storage == nil {
		return aiauthor.ProviderAvailability{State: "unconfigured"}
	}
	if provider, ok := s.provider.(interface {
		Availability(context.Context) (aiauthor.ProviderAvailability, error)
	}); ok {
		view, err := provider.Availability(ctx)
		if err != nil {
			view.Available, view.State = false, "unavailable"
		}
		return view
	}
	ready := s.provider.Ready()
	state := "unconfigured"
	if ready {
		state = "ready"
	}
	return aiauthor.ProviderAvailability{Configured: ready, Available: ready, State: state}
}
func aiAvailabilityReason(view aiauthor.ProviderAvailability) string {
	if view.State == "unconfigured" {
		return "Layanan AI belum diaktifkan. Ingatan seri dan ringkasan manual tetap tersedia."
	}
	if !view.Available {
		return "Layanan AI sedang sibuk atau menunggu batas pemakaian pulih. Coba lagi nanti; draf tetap aman."
	}
	return ""
}
func (s *AIStudioService) getJSON(ctx context.Context, scope aiauthor.Scope, ref string, out any) error {
	if ref == "" {
		return nil
	}
	if s.private == nil {
		return aiError(503, "provider_unconfigured", "Penyimpanan pribadi belum tersedia. Coba lagi nanti.")
	}
	data, err := s.private.Get(ctx, scope, ref)
	if err != nil || json.Unmarshal(data, out) != nil {
		return aiError(503, "invalid_output", "Data AI belum dapat dimuat. Draf kamu tetap aman.")
	}
	return nil
}
func (s *AIStudioService) putJSON(ctx context.Context, scope aiauthor.Scope, value any) (string, error) {
	if s.private == nil {
		return "", aiError(503, "provider_unconfigured", "Penyimpanan pribadi belum tersedia. Coba lagi nanti.")
	}
	raw, err := json.Marshal(value)
	if err != nil {
		return "", err
	}
	ref, err := s.putTrackedPrivate(ctx, scope, raw)
	if err != nil {
		if ref != "" {
			_ = s.private.Delete(context.Background(), scope, ref)
		}
		return "", aiError(503, "invalid_output", "Perubahan belum berhasil disimpan. Coba lagi nanti.")
	}
	return ref, nil
}
func (s *AIStudioService) owned(ctx context.Context, author, episode uint64) (*repositories.AICanvasSnapshot, error) {
	snap, err := s.repo.Canvas(ctx, author, episode)
	if err != nil {
		if errors.Is(err, gorm.ErrRecordNotFound) {
			return nil, errorhandler.NewNotFound("Episode tidak ditemukan atau bukan milikmu.")
		}
		return nil, err
	}
	return snap, nil
}
func (s *AIStudioService) native(ctx context.Context, snap *repositories.AICanvasSnapshot) (aiauthor.Extraction, json.RawMessage, error) {
	if snap.Episode.IsExternalLink() {
		return aiauthor.Extraction{Quality: "sparse", Empty: false, Anchors: []aiauthor.Anchor{}, Branches: []aiauthor.Branch{}}, nil, nil
	}
	if snap.Series.AuType == "classic" {
		panels := make([]aiauthor.ClassicPanel, 0, len(snap.Panels))
		cast := make([]aiauthor.Character, 0, len(snap.Cast))
		pages := make([]aiauthor.Page, 0, len(snap.Pages))
		for _, p := range snap.Panels {
			key := ""
			if p.RenderR2Key != nil {
				key = *p.RenderR2Key
			}
			panels = append(panels, aiauthor.ClassicPanel{ID: p.ID, Position: p.Position, SourceKind: p.SourceKind, Skin: p.Skin, Doc: p.DocJSON, ImageKey: key})
		}
		for _, c := range snap.Cast {
			handle := ""
			if c.Handle != nil {
				handle = *c.Handle
			}
			cast = append(cast, aiauthor.Character{Key: c.CharKey, Name: c.DisplayName, Handle: handle})
		}
		for _, p := range snap.Pages {
			pages = append(pages, aiauthor.Page{ID: p.ID, Position: p.PageNumber, ImageKey: p.ImageURL})
		}
		return aiauthor.ExtractClassic(panels, cast, pages), nil, nil
	}
	var raw string
	ref := snap.Episode.ModernDraft
	if ref == nil {
		ref = snap.Episode.ModernPublished
	}
	if ref != nil && s.storage != nil {
		var err error
		raw, err = s.storage.ResolveAuDocument(ctx, *ref)
		if err != nil {
			return aiauthor.Extraction{}, nil, aiError(503, "source_changed", "Dokumen studio belum dapat dimuat. Coba lagi nanti.")
		}
	}
	if raw == "" {
		svc, ok := s.episodes.(ModernStudioService)
		if !ok {
			return aiauthor.Extraction{}, nil, aiError(503, "source_changed", "Dokumen studio belum tersedia.")
		}
		view, err := svc.GetModernStudio(snap.Episode.ID, snap.Series.AuthorID)
		if err != nil {
			return aiauthor.Extraction{}, nil, err
		}
		b, _ := json.Marshal(view.Document)
		raw = string(b)
	}
	ex, err := aiauthor.ExtractModern(json.RawMessage(raw))
	return ex, json.RawMessage(raw), err
}
func (s *AIStudioService) session(ctx context.Context, author, series, episode uint64) (*models.AISeriesMemory, *models.AIEpisodeSession, *aiSessionPayload, map[string]string, error) {
	m, row, err := s.repo.Rows(ctx, author, series, episode)
	if err != nil {
		return nil, nil, nil, nil, err
	}
	payload := &aiSessionPayload{Messages: []AIMessage{}}
	if err := s.getJSON(ctx, aiScope(author, series, episode), row.PayloadRef, payload); err != nil {
		return nil, nil, nil, nil, err
	}
	if payload.Messages == nil {
		payload.Messages = []AIMessage{}
	}
	bible := aiBlankBible()
	if err := s.getJSON(ctx, aiScope(author, series, 0), m.PayloadRef, &bible); err != nil {
		return nil, nil, nil, nil, err
	}
	return m, row, payload, bible, nil
}
func aiPublicSession(row *models.AIEpisodeSession, payload *aiSessionPayload, active *models.AIJob) map[string]any {
	var last any
	if row.LastApplyID != "" {
		last = map[string]any{"id": row.LastApplyID, "can_undo": false}
	}
	return map[string]any{"revision": row.Revision, "stage": row.Stage, "messages": payload.Messages, "blueprint": payload.Blueprint, "proposal": payload.Proposal, "last_apply": last, "active_job": aiPublicJob(active, nil)}
}
func aiPublicJob(job *models.AIJob, result any) any {
	if job == nil {
		return nil
	}
	return map[string]any{"id": job.ID, "action": job.Action, "status": job.Status, "error_code": job.ErrorCode, "message": job.Message, "result": result}
}
func (s *AIStudioService) State(ctx context.Context, author, episode uint64) (map[string]any, error) {
	snap, err := s.owned(ctx, author, episode)
	if err != nil {
		return nil, err
	}
	m, row, payload, bible, err := s.session(ctx, author, snap.Series.ID, episode)
	if err != nil {
		return nil, err
	}
	ex, current, err := s.native(ctx, snap)
	if err != nil {
		return nil, err
	}
	previous, err := s.earlierObservations(ctx, author, snap.Series.ID, snap.Episode.EpisodeNumber)
	if err != nil {
		return nil, err
	}
	stored, err := s.repo.MemoryRows(ctx, author, snap.Series.ID)
	if err != nil {
		return nil, err
	}
	byID := map[uint64]models.AIEpisodeMemory{}
	for _, v := range stored {
		byID[v.EpisodeID] = v
	}
	entries := make([]map[string]any, 0, len(previous))
	missing := make([]map[string]any, 0)
	warnings := []string{}
	var currentRecap *models.AIEpisodeMemory
	if rec, exists := byID[episode]; exists {
		currentRecap = &rec
	}
	currentSource := aiCurrentContext(snap, ex, currentRecap)
	if currentSource["needs_recap"] == true {
		missing = append(missing, map[string]any{"episode_id": episode, "episode_number": snap.Episode.EpisodeNumber, "title": snap.Episode.Title, "source_hash": currentSource["source_hash"], "source_kind": currentSource["source_kind"], "reason": currentSource["reason"]})
	}
	if reason, _ := currentSource["reason"].(string); reason != "" {
		warnings = append(warnings, reason)
	}
	var prevID uint64
	var prevSummary, prevTail, prevHash string
	branches := []aiauthor.Branch{}
	for _, observed := range previous {
		ep, old, e := observed.Episode, observed.Snapshot, observed.Extraction
		hash := aiSourceFingerprint(old, e)
		kind := "studio_native"
		if ep.IsExternalLink() {
			kind = "external_link_digest"
		} else if len(e.ImageKeys) > 0 {
			kind = "classic_image_vision"
		}
		rec, exists := byID[ep.ID]
		stale := exists && rec.SourceHash != hash
		summary, tail, quality, confirmed := e.Summary, e.TailText, e.Quality, e.Quality == "native"
		if exists && !stale && rec.Confirmed {
			summary, tail, quality, confirmed = rec.Summary, rec.TailText, rec.Quality, true
		}
		if e.Quality == "native" && (!exists || stale) {
			stale = false
		}
		entry := map[string]any{"episode_id": ep.ID, "episode_number": ep.EpisodeNumber, "title": ep.Title, "source_kind": kind, "source_hash": hash, "summary": summary, "tail_text": tail, "quality": quality, "confirmed": confirmed, "stale": stale}
		entries = append(entries, entry)
		if !confirmed {
			missing = append(missing, map[string]any{"episode_id": ep.ID, "episode_number": ep.EpisodeNumber, "title": ep.Title, "source_hash": hash, "source_kind": kind, "reason": "Konteks gambar atau tautan perlu dikonfirmasi author."})
		}
		prevID, prevHash = ep.ID, hash
		prevSummary, prevTail = "", ""
		branches = []aiauthor.Branch{}
		if confirmed && !stale {
			prevSummary, prevTail = summary, tail
			branches = e.Branches
		}
	}
	if len(previous) >= 500 {
		warnings = append(warnings, "Timeline terlalu panjang. Pilih ringkasan terkurasi sebelum melanjutkan.")
	}
	greeting := "Mulai dengan ide, tokoh, atau konflik yang ingin kamu ceritakan."
	if prevID > 0 {
		if prevTail != "" {
			greeting = "Episode sebelumnya berhenti saat: " + aiClip(prevTail, 320)
		} else {
			greeting = "Bantu lengkapi ringkasan episode sebelumnya agar kelanjutannya tetap nyambung."
		}
	}
	settings := platformsettings.Current()
	used, err := s.repo.Quota(ctx, author, aiDay(time.Now()))
	if err != nil {
		return nil, err
	}
	quota := map[string]any{"reset_at": aiDay(time.Now()).AddDate(0, 0, 1).Format(time.RFC3339)}
	for _, b := range []string{"chat", "apply", "digest"} {
		limit := aiLimits(settings).Limit(b, snap.Series.Author.IsAuthorPro())
		quota[b] = map[string]any{"limit": limit, "used": used[b], "remaining": max(0, limit-used[b])}
	}
	availability := s.availability(ctx)
	reason := aiAvailabilityReason(availability)
	if !settings.AIStudioEnabled {
		reason = "Bantuan AI sedang dinonaktifkan sementara. Ingatan dan draf tetap tersedia."
	}
	if ex.Anchors == nil {
		ex.Anchors = []aiauthor.Anchor{}
	}
	publicSession := aiPublicSession(row, payload, s.repo.ActiveJob(ctx, author, episode))
	if row.LastApplyID != "" {
		if record, e := s.repo.ApplyRecord(ctx, author, episode, row.LastApplyID); e == nil {
			publicSession["last_apply"] = map[string]any{"id": record.ID, "can_undo": !record.Undone && record.AfterFingerprint == snap.Fingerprint()}
		}
	}
	var envelope map[string]any
	_ = json.Unmarshal(current, &envelope)
	canvasLimits, _ := aiPromptCanvasLimits(snap, envelope, AIStartInput{})
	return map[string]any{
		"series":       map[string]any{"id": snap.Series.ID, "title": snap.Series.Title, "au_type": snap.Series.AuType},
		"episode":      map[string]any{"id": episode, "episode_number": snap.Episode.EpisodeNumber, "title": snap.Episode.Title, "modern_source_type": snap.Episode.ModernSourceType},
		"capabilities": map[string]any{"enabled": settings.AIStudioEnabled, "configured": availability.Configured, "available": availability.Available, "availability": availability.State, "retry_at": availability.RetryAt, "can_generate": availability.Available && settings.AIStudioEnabled && !snap.Episode.IsExternalLink(), "can_digest": availability.Available && settings.AIStudioEnabled, "can_apply": settings.AIStudioEnabled && !snap.Episode.IsExternalLink(), "max_prompt_chars": aiEffectivePromptChars(settings.AIMaxPromptChars), "reason": reason},
		"canvas":       map[string]any{"fingerprint": aiSourceFingerprint(snap, ex), "source_hash": aiSourceFingerprint(snap, ex), "revision": snap.Episode.ModernRevision, "is_empty": ex.Empty, "anchors": ex.Anchors, "character_names": aiCanvasCharacterNames(snap, current), "max_new_units": canvasLimits["max_new_units"]},
		"memory":       map[string]any{"revision": m.Revision, "story_bible": bible, "episodes": entries},
		"session":      publicSession,
		"context":      map[string]any{"greeting": greeting, "previous_episode_id": prevID, "previous_summary": prevSummary, "previous_tail": prevTail, "previous_source_hash": prevHash, "needs_recap": len(missing) > 0, "missing_episodes": missing, "current_source": currentSource, "warnings": warnings, "branches": branches}, "quota": quota,
	}, nil
}
func (s *AIStudioService) SaveBlueprint(ctx context.Context, author, episode uint64, input AIBlueprintInput) (map[string]any, error) {
	if input.ExpectedSessionRevision == nil {
		return nil, aiConflict()
	}
	if err := validateAIBlueprint(&input.Blueprint); err != nil {
		return nil, err
	}
	snap, err := s.owned(ctx, author, episode)
	if err != nil {
		return nil, err
	}
	_, row, payload, _, err := s.session(ctx, author, snap.Series.ID, episode)
	if err != nil {
		return nil, err
	}
	if row.Revision != *input.ExpectedSessionRevision {
		return nil, aiConflict()
	}
	input.Blueprint.Revision = 1
	if payload.Blueprint != nil {
		input.Blueprint.Revision = payload.Blueprint.Revision + 1
	}
	payload.Blueprint = &input.Blueprint
	payload.Proposal = nil
	payload.ProposalCanvas = ""
	payload.ProposalMemory = 0
	row.Stage = "brainstorm"
	if input.Blueprint.Approved {
		row.Stage = "blueprint_ready"
	}
	ref, err := s.putJSON(ctx, aiScope(author, snap.Series.ID, episode), payload)
	if err != nil {
		return nil, err
	}
	row.PayloadRef = ref
	if err := s.repo.SaveSession(ctx, row, *input.ExpectedSessionRevision); err != nil {
		return nil, aiConflict()
	}
	return map[string]any{"session": aiPublicSession(row, payload, nil)}, nil
}
func (s *AIStudioService) Memory(ctx context.Context, author, series uint64) (map[string]any, error) {
	if _, err := s.repo.OwnedSeries(ctx, author, series); err != nil {
		return nil, errorhandler.NewNotFound("Series tidak ditemukan.")
	}
	var row models.AISeriesMemory
	db := s.repo.DB().WithContext(ctx)
	row = models.AISeriesMemory{SeriesID: series, AuthorID: author, Revision: 1}
	if err := db.Where("series_id = ? AND author_id = ?", series, author).FirstOrCreate(&row).Error; err != nil {
		return nil, err
	}
	bible := aiBlankBible()
	if err := s.getJSON(ctx, aiScope(author, series, 0), row.PayloadRef, &bible); err != nil {
		return nil, err
	}
	return map[string]any{"memory": map[string]any{"revision": row.Revision, "story_bible": bible}}, nil
}
func (s *AIStudioService) SaveBible(ctx context.Context, author, series uint64, in AIMemoryInput) (map[string]any, error) {
	if in.ExpectedMemoryRevision == nil {
		return nil, aiConflict()
	}
	bible, err := validateAIBible(in.StoryBible)
	if err != nil {
		return nil, err
	}
	if _, err := s.Memory(ctx, author, series); err != nil {
		return nil, err
	}
	ref, err := s.putJSON(ctx, aiScope(author, series, 0), bible)
	if err != nil {
		return nil, err
	}
	if err := s.repo.SaveMemory(ctx, author, series, *in.ExpectedMemoryRevision, ref); err != nil {
		return nil, aiConflict()
	}
	return map[string]any{"memory": map[string]any{"revision": *in.ExpectedMemoryRevision + 1, "story_bible": bible}}, nil
}
func (s *AIStudioService) SaveRecap(ctx context.Context, author, episode uint64, in AIRecapInput) (map[string]any, error) {
	current, err := s.owned(ctx, author, episode)
	if err != nil {
		return nil, err
	}
	if in.SourceEpisodeID == 0 {
		in.SourceEpisodeID = episode
	}
	source, err := s.owned(ctx, author, in.SourceEpisodeID)
	if err != nil {
		return nil, err
	}
	if source.Series.ID != current.Series.ID || source.Episode.EpisodeNumber > current.Episode.EpisodeNumber {
		return nil, errorhandler.NewForbidden("Ringkasan hanya untuk episode ini atau episode sebelumnya dalam series yang sama.")
	}
	if !in.Confirmed || strings.TrimSpace(in.Summary) == "" || utf8.RuneCountInString(in.Summary) > 1600 || utf8.RuneCountInString(in.TailText) > 2400 {
		return nil, aiError(422, "needs_recap", "Konfirmasi ringkasan maksimal 1.600 karakter dan adegan penutup maksimal 2.400 karakter.")
	}
	sourceEx, _, err := s.native(ctx, source)
	if err != nil {
		return nil, err
	}
	if in.ExpectedSourceHash != aiSourceFingerprint(source, sourceEx) {
		return nil, aiError(409, "source_changed", "Isi episode sudah berubah. Periksa ringkasan dan konfirmasi lagi.")
	}
	if _, _, _, _, err := s.session(ctx, author, current.Series.ID, episode); err != nil {
		return nil, err
	}
	ref, err := s.putJSON(ctx, aiScope(author, source.Series.ID, source.Episode.ID), in)
	if err != nil {
		return nil, err
	}
	row := &models.AIEpisodeMemory{SourceHash: in.ExpectedSourceHash, SourceKind: "author_manual_recap", Summary: strings.TrimSpace(in.Summary), TailText: strings.TrimSpace(in.TailText), Quality: "manual", Confirmed: true, PayloadRef: ref, UpdatedAt: time.Now().UTC()}
	if err := s.repo.SaveRecap(ctx, author, current.Series.ID, in.SourceEpisodeID, source.Fingerprint(), row); err != nil {
		if errors.Is(err, repositories.ErrAIConflict) {
			return nil, aiConflict()
		}
		return nil, err
	}
	state, err := s.State(ctx, author, episode)
	if err != nil {
		return nil, err
	}
	return map[string]any{"memory": state["memory"]}, nil
}
