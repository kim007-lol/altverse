package midtrans

import (
	"encoding/base64"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"testing"
)

func TestCreateSnapTransactionRequiresServerKey(t *testing.T) {
	c := New("", false)
	if _, err := c.CreateSnapTransaction("AU-1", 15000, "pkg_10", "10 Coin", "Test", "test@example.com"); !errors.Is(err, ErrNotConfigured) {
		t.Fatalf("expected ErrNotConfigured, got %v", err)
	}
}

func TestCreateSnapTransactionSuccess(t *testing.T) {
	var gotAuth, gotPath string
	var gotBody snapRequest

	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		gotAuth = r.Header.Get("Authorization")
		gotPath = r.URL.Path
		_ = json.NewDecoder(r.Body).Decode(&gotBody)
		w.Header().Set("Content-Type", "application/json")
		_, _ = w.Write([]byte(`{"token":"tok-123","redirect_url":"https://app.sandbox.midtrans.com/snap/v2/vtweb/tok-123"}`))
	}))
	defer srv.Close()

	c := New("server-key", false)
	c.BaseURL = srv.URL

	url, err := c.CreateSnapTransaction("AU-1", 15000, "pkg_10", "10 Coin", "Budi", "budi@example.com")
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if url != "https://app.sandbox.midtrans.com/snap/v2/vtweb/tok-123" {
		t.Fatalf("unexpected redirect url: %s", url)
	}
	if gotPath != "/snap/v1/transactions" {
		t.Fatalf("unexpected path: %s", gotPath)
	}
	expectedAuth := "Basic " + base64.StdEncoding.EncodeToString([]byte("server-key:"))
	if gotAuth != expectedAuth {
		t.Fatalf("unexpected auth header: %s", gotAuth)
	}
	if gotBody.TransactionDetails.OrderID != "AU-1" || gotBody.TransactionDetails.GrossAmount != 15000 {
		t.Fatalf("unexpected transaction details: %+v", gotBody.TransactionDetails)
	}
	if len(gotBody.ItemDetails) != 1 || gotBody.ItemDetails[0].Name != "10 Coin" {
		t.Fatalf("unexpected item details: %+v", gotBody.ItemDetails)
	}
	if gotBody.CustomerDetails.Email != "budi@example.com" {
		t.Fatalf("unexpected customer details: %+v", gotBody.CustomerDetails)
	}
}

func TestCreateSnapTransactionRejectsProviderError(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusUnauthorized)
		_, _ = w.Write([]byte(`{"error_messages":["Access denied due to unauthorized transaction"]}`))
	}))
	defer srv.Close()

	c := New("wrong-key", false)
	c.BaseURL = srv.URL

	if _, err := c.CreateSnapTransaction("AU-2", 15000, "pkg_10", "10 Coin", "", ""); err == nil {
		t.Fatal("expected error for non-2xx response")
	}
}
