package services

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

func TestFCMDeliveryDoesNotDeleteValidTokensForPayloadErrorsOrExposeUpstreamBodies(t *testing.T) {
	for _, tc := range []struct {
		name, body string
		status     int
		remove     bool
	}{
		{"invalid payload", `{"error":{"status":"INVALID_ARGUMENT","message":"fixture-secret-device-token"}}`, 400, false},
		{"missing project", `{"error":{"status":"NOT_FOUND","message":"UNREGISTERED is only text here"}}`, 404, false},
		{"unregistered device", `{"error":{"status":"NOT_FOUND","details":[{"@type":"type.googleapis.com/google.firebase.fcm.v1.FcmError","errorCode":"UNREGISTERED"}]}}`, 404, true},
	} {
		t.Run(tc.name, func(t *testing.T) {
			upstream := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				w.WriteHeader(tc.status)
				_, _ = w.Write([]byte(tc.body))
			}))
			defer upstream.Close()
			store := &fakeFCMTokenStore{}
			sender := &FCMPushSender{deleter: store, fcmEndpoint: upstream.URL, httpClient: upstream.Client(), accessToken: "fixture-access", tokenExpiry: time.Now().Add(time.Hour)}
			err := sender.SendToDeviceToken(context.Background(), 7, "fixture-secret-device-token", "Fixture", "Fixture", nil)
			if err == nil {
				t.Fatal("expected provider rejection")
			}
			if strings.Contains(err.Error(), "fixture-secret-device-token") || strings.Contains(err.Error(), "UNREGISTERED is only text") {
				t.Fatal("provider diagnostics leaked into a loggable error")
			}
			if (len(store.deleted) == 1) != tc.remove {
				t.Fatalf("token removed=%v, want %v", len(store.deleted) == 1, tc.remove)
			}
		})
	}
}

func TestFCMDeliverySupportsCurrentFIDAndExistingRegistrationTokens(t *testing.T) {
	for _, target := range []struct{ stored, field, value string }{
		{"fid:fixture-installation-id", "fid", "fixture-installation-id"},
		{"fixture-legacy-token", "token", "fixture-legacy-token"},
	} {
		t.Run(target.field, func(t *testing.T) {
			var message map[string]any
			upstream := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				var payload map[string]map[string]any
				_ = json.NewDecoder(r.Body).Decode(&payload)
				message = payload["message"]
				w.WriteHeader(http.StatusOK)
			}))
			defer upstream.Close()
			sender := &FCMPushSender{fcmEndpoint: upstream.URL, httpClient: upstream.Client(), accessToken: "fixture-access", tokenExpiry: time.Now().Add(time.Hour)}
			if err := sender.SendToDeviceToken(context.Background(), 7, target.stored, "Fixture", "Fixture", nil); err != nil {
				t.Fatal(err)
			}
			if message[target.field] != target.value {
				t.Fatalf("wrong direct-send target for %s", target.field)
			}
			if target.field == "fid" && message["token"] != nil {
				t.Fatal("FID must not also be sent as a legacy registration token")
			}
		})
	}
}
