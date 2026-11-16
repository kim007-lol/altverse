package models

import "time"

// SocialAccount menautkan satu identitas akun eksternal ke satu akun AU Reader.
// Hari ini cuma Google yang memakainya (pkg/googleauth), tapi strukturnya umum:
// `provider` bebas nilainya dan (provider, provider_user_id) wajib unik.
//
// Yang disimpan adalah identitas, bukan token. access/refresh token Google tidak
// pernah ditulis ke kolom mana pun - kalau suatu saat dibutuhkan (mis. untuk
// sinkron jadwal baca), kolom baru dibuat dengan enkripsi, bukan dititip di sini.
//
// Password usr_users tetap NOT NULL untuk akun yang lahir dari login Google:
// service mengisi hash bcrypt dari 32 byte acak supaya tidak ada kata sandi yang
// cocok, sehingga akun semacam ini hanya bisa masuk lewat tombol Google.
type SocialAccount struct {
	ID             uint64    `gorm:"primaryKey;autoIncrement" json:"id"`
	UserID         uint64    `gorm:"not null;index"                                   json:"user_id"`
	Provider       string    `gorm:"type:varchar(32);not null;uniqueIndex:uq_social_accounts_provider_sub,priority:1" json:"provider"`
	ProviderUserID string    `gorm:"type:varchar(255);not null;uniqueIndex:uq_social_accounts_provider_sub,priority:2" json:"provider_user_id"`
	Email          string    `gorm:"type:varchar(255);not null"                       json:"email"`
	CreatedAt      time.Time `gorm:"autoCreateTime"                                   json:"created_at"`
	UpdatedAt      time.Time `gorm:"autoUpdateTime"                                   json:"updated_at"`

	// Asosiasi User hanya untuk kelengkapan relasi seperti model lain; tidak ada
	// query yang memuat objek User lewat tautan ini. FOREIGN KEY
	// user_id → usr_users(id) ON DELETE CASCADE disediakan migrasi
	// 000019_create_usr_social_accounts.up.sql, karena AutoMigrate proyek ini
	// mematikan pembuatan FK (DisableForeignKeyConstraintWhenMigrating).
	User User `gorm:"foreignKey:UserID" json:"-"`
}

// TableName memakai prefix domain `usr_` sama seperti usr_users dan
// usr_refresh_tokens, supaya satu skema terbaca per wilayah data.
func (SocialAccount) TableName() string { return "usr_social_accounts" }
