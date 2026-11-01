package reader

import (
	"crypto/sha512"
	"encoding/hex"
	"strings"
	"testing"

	"aureader/backend/config"
)

func signatureFor(orderID, statusCode, grossAmount, serverKey string) string {
	sum := sha512.Sum512([]byte(orderID + statusCode + grossAmount + serverKey))
	return hex.EncodeToString(sum[:])
}

func TestVerifyMidtransSignatureAcceptsValidSignature(t *testing.T) {
	restore := setMidtransServerKey(t, "server-key-test")
	defer restore()

	const (
		orderID     = "AU-abc123-1700000000"
		statusCode  = "200"
		grossAmount = "130000.00"
	)
	sig := signatureFor(orderID, statusCode, grossAmount, "server-key-test")
	if !verifyMidtransSignature(orderID, statusCode, grossAmount, sig) {
		t.Fatal("tanda tangan valid ditolak")
	}
}

func TestVerifyMidtransSignatureRejectsTamperedOrEmpty(t *testing.T) {
	restore := setMidtransServerKey(t, "server-key-test")
	defer restore()

	const (
		orderID     = "AU-abc123-1700000000"
		statusCode  = "200"
		grossAmount = "130000.00"
	)
	valid := signatureFor(orderID, statusCode, grossAmount, "server-key-test")

	cases := []struct {
		name        string
		orderID     string
		statusCode  string
		grossAmount string
		signature   string
	}{
		{"signature kosong", orderID, statusCode, grossAmount, ""},
		{"signature salah", orderID, statusCode, grossAmount, strings.Repeat("0", 128)},
		{"nominal diubah", orderID, statusCode, "1.00", valid},
		{"status diubah", orderID, "201", grossAmount, valid},
		{"order diubah", "AU-lain-1700000000", statusCode, grossAmount, valid},
	}
	for _, tc := range cases {
		if verifyMidtransSignature(tc.orderID, tc.statusCode, tc.grossAmount, tc.signature) {
			t.Errorf("%s: tanda tangan seharusnya ditolak", tc.name)
		}
	}
}

func TestVerifyMidtransSignatureFailsClosedWithoutServerKey(t *testing.T) {
	restore := setMidtransServerKey(t, "")
	defer restore()

	// Tanda tangan yang "benar" untuk key kosong tetap harus ditolak: tanpa
	// server key, siapa pun bisa menghitung SHA512 sendiri.
	sig := signatureFor("AU-abc-1", "200", "1000.00", "")
	if verifyMidtransSignature("AU-abc-1", "200", "1000.00", sig) {
		t.Fatal("webhook diterima padahal MIDTRANS_SERVER_KEY kosong")
	}
}

// setMidtransServerKey memasang key sementara dan mengembalikan fungsi restore.
func setMidtransServerKey(t *testing.T, key string) func() {
	t.Helper()
	prev := config.App
	config.App = &config.Config{MidtransServerKey: key}
	return func() { config.App = prev }
}
