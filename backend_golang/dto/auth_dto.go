package dto

type RegisterRequest struct {
	Name     string `json:"name"     binding:"required,min=2,max=100"`
	Email    string `json:"email"    binding:"required,email"`
	Password string `json:"password" binding:"required,min=8"`
	// Klien punya pilihan daftar sebagai author. Role admin hanya lewat seeder.
	// Field `username` yang dikirim klien diabaikan: kolomnya belum ada di usr_users.
	Role    string `json:"role"     binding:"omitempty,oneof=reader author"`
	PenName string `json:"pen_name" binding:"omitempty,max=255"`
	Bio     string `json:"bio"      binding:"omitempty,max=2000"`
}

type LoginRequest struct {
	Email    string `json:"email"    binding:"required,email"`
	Password string `json:"password" binding:"required"`
}

type RefreshRequest struct {
	RefreshToken string `json:"refresh_token" binding:"required"`
}
