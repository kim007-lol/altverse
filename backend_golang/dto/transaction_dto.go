package dto

// TopUpRequest menerima dua bentuk: klien Flutter mengirim `package_id`
// (mis. "pkg_100") dari daftar paket, sedangkan klien lama mengirim langsung
// `coins_package`. Salah satu harus terisi.
type TopUpRequest struct {
	PackageID    string `json:"package_id"`
	CoinsPackage int    `json:"coins_package"`
	// Empty and manual_qris both create a screenshot-verified manual order.
	PaymentMethod string `json:"payment_method"`
}

type WithdrawalRequest struct {
	// Klien Flutter mengirim jumlah dalam coin (author cashout), bukan IDR.
	AmountCoins int     `json:"amount_coins"`
	AmountIDR   float64 `json:"amount_idr"`

	BankName string `json:"bank_name" binding:"required"`

	// Klien Flutter memakai awalan bank_*; klien lain memakai nama pendek.
	AccountNumber     string `json:"account_number"`
	BankAccountNumber string `json:"bank_account_number"`
	AccountName       string `json:"account_name"`
	BankAccountName   string `json:"bank_account_name"`
}

// Normalize mengisi field kanonik dari alias yang dikirim klien. Tidak bisa
// diandalkan ke tag `binding` karena aturan `required` hanya berlaku per-field.
func (r *WithdrawalRequest) Normalize() {
	if r.AccountNumber == "" {
		r.AccountNumber = r.BankAccountNumber
	}
	if r.AccountName == "" {
		r.AccountName = r.BankAccountName
	}
}

// MissingFields mengembalikan nama field wajib yang masih kosong (setelah
// Normalize), untuk pesan validasi yang mudah dibaca pengguna.
func (r WithdrawalRequest) MissingFields() []string {
	var missing []string
	if r.AccountNumber == "" {
		missing = append(missing, "nomor rekening")
	}
	if r.AccountName == "" {
		missing = append(missing, "nama pemilik rekening")
	}
	return missing
}

type ProcessWithdrawalRequest struct {
	Approved bool   `json:"approved"`
	Notes    string `json:"notes"`
}
