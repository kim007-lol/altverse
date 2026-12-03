package dto

type RegisterRequest struct {
	Name     string `json:"name"     binding:"required,min=2,max=100"`
	Username string `json:"username" binding:"omitempty,min=3,max=50"`
	Email    string `json:"email"    binding:"required,email"`
	Password string `json:"password" binding:"required,min=8"`
	// Klien punya pilihan daftar sebagai author. Role admin hanya lewat seeder.
	Role         string `json:"role"     binding:"omitempty,oneof=reader author"`
	PenName      string `json:"pen_name" binding:"omitempty,max=255"`
	Bio          string `json:"bio"      binding:"omitempty,max=2000"`
	TosAccepted  bool   `json:"tos_accepted" binding:"required"`
	AgeConfirmed bool   `json:"age_confirmed" binding:"required"`
}

type DeleteAccountRequest struct {
	Password     string `json:"password" binding:"omitempty,max=72"`
	Confirmation string `json:"confirmation" binding:"omitempty,max=20"`
}

type LoginRequest struct {
	Email    string `json:"email"    binding:"required,email"`
	Password string `json:"password" binding:"required"`
}

type RefreshRequest struct {
	RefreshToken string `json:"refresh_token" binding:"required"`
}

// ForgotPasswordRequest meminta link reset dikirim ke email. Respons selalu
// seragam (terdaftar atau tidak) demi anti-enumeration; validasi bentuk email
// tetap 422 supaya klien bisa menampilkan koreksi field.
type ForgotPasswordRequest struct {
	Email string `json:"email" binding:"required,email"`
}

// ResetPasswordRequest menukar token dari email dengan kata sandi baru.
// Panjang minimum sama dengan RegisterRequest (min=8).
type ResetPasswordRequest struct {
	Token    string `json:"token"    binding:"required"`
	Password string `json:"password" binding:"required,min=8"`
}
