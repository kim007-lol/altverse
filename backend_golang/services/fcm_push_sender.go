package services

import (
	"bytes"
	"context"
	"crypto/rsa"
	"encoding/json"
	"fmt"
	"io"
	"log"
	"net/http"
	"net/url"
	"os"
	"strings"
	"sync"
	"time"

	"aureader/backend/config"

	"github.com/golang-jwt/jwt/v5"
)

const (
	fcmMessagingScope = "https://www.googleapis.com/auth/firebase.messaging"
	defaultTokenURI   = "https://oauth2.googleapis.com/token"
	staleTokenMaxAge  = 180 * 24 * time.Hour
)

type serviceAccountKey struct {
	Type        string `json:"type"`
	ProjectID   string `json:"project_id"`
	PrivateKey  string `json:"private_key"`
	ClientEmail string `json:"client_email"`
	TokenURI    string `json:"token_uri"`
}

type fcmTokenStore interface {
	deviceTokenStore
	DeleteByToken(userID uint64, token string) (int64, error)
}

type FCMPushSender struct {
	tokens      deviceTokenStore
	deleter     fcmTokenStore
	projectID   string
	clientEmail string
	privateKey  *rsa.PrivateKey
	tokenURI    string
	fcmEndpoint string
	httpClient  *http.Client

	mu          sync.Mutex
	accessToken string
	tokenExpiry time.Time
}

var (
	globalFCMSenderMu sync.RWMutex
	globalFCMSender   *FCMPushSender
)

// GlobalFCMSender returns the active FCMPushSender if Firebase is configured.
func GlobalFCMSender() *FCMPushSender {
	globalFCMSenderMu.RLock()
	defer globalFCMSenderMu.RUnlock()
	return globalFCMSender
}

// NewPushSenderFromConfig constructs an FCMPushSender when Firebase service account
// credentials are available, or falls back to NewNoopPushSender otherwise.
func NewPushSenderFromConfig(tokens deviceTokenStore, cfg *config.Config) PushSender {
	if cfg == nil {
		return NewNoopPushSender(tokens)
	}

	rawJSON := strings.TrimSpace(cfg.FirebaseCredentialsJSON)
	if rawJSON == "" && strings.TrimSpace(cfg.FirebaseCredentialsFile) != "" {
		b, err := os.ReadFile(strings.TrimSpace(cfg.FirebaseCredentialsFile))
		if err == nil {
			rawJSON = string(b)
		}
	}
	if rawJSON == "" {
		log.Println("[PUSH] Firebase service account belum ditemukan - menggunakan NoopPushSender")
		return NewNoopPushSender(tokens)
	}

	sender, err := NewFCMPushSenderFromJSON(tokens, rawJSON, cfg.FirebaseProjectID)
	if err != nil {
		log.Printf("[PUSH] Gagal memuat kredensial Firebase FCM (%v) - menggunakan NoopPushSender", err)
		return NewNoopPushSender(tokens)
	}

	globalFCMSenderMu.Lock()
	globalFCMSender = sender
	globalFCMSenderMu.Unlock()

	log.Printf("[PUSH] Firebase Cloud Messaging (FCM v1) AKTIF untuk project %q (%s)", sender.projectID, sender.clientEmail)
	return sender
}

// NewFCMPushSenderFromJSON parses a Google service account JSON and returns a ready FCMPushSender.
func NewFCMPushSenderFromJSON(tokens deviceTokenStore, rawJSON string, overrideProjectID string) (*FCMPushSender, error) {
	var sa serviceAccountKey
	if err := json.Unmarshal([]byte(rawJSON), &sa); err != nil {
		return nil, fmt.Errorf("parse service account json: %w", err)
	}
	projectID := strings.TrimSpace(overrideProjectID)
	if projectID == "" {
		projectID = strings.TrimSpace(sa.ProjectID)
	}
	if projectID == "" || strings.TrimSpace(sa.ClientEmail) == "" || strings.TrimSpace(sa.PrivateKey) == "" {
		return nil, fmt.Errorf("service account wajib memiliki project_id, client_email, dan private_key")
	}

	privKey, err := jwt.ParseRSAPrivateKeyFromPEM([]byte(sa.PrivateKey))
	if err != nil {
		return nil, fmt.Errorf("parse RSA private key: %w", err)
	}

	tokenURI := strings.TrimSpace(sa.TokenURI)
	if tokenURI == "" {
		tokenURI = defaultTokenURI
	}

	var deleter fcmTokenStore
	if d, ok := tokens.(fcmTokenStore); ok {
		deleter = d
	}

	return &FCMPushSender{
		tokens:      tokens,
		deleter:     deleter,
		projectID:   projectID,
		clientEmail: strings.TrimSpace(sa.ClientEmail),
		privateKey:  privKey,
		tokenURI:    tokenURI,
		fcmEndpoint: fmt.Sprintf("https://fcm.googleapis.com/v1/projects/%s/messages:send", projectID),
		httpClient:  &http.Client{Timeout: 8 * time.Second},
	}, nil
}

func (s *FCMPushSender) getAccessToken(ctx context.Context) (string, error) {
	s.mu.Lock()
	defer s.mu.Unlock()

	if s.accessToken != "" && time.Now().Add(5*time.Minute).Before(s.tokenExpiry) {
		return s.accessToken, nil
	}

	now := time.Now()
	claims := jwt.MapClaims{
		"iss":   s.clientEmail,
		"sub":   s.clientEmail,
		"aud":   s.tokenURI,
		"scope": fcmMessagingScope,
		"iat":   now.Unix(),
		"exp":   now.Add(time.Hour).Unix(),
	}
	tok := jwt.NewWithClaims(jwt.SigningMethodRS256, claims)
	assertion, err := tok.SignedString(s.privateKey)
	if err != nil {
		return "", fmt.Errorf("sign jwt assertion: %w", err)
	}

	form := url.Values{}
	form.Set("grant_type", "urn:ietf:params:oauth:grant-type:jwt-bearer")
	form.Set("assertion", assertion)

	req, err := http.NewRequestWithContext(ctx, http.MethodPost, s.tokenURI, strings.NewReader(form.Encode()))
	if err != nil {
		return "", err
	}
	req.Header.Set("Content-Type", "application/x-www-form-urlencoded")

	resp, err := s.httpClient.Do(req)
	if err != nil {
		return "", fmt.Errorf("oauth2 token request: %w", err)
	}
	defer resp.Body.Close()

	body, _ := io.ReadAll(io.LimitReader(resp.Body, 32*1024))
	if resp.StatusCode != http.StatusOK {
		return "", fmt.Errorf("oauth2 status %d", resp.StatusCode)
	}

	var tokenResp struct {
		AccessToken string `json:"access_token"`
		ExpiresIn   int    `json:"expires_in"`
	}
	if err := json.Unmarshal(body, &tokenResp); err != nil || tokenResp.AccessToken == "" {
		return "", fmt.Errorf("invalid oauth2 token response")
	}
	if tokenResp.ExpiresIn <= 0 {
		tokenResp.ExpiresIn = 3600
	}

	s.accessToken = tokenResp.AccessToken
	s.tokenExpiry = now.Add(time.Duration(tokenResp.ExpiresIn) * time.Second)
	return s.accessToken, nil
}

// Send implements PushSender for a single user's registered devices.
func (s *FCMPushSender) Send(ctx context.Context, userID uint64, payload map[string]any) int {
	if s == nil || s.tokens == nil || userID == 0 {
		return 0
	}

	devices, err := s.tokens.ListByUser(userID)
	if err != nil || len(devices) == 0 {
		return 0
	}

	title := strings.TrimSpace(fmt.Sprint(payload["title"]))
	body := strings.TrimSpace(fmt.Sprint(payload["body"]))
	if title == "" || title == "<nil>" {
		title = "AU Reader"
	}
	if body == "<nil>" {
		body = ""
	}
	dataMap := flattenFCMData(payload)

	attempted := 0
	now := time.Now()
	for _, dev := range devices {
		tok := strings.TrimSpace(dev.Token)
		if tok == "" {
			continue
		}
		if !dev.LastSeenAt.IsZero() && now.Sub(dev.LastSeenAt) > staleTokenMaxAge {
			continue
		}
		attempted++
		if err := s.SendToDeviceToken(ctx, userID, tok, title, body, dataMap); err != nil {
			log.Printf("[PUSH] FCM gagal untuk user %d: %v", userID, err)
		}
	}
	return attempted
}

// SendToDeviceToken sends an FCM v1 high-priority notification to one device token.
func (s *FCMPushSender) SendToDeviceToken(ctx context.Context, userID uint64, deviceToken, title, body string, dataMap map[string]string) error {
	accessToken, err := s.getAccessToken(ctx)
	if err != nil {
		return err
	}

	fcmBody := map[string]any{
		"message": map[string]any{
			"token": deviceToken,
			"notification": map[string]string{
				"title": title,
				"body":  body,
			},
			"data": dataMap,
			"android": map[string]any{
				"priority": "HIGH",
				"notification": map[string]any{
					"title":                   title,
					"body":                    body,
					"channel_id":              "altverse_high_importance",
					"sound":                   "default",
					"default_vibrate_timings": true,
					"notification_priority":   "PRIORITY_MAX",
				},
			},
			"apns": map[string]any{
				"headers": map[string]string{
					"apns-priority": "10",
				},
				"payload": map[string]any{
					"aps": map[string]any{
						"sound": "default",
					},
				},
			},
		},
	}
	// Current mobile SDKs return a Firebase Installation ID. Retain support
	// for legacy registration tokens already stored by older app builds.
	if strings.HasPrefix(deviceToken, "fid:") {
		message := fcmBody["message"].(map[string]any)
		delete(message, "token")
		message["fid"] = strings.TrimPrefix(deviceToken, "fid:")
	}

	raw, err := json.Marshal(fcmBody)
	if err != nil {
		return err
	}

	req, err := http.NewRequestWithContext(ctx, http.MethodPost, s.fcmEndpoint, bytes.NewReader(raw))
	if err != nil {
		return err
	}
	req.Header.Set("Authorization", "Bearer "+accessToken)
	req.Header.Set("Content-Type", "application/json")

	resp, err := s.httpClient.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()

	respBytes, _ := io.ReadAll(io.LimitReader(resp.Body, 16*1024))
	if resp.StatusCode >= 200 && resp.StatusCode < 300 {
		return nil
	}

	code := fcmFailureCode(respBytes)
	if (resp.StatusCode == http.StatusNotFound || resp.StatusCode == http.StatusBadRequest) &&
		code == "UNREGISTERED" {
		if s.deleter != nil && userID > 0 {
			_, _ = s.deleter.DeleteByToken(userID, deviceToken)
		}
	}
	return fmt.Errorf("fcm status %d (%s)", resp.StatusCode, code)
}

func fcmFailureCode(raw []byte) string {
	var payload struct {
		Error struct {
			Status  string `json:"status"`
			Details []struct {
				Type string `json:"@type"`
				Code string `json:"errorCode"`
			} `json:"details"`
		} `json:"error"`
	}
	if json.Unmarshal(raw, &payload) != nil {
		return "provider_error"
	}
	allowed := map[string]bool{"UNREGISTERED": true, "INVALID_ARGUMENT": true, "NOT_FOUND": true, "PERMISSION_DENIED": true, "UNAUTHENTICATED": true, "RESOURCE_EXHAUSTED": true, "QUOTA_EXCEEDED": true, "SENDER_ID_MISMATCH": true, "THIRD_PARTY_AUTH_ERROR": true, "INTERNAL": true, "UNAVAILABLE": true}
	for _, detail := range payload.Error.Details {
		if detail.Type == "type.googleapis.com/google.firebase.fcm.v1.FcmError" && allowed[detail.Code] {
			return detail.Code
		}
	}
	if allowed[payload.Error.Status] {
		return payload.Error.Status
	}
	return "provider_error"
}

func flattenFCMData(payload map[string]any) map[string]string {
	out := make(map[string]string, len(payload)+2)
	for k, v := range payload {
		if v == nil {
			continue
		}
		switch val := v.(type) {
		case string:
			out[k] = val
		case json.RawMessage:
			out[k] = string(val)
		case []byte:
			out[k] = string(val)
		default:
			if b, err := json.Marshal(val); err == nil {
				out[k] = strings.Trim(string(b), `"`)
			} else {
				out[k] = fmt.Sprint(val)
			}
		}
	}
	return out
}
