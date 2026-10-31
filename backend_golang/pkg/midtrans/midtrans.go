// Package midtrans adalah klien tipis untuk Snap API Midtrans.
// Dipakai agar top-up coin benar-benar membuat transaksi pembayaran,
// bukan sekadar mengembalikan URL halaman aplikasi.
package midtrans

import (
	"bytes"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"strings"
	"time"
)

// ErrNotConfigured dikembalikan saat server key belum diisi. Pemanggil
// sebaiknya memetakan ini ke 503, bukan membuat order palsu.
var ErrNotConfigured = errors.New("midtrans server key belum dikonfigurasi")

const (
	sandboxBaseURL    = "https://app.sandbox.midtrans.com"
	productionBaseURL = "https://app.midtrans.com"
)

type Client struct {
	ServerKey  string
	Production bool
	// BaseURL opsional; kosong berarti sandbox/production sesuai Production.
	// Diisi di test agar tidak memanggil jaringan sungguhan.
	BaseURL    string
	HTTPClient *http.Client
}

func New(serverKey string, production bool) *Client {
	return &Client{
		ServerKey:  serverKey,
		Production: production,
		HTTPClient: &http.Client{Timeout: 15 * time.Second},
	}
}

type itemDetail struct {
	ID       string `json:"id,omitempty"`
	Price    int64  `json:"price"`
	Quantity int    `json:"quantity"`
	Name     string `json:"name"`
}

type customerDetail struct {
	FirstName string `json:"first_name,omitempty"`
	Email     string `json:"email,omitempty"`
}

type snapRequest struct {
	TransactionDetails struct {
		OrderID     string `json:"order_id"`
		GrossAmount int64  `json:"gross_amount"`
	} `json:"transaction_details"`
	ItemDetails     []itemDetail   `json:"item_details,omitempty"`
	CustomerDetails customerDetail `json:"customer_details,omitempty"`
}

type snapResponse struct {
	Token         string   `json:"token"`
	RedirectURL   string   `json:"redirect_url"`
	ErrorMessages []string `json:"error_messages"`
}

// CreateSnapTransaction membuat transaksi Snap dan mengembalikan redirect_url
// tempat pengguna menyelesaikan pembayaran.
func (c *Client) CreateSnapTransaction(
	orderID string,
	grossAmount int64,
	itemID, itemName string,
	customerName, customerEmail string,
) (string, error) {
	if strings.TrimSpace(c.ServerKey) == "" {
		return "", ErrNotConfigured
	}
	if orderID == "" || grossAmount <= 0 {
		return "", errors.New("order_id dan gross_amount wajib valid")
	}

	var payload snapRequest
	payload.TransactionDetails.OrderID = orderID
	payload.TransactionDetails.GrossAmount = grossAmount
	if itemName != "" {
		payload.ItemDetails = []itemDetail{{
			ID:       itemID,
			Price:    grossAmount,
			Quantity: 1,
			Name:     itemName,
		}}
	}
	payload.CustomerDetails = customerDetail{FirstName: customerName, Email: customerEmail}

	body, err := json.Marshal(payload)
	if err != nil {
		return "", fmt.Errorf("encode snap request: %w", err)
	}

	base := c.BaseURL
	if base == "" {
		base = sandboxBaseURL
		if c.Production {
			base = productionBaseURL
		}
	}

	req, err := http.NewRequest(http.MethodPost,
		strings.TrimRight(base, "/")+"/snap/v1/transactions", bytes.NewReader(body))
	if err != nil {
		return "", fmt.Errorf("build snap request: %w", err)
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Accept", "application/json")
	req.Header.Set("Authorization", "Basic "+
		base64.StdEncoding.EncodeToString([]byte(c.ServerKey+":")))

	client := c.HTTPClient
	if client == nil {
		client = &http.Client{Timeout: 15 * time.Second}
	}
	resp, err := client.Do(req)
	if err != nil {
		return "", fmt.Errorf("call snap: %w", err)
	}
	defer resp.Body.Close()

	data, _ := io.ReadAll(io.LimitReader(resp.Body, 1<<20))

	var parsed snapResponse
	_ = json.Unmarshal(data, &parsed)

	if resp.StatusCode < 200 || resp.StatusCode >= 300 || parsed.RedirectURL == "" {
		msg := strings.Join(parsed.ErrorMessages, "; ")
		if msg == "" {
			msg = strings.TrimSpace(string(data))
		}
		return "", fmt.Errorf("snap error %d: %s", resp.StatusCode, msg)
	}

	return parsed.RedirectURL, nil
}
