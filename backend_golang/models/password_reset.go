package models

import "time"

// PasswordReset menyimpan permintaan reset kata sandi (fitur lupa password).
//
// Keamanan: token asli yang dikirim lewat email TIDAK PERNAH disimpan di sini.
// Kolom token_hash hanya memuat SHA-256 hex (64 karakter) dari token acak
// 32 byte; kebocoran tabel ini tidak membocorkan token yang bisa dipakai.
// Token sekali pakai (used_at terisi setelah sukses) dan kedaluwarsa cepat
// (expires_at, default 30 menit dari config).
//
// Satu user boleh punya beberapa baris historis, tetapi hanya baris terbaru
// yang belum dipakai dan belum kedaluwarsa yang berlaku; permintaan baru
// menandai semua permintaan pending sebelumnya sebagai terpakai.
type PasswordReset struct {
	ID        uint64     `gorm:"primaryKey;autoIncrement" json:"id"`
	UserID    uint64     `gorm:"not null;index" json:"user_id"`
	TokenHash string     `gorm:"type:varchar(64);not null;uniqueIndex:uq_usr_password_resets_token_hash" json:"-"`
	ExpiresAt time.Time  `gorm:"not null" json:"expires_at"`
	UsedAt    *time.Time `json:"used_at"`
	CreatedAt time.Time  `gorm:"autoCreateTime" json:"created_at"`

	// Asosiasi hanya pelengkap relasi; FK user_id → usr_users(id) ON DELETE
	// CASCADE disediakan migrasi 000023 karena AutoMigrate proyek ini
	// mematikan pembuatan FK (DisableForeignKeyConstraintWhenMigrating).
	User User `gorm:"foreignKey:UserID" json:"-"`
}

// TableName memakai prefix domain `usr_` sama seperti usr_users dan
// usr_refresh_tokens.
func (PasswordReset) TableName() string { return "usr_password_resets" }