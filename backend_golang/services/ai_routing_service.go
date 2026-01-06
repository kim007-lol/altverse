package services

import (
	"context"
	"crypto/aes"
	"crypto/cipher"
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"strings"
	"time"
	"unicode"
	"unicode/utf8"

	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/pkg/aiauthor"
	"aureader/backend/repositories"
	"github.com/google/uuid"
	"gorm.io/gorm"
)

type AIRoutingProviderInput struct {
	Name             string `json:"name"`
	Kind             string `json:"kind"`
	Endpoint         string `json:"endpoint"`
	Model            string `json:"model"`
	Enabled          bool   `json:"enabled"`
	SupportsVision   bool   `json:"supports_vision"`
	MaxOutputTokens  int    `json:"max_output_tokens"`
	TimeoutSeconds   int    `json:"timeout_seconds"`
	ExpectedRevision int64  `json:"expected_revision"`
}
type AIRoutingKeyInput struct {
	Label                    string `json:"label"`
	APIKey                   string `json:"api_key"`
	Enabled                  *bool  `json:"enabled"`
	MaxConcurrent            int    `json:"max_concurrent"`
	ExpectedRevision         int64  `json:"expected_revision"`
	ExpectedProviderRevision int64  `json:"expected_provider_revision"`
}
type AIRoutingKeyView struct {
	ID                  uint64     `json:"id"`
	ProviderID          uint64     `json:"provider_id"`
	Label               string     `json:"label"`
	MaskedKey           string     `json:"masked_key"`
	Enabled             bool       `json:"enabled"`
	MaxConcurrent       int        `json:"max_concurrent"`
	Revision            int64      `json:"revision"`
	Status              string     `json:"status"`
	HealthStatus        string     `json:"health_status"`
	LastCode            string     `json:"last_code"`
	StatusMessage       string     `json:"status_message"`
	CooldownUntil       *time.Time `json:"cooldown_until"`
	LastUsedAt          *time.Time `json:"last_used_at"`
	LastSuccessAt       *time.Time `json:"last_success_at"`
	LastFailureAt       *time.Time `json:"last_failure_at"`
	ConsecutiveFailures int        `json:"consecutive_failures"`
	TotalRequests       int64      `json:"total_requests"`
	Successes           int64      `json:"successes"`
	Failures            int64      `json:"failures"`
	InputTokens         int64      `json:"input_tokens"`
	OutputTokens        int64      `json:"output_tokens"`
	InFlight            int        `json:"in_flight"`
}
type AIRoutingProviderView struct {
	ID              uint64             `json:"id"`
	Name            string             `json:"name"`
	Kind            string             `json:"kind"`
	Endpoint        string             `json:"endpoint"`
	Model           string             `json:"model"`
	Enabled         bool               `json:"enabled"`
	SupportsVision  bool               `json:"supports_vision"`
	MaxOutputTokens int                `json:"max_output_tokens"`
	TimeoutSeconds  int                `json:"timeout_seconds"`
	Revision        int64              `json:"revision"`
	Keys            []AIRoutingKeyView `json:"keys"`
}
type AIRoutingList struct {
	Managed        bool                    `json:"managed"`
	Configured     bool                    `json:"configured"`
	SupportedKinds []string                `json:"supported_kinds"`
	Providers      []AIRoutingProviderView `json:"providers"`
	Pool           AIRoutingPoolView       `json:"pool"`
}

type aiRoutingCipher struct {
	box     cipher.AEAD
	hashKey [32]byte
}

func newAIRoutingCipher(secret string) (*aiRoutingCipher, error) {
	if len(secret) < 16 {
		return nil, errorhandler.NewServiceUnavailable("Kunci enkripsi server belum tersedia.")
	}
	key := sha256.Sum256([]byte("altverse-ai-credentials-v1\x00" + secret))
	block, err := aes.NewCipher(key[:])
	if err != nil {
		return nil, err
	}
	box, err := cipher.NewGCM(block)
	if err != nil {
		return nil, err
	}
	return &aiRoutingCipher{box: box, hashKey: sha256.Sum256([]byte("altverse-ai-key-dedup-v1\x00" + secret))}, nil
}
func routingAAD(provider uint64, uid string) []byte {
	return []byte(fmt.Sprintf("altverse-ai-key-v1:%d:%s", provider, uid))
}
func (c *aiRoutingCipher) seal(provider uint64, uid, secret string) (string, error) {
	nonce := make([]byte, c.box.NonceSize())
	if _, err := rand.Read(nonce); err != nil {
		return "", err
	}
	raw := c.box.Seal(nonce, nonce, []byte(secret), routingAAD(provider, uid))
	return "AK1." + base64.RawStdEncoding.EncodeToString(raw), nil
}
func (c *aiRoutingCipher) open(provider uint64, uid, encrypted string) (string, error) {
	unavailable := errorhandler.NewServiceUnavailable("Kredensial AI belum dapat dibaca. Periksa konfigurasi enkripsi server.")
	if !strings.HasPrefix(encrypted, "AK1.") {
		return "", unavailable
	}
	raw, err := base64.RawStdEncoding.DecodeString(strings.TrimPrefix(encrypted, "AK1."))
	if err != nil || len(raw) < c.box.NonceSize()+c.box.Overhead() {
		return "", unavailable
	}
	nonce := raw[:c.box.NonceSize()]
	plain, err := c.box.Open(nil, nonce, raw[c.box.NonceSize():], routingAAD(provider, uid))
	if err != nil {
		return "", unavailable
	}
	return string(plain), nil
}
func maskAIRoutingKey(secret string) string {
	if len(secret) < 4 {
		return "••••"
	}
	return "••••" + secret[len(secret)-4:]
}
func (c *aiRoutingCipher) fingerprint(secret string) string {
	mac := hmac.New(sha256.New, c.hashKey[:])
	_, _ = mac.Write([]byte(secret))
	return hex.EncodeToString(mac.Sum(nil))
}
func validateAIRoutingSecret(secret string) error {
	if len(secret) < 8 || len(secret) > 4096 {
		return errorhandler.NewValidation("API key wajib diisi, antara 8 sampai 4.096 karakter.")
	}
	for _, r := range secret {
		if r < 33 || r > 126 {
			return errorhandler.NewValidation("API key tidak boleh mengandung spasi, baris baru, atau karakter kontrol.")
		}
	}
	return nil
}
func routingName(value string, maxChars int) bool {
	return strings.TrimSpace(value) != "" && utf8.RuneCountInString(value) <= maxChars && !strings.ContainsFunc(value, unicode.IsControl)
}
func normalizeAIRoutingProvider(in *AIRoutingProviderInput, allowLocal bool) error {
	in.Name = strings.TrimSpace(in.Name)
	in.Kind = strings.TrimSpace(in.Kind)
	in.Model = strings.TrimSpace(in.Model)
	in.Endpoint = strings.TrimSpace(in.Endpoint)
	if !routingName(in.Name, 80) || !routingName(in.Model, 128) || strings.ContainsAny(in.Model, "?#\r\n ") {
		return errorhandler.NewValidation("Isi nama penyedia maksimal 80 karakter dan ID model maksimal 128 karakter yang valid.")
	}
	if in.Kind != "openai_compatible" && in.Kind != "openai_compatible_system" && in.Kind != "openai_responses" && in.Kind != "anthropic" && in.Kind != "gemini" {
		return errorhandler.NewValidation("Format API penyedia belum didukung. Pilih OpenAI compatible, OpenAI compatible (system role), OpenAI Responses, Anthropic, atau Gemini.")
	}
	if in.MaxOutputTokens == 0 {
		in.MaxOutputTokens = 12000
	}
	if in.TimeoutSeconds == 0 {
		in.TimeoutSeconds = 90
	}
	if in.MaxOutputTokens < 64 || in.MaxOutputTokens > 16000 || in.TimeoutSeconds < 10 || in.TimeoutSeconds > 120 {
		return errorhandler.NewValidation("Batas output harus 64 sampai 16.000 token dan timeout 10 sampai 120 detik.")
	}
	endpoint, err := aiauthor.NormalizeRoutingEndpoint(in.Kind, in.Endpoint, in.Model)
	if err != nil {
		return errorhandler.NewValidation("Endpoint penyedia tidak valid. Gunakan alamat HTTPS publik tanpa kredensial, query, atau fragmen.")
	}
	if len(endpoint) > 512 || aiauthor.ValidateRoutingEndpoint(in.Kind, endpoint, allowLocal) != nil {
		return errorhandler.NewValidation("Endpoint penyedia tidak valid. Gunakan alamat HTTPS publik tanpa kredensial, query, atau fragmen.")
	}
	in.Endpoint = endpoint
	return nil
}

type AIRoutingService struct {
	repo       *repositories.AIRoutingRepository
	cipher     *aiRoutingCipher
	allowLocal bool
}

func NewAIRoutingService(db *gorm.DB, secret string, allowLocal bool) (*AIRoutingService, error) {
	if db == nil {
		return nil, errorhandler.NewServiceUnavailable("Penyimpanan router AI belum tersedia.")
	}
	box, err := newAIRoutingCipher(secret)
	if err != nil {
		return nil, err
	}
	return &AIRoutingService{repo: repositories.NewAIRoutingRepository(db), cipher: box, allowLocal: allowLocal}, nil
}
func routingServiceError(err error) error {
	if err == nil {
		return nil
	}
	var applicationError *errorhandler.AppError
	if errors.As(err, &applicationError) {
		return applicationError
	}
	if errors.Is(err, repositories.ErrAIRoutingConflict) {
		return errorhandler.NewConflict("Konfigurasi berubah atau sudah dihapus. Muat ulang daftar sebelum menyimpan.")
	}
	if errors.Is(err, repositories.ErrAIRoutingLimit) {
		return errorhandler.NewValidation("Maksimal 50 penyedia dan 200 API key aktif. Hapus konfigurasi yang tidak lagi digunakan.")
	}
	if errors.Is(err, repositories.ErrAIRoutingEndpointBound) {
		return errorhandler.NewConflict("Endpoint dan format API terikat pada key yang tersimpan. Buat penyedia baru dan masukkan key untuk tujuan baru, atau hapus seluruh key lama terlebih dahulu.")
	}
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return errorhandler.NewNotFound("Konfigurasi penyedia atau API key tidak ditemukan.")
	}
	var sqlstate interface{ SQLState() string }
	if errors.Is(err, gorm.ErrDuplicatedKey) || (errors.As(err, &sqlstate) && sqlstate.SQLState() == "23505") {
		return errorhandler.NewConflict("API key ini sudah terdaftar pada penyedia yang sama.")
	}
	return errorhandler.NewServiceUnavailable("Konfigurasi AI belum dapat disimpan atau dimuat. Coba lagi nanti.")
}
func (s *AIRoutingService) Configured(ctx context.Context) (bool, bool, error) {
	return s.repo.Configured(ctx)
}
func (s *AIRoutingService) RoutingAvailability(ctx context.Context) (aiauthor.ProviderAvailability, bool, error) {
	view, err := s.List(ctx)
	if err != nil {
		return aiauthor.ProviderAvailability{State: "unavailable"}, true, err
	}
	return aiauthor.ProviderAvailability{Configured: view.Configured, Available: view.Pool.EligibleKeys > 0, State: view.Pool.State, RetryAt: view.Pool.NextRetryAt}, view.Managed, nil
}
func publicAIRoutingLastCode(code string) string {
	switch code {
	case "unknown", "ready", "incomplete_output", "provider_refused", "rate_limited", "quota_exhausted", "invalid", "invalid_credential", "forbidden", "permission_denied", "unsupported", "invalid_configuration", "capability_mismatch", "unsupported_configuration", "redirect_rejected", "probe_invalid_output", "provider_error", "connection_failed", "invalid_output", "unknown_result", "ambiguous_result", "cancelled", "request_cancelled":
		return code
	default:
		return ""
	}
}

func publicAIRoutingKey(k models.AIProviderCredential, active int) AIRoutingKeyView {
	messages := map[string]string{"unknown": "Belum diperiksa. Otomatis ikut rotasi saat diperlukan.", "ready": "Key siap dipilih untuk permintaan baru.", "rate_limited": "Limit sementara. Otomatis dicoba lagi setelah waktu tunggu.", "quota_exhausted": "Kuota atau saldo provider habis. Periksa akun provider.", "invalid": "API key ditolak. Ganti key atau periksa kredensial.", "forbidden": "Akses provider ditolak. Periksa izin akun dan model.", "unsupported": "Model atau format API belum sesuai. Periksa konfigurasi provider.", "provider_error": "Provider sedang bermasalah. Permintaan baru memakai key lain yang tersedia.", "unknown_result": "Hasil permintaan belum dapat dipastikan. Tidak diulang otomatis untuk menghindari tagihan ganda.", "cancelled": "Permintaan terakhir dibatalkan.", "disabled": "Dinonaktifkan dan tidak ikut rotasi."}
	healthStatus := k.Status
	if _, ok := messages[healthStatus]; !ok || healthStatus == "disabled" {
		healthStatus = "provider_error"
	}
	status := healthStatus
	if !k.Enabled {
		status = "disabled"
	}
	return AIRoutingKeyView{ID: k.ID, ProviderID: k.ProviderID, Label: k.Label, MaskedKey: k.MaskedKey, Enabled: k.Enabled, MaxConcurrent: k.MaxConcurrent, Revision: k.Revision, Status: status, HealthStatus: healthStatus, LastCode: publicAIRoutingLastCode(k.LastCode), StatusMessage: messages[status], CooldownUntil: k.CooldownUntil, LastUsedAt: k.LastUsedAt, LastSuccessAt: k.LastSuccessAt, LastFailureAt: k.LastFailureAt, ConsecutiveFailures: k.ConsecutiveFailures, TotalRequests: k.TotalRequests, Successes: k.Successes, Failures: k.Failures, InputTokens: k.InputTokens, OutputTokens: k.OutputTokens, InFlight: active}
}
func publicAIRoutingProvider(p models.AIProviderConfig) AIRoutingProviderView {
	return AIRoutingProviderView{ID: p.ID, Name: p.Name, Kind: p.Kind, Endpoint: p.Endpoint, Model: p.Model, Enabled: p.Enabled, SupportsVision: p.SupportsVision, MaxOutputTokens: p.MaxOutputTokens, TimeoutSeconds: p.TimeoutSeconds, Revision: p.Revision, Keys: []AIRoutingKeyView{}}
}
func (s *AIRoutingService) List(ctx context.Context) (AIRoutingList, error) {
	view := AIRoutingList{SupportedKinds: []string{"openai_compatible", "openai_compatible_system", "openai_responses", "anthropic", "gemini"}, Providers: []AIRoutingProviderView{}}
	managed, configured, err := s.Configured(ctx)
	if err != nil {
		return view, routingServiceError(err)
	}
	view.Managed = managed
	view.Configured = configured
	providers, keys, active, err := s.repo.List(ctx)
	if err != nil {
		return view, routingServiceError(err)
	}
	for _, p := range providers {
		v := publicAIRoutingProvider(p)
		for _, k := range keys {
			if k.ProviderID == p.ID {
				v.Keys = append(v.Keys, publicAIRoutingKey(k, active[k.ID]))
			}
		}
		view.Providers = append(view.Providers, v)
	}
	view.Pool = aiRoutingPool(view.Providers, view.Managed, time.Now().UTC())
	return view, nil
}
func (s *AIRoutingService) CreateProvider(ctx context.Context, in AIRoutingProviderInput) (AIRoutingProviderView, error) {
	if err := normalizeAIRoutingProvider(&in, s.allowLocal); err != nil {
		return AIRoutingProviderView{}, err
	}
	now := time.Now().UTC()
	p := models.AIProviderConfig{Name: in.Name, Kind: in.Kind, Endpoint: in.Endpoint, Model: in.Model, Enabled: in.Enabled, SupportsVision: in.SupportsVision, MaxOutputTokens: in.MaxOutputTokens, TimeoutSeconds: in.TimeoutSeconds, Revision: 1, CreatedAt: now, UpdatedAt: now}
	if err := s.repo.CreateProvider(ctx, &p); err != nil {
		return AIRoutingProviderView{}, routingServiceError(err)
	}
	return publicAIRoutingProvider(p), nil
}
func (s *AIRoutingService) UpdateProvider(ctx context.Context, id uint64, in AIRoutingProviderInput) error {
	if in.ExpectedRevision < 1 {
		return errorhandler.NewValidation("Versi konfigurasi wajib diisi. Muat ulang daftar.")
	}
	if err := normalizeAIRoutingProvider(&in, s.allowLocal); err != nil {
		return err
	}
	return routingServiceError(s.repo.UpdateProvider(ctx, id, in.ExpectedRevision, map[string]any{"name": in.Name, "kind": in.Kind, "endpoint": in.Endpoint, "model": in.Model, "enabled": in.Enabled, "supports_vision": in.SupportsVision, "max_output_tokens": in.MaxOutputTokens, "timeout_seconds": in.TimeoutSeconds}, func(keys []models.AIProviderCredential) error {
		for _, key := range keys {
			secret, err := s.cipher.open(id, key.UID, key.Ciphertext)
			if err != nil {
				return err
			}
			if err := validateAIRoutingMetadata(secret, in.Name, in.Model, in.Endpoint); err != nil {
				return err
			}
		}
		return nil
	}))
}
func (s *AIRoutingService) DeleteProvider(ctx context.Context, id uint64, revision int64) error {
	if revision < 1 {
		return errorhandler.NewValidation("Versi konfigurasi wajib diisi. Muat ulang daftar.")
	}
	return routingServiceError(s.repo.DeleteProvider(ctx, id, revision))
}
func (s *AIRoutingService) CreateKey(ctx context.Context, provider uint64, in AIRoutingKeyInput) (AIRoutingKeyView, error) {
	if in.ExpectedProviderRevision < 1 {
		return AIRoutingKeyView{}, errorhandler.NewValidation("Versi penyedia wajib diisi. Muat ulang daftar sebelum menambahkan API key.")
	}
	in.APIKey = strings.TrimSpace(in.APIKey)
	in.Label = strings.TrimSpace(in.Label)
	if in.Label == "" {
		in.Label = "Kunci API"
	}
	if in.MaxConcurrent == 0 {
		in.MaxConcurrent = 2
	}
	if !routingName(in.Label, 80) || in.MaxConcurrent < 1 || in.MaxConcurrent > 16 {
		return AIRoutingKeyView{}, errorhandler.NewValidation("Label maksimal 80 karakter dan permintaan bersamaan 1 sampai 16.")
	}
	if err := validateAIRoutingSecret(in.APIKey); err != nil {
		return AIRoutingKeyView{}, err
	}
	if strings.Contains(in.Label, in.APIKey) {
		return AIRoutingKeyView{}, errorhandler.NewValidation("Label tidak boleh berisi API key.")
	}
	uid := uuid.NewString()
	enabled := true
	if in.Enabled != nil {
		enabled = *in.Enabled
	}
	now := time.Now().UTC()
	key := models.AIProviderCredential{ProviderID: provider, UID: uid, Label: in.Label, KeyHash: s.cipher.fingerprint(in.APIKey), MaskedKey: maskAIRoutingKey(in.APIKey), Enabled: enabled, MaxConcurrent: in.MaxConcurrent, Revision: 1, Status: "unknown", CreatedAt: now, UpdatedAt: now}
	if err := s.repo.CreateKey(ctx, &key, func(p models.AIProviderConfig) error {
		if p.Revision != in.ExpectedProviderRevision {
			return repositories.ErrAIRoutingConflict
		}
		if err := validateAIRoutingMetadata(in.APIKey, p.Name, p.Model, p.Endpoint); err != nil {
			return err
		}
		encrypted, err := s.cipher.seal(provider, uid, in.APIKey)
		if err != nil {
			return err
		}
		key.Ciphertext = encrypted
		return nil
	}); err != nil {
		return AIRoutingKeyView{}, routingServiceError(err)
	}
	return publicAIRoutingKey(key, 0), nil
}
func (s *AIRoutingService) UpdateKey(ctx context.Context, id uint64, in AIRoutingKeyInput) error {
	in.Label = strings.TrimSpace(in.Label)
	in.APIKey = strings.TrimSpace(in.APIKey)
	if in.ExpectedRevision < 1 || in.Enabled == nil || !routingName(in.Label, 80) || in.MaxConcurrent < 1 || in.MaxConcurrent > 16 {
		return errorhandler.NewValidation("Isi label, status aktif, batas 1 sampai 16, dan versi konfigurasi terbaru.")
	}
	key, err := s.repo.Key(ctx, id)
	if err != nil {
		return routingServiceError(err)
	}
	previousSecret, openErr := s.cipher.open(key.ProviderID, key.UID, key.Ciphertext)
	if openErr != nil && in.APIKey == "" {
		return openErr
	}
	if previousSecret != "" && strings.Contains(in.Label, previousSecret) {
		return errorhandler.NewValidation("Label tidak boleh berisi API key.")
	}
	updates := map[string]any{"label": in.Label, "enabled": *in.Enabled, "max_concurrent": in.MaxConcurrent}
	if in.APIKey != "" {
		if err = validateAIRoutingSecret(in.APIKey); err != nil {
			return err
		}
		if strings.Contains(in.Label, in.APIKey) {
			return errorhandler.NewValidation("Label tidak boleh berisi API key.")
		}
		encrypted, e := s.cipher.seal(key.ProviderID, key.UID, in.APIKey)
		if e != nil {
			return routingServiceError(e)
		}
		updates["ciphertext"] = encrypted
		updates["key_hash"] = s.cipher.fingerprint(in.APIKey)
		updates["masked_key"] = maskAIRoutingKey(in.APIKey)
		updates["status"] = "unknown"
		updates["last_code"] = ""
		updates["cooldown_until"] = nil
		updates["consecutive_failures"] = 0
	}
	return routingServiceError(s.repo.UpdateKey(ctx, id, in.ExpectedRevision, updates, func(p models.AIProviderConfig) error {
		secret := previousSecret
		if in.APIKey != "" {
			secret = in.APIKey
		}
		return validateAIRoutingMetadata(secret, p.Name, p.Model, p.Endpoint)
	}))
}
func (s *AIRoutingService) DeleteKey(ctx context.Context, id uint64, revision int64) error {
	if revision < 1 {
		return errorhandler.NewValidation("Versi konfigurasi wajib diisi. Muat ulang daftar.")
	}
	return routingServiceError(s.repo.DeleteKey(ctx, id, revision))
}
func (s *AIRoutingService) acquire(ctx context.Context, req aiauthor.RouteRequirements, id uint64, revision int64) (aiauthor.RouteLease, error) {
	acquired, err := s.repo.Acquire(ctx, req, id, revision)
	if err != nil {
		return aiauthor.RouteLease{}, err
	}
	p, k := acquired.Provider, acquired.Key
	lease := aiauthor.RouteLease{Token: acquired.Lease.Token, Candidate: aiauthor.RouteCandidate{ID: k.ID, ProviderID: p.ID, Revision: k.Revision, ProviderRevision: p.Revision, Kind: p.Kind, Endpoint: p.Endpoint, Model: p.Model, SupportsVision: p.SupportsVision, MaxOutputTokens: p.MaxOutputTokens, Timeout: time.Duration(p.TimeoutSeconds) * time.Second}}
	secret, err := s.cipher.open(p.ID, k.UID, k.Ciphertext)
	if err != nil {
		cleanup, cancel := context.WithTimeout(context.Background(), 3*time.Second)
		defer cancel()
		_ = s.repo.Finish(cleanup, lease, aiauthor.RouteOutcome{State: "provider_error", RetryAt: time.Now().Add(time.Minute)})
		return aiauthor.RouteLease{}, aiauthor.ErrRoutingUnavailable
	}
	lease.Candidate.Secret = secret
	return lease, nil
}
func (s *AIRoutingService) Acquire(ctx context.Context, req aiauthor.RouteRequirements) (aiauthor.RouteLease, error) {
	return s.acquire(ctx, req, 0, 0)
}
func (s *AIRoutingService) Finish(ctx context.Context, lease aiauthor.RouteLease, outcome aiauthor.RouteOutcome) error {
	return s.repo.Finish(ctx, lease, outcome)
}
func (s *AIRoutingService) Test(ctx context.Context, id uint64, revision int64) (map[string]any, error) {
	if revision < 1 {
		return nil, errorhandler.NewValidation("Versi konfigurasi wajib diisi. Muat ulang daftar.")
	}
	lease, err := s.acquire(ctx, aiauthor.RouteRequirements{}, id, revision)
	if errors.Is(err, aiauthor.ErrNoRoute) {
		return nil, errorhandler.NewConflict("Key berubah, sedang digunakan, atau baru saja diuji. Tunggu beberapa detik lalu muat ulang daftar.")
	}
	if err != nil {
		return nil, routingServiceError(err)
	}
	request := aiauthor.GenerateRequest{Action: "probe", RequestID: uuid.NewString(), Instructions: "Return the required JSON object with ok set to true.", InputJSON: json.RawMessage(`{"probe":true}`), Schema: json.RawMessage(`{"type":"object","properties":{"ok":{"type":"boolean","enum":[true]}},"required":["ok"],"additionalProperties":false}`), MaxOutputTokens: min(512, lease.Candidate.MaxOutputTokens)}
	provider := aiauthor.NewRoutingProvider(lease.Candidate, s.allowLocal)
	result, generateErr := provider.Generate(ctx, request)
	outcome := aiauthor.RoutingOutcome(result, generateErr)
	if generateErr == nil && !validAIRoutingProbe(result.JSON) {
		generateErr = aiauthor.ErrInvalidOutput
		outcome.State = "unsupported"
		outcome.Code = "probe_invalid_output"
	}
	finishCtx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	if err = s.Finish(finishCtx, lease, outcome); err != nil {
		return nil, routingServiceError(err)
	}
	key, err := s.repo.Key(ctx, id)
	if err != nil {
		return nil, routingServiceError(err)
	}
	return map[string]any{"ok": generateErr == nil, "key": publicAIRoutingKey(key, 0)}, nil
}

func validAIRoutingProbe(raw json.RawMessage) bool {
	var value map[string]any
	return json.Unmarshal(raw, &value) == nil && len(value) == 1 && value["ok"] == true
}

func validateAIRoutingMetadata(secret string, fields ...string) error {
	if secret == "" {
		return nil
	}
	for _, field := range fields {
		if strings.Contains(field, secret) {
			return errorhandler.NewValidation("Nama, model, endpoint, dan label tidak boleh berisi API key. Masukkan key hanya di kolom API key.")
		}
	}
	return nil
}
