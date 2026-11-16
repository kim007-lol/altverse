package models

import "time"

// DeviceTokenPlatforms adalah whitelist platform perangkat yang boleh mendaftar
// untuk push. Nilainya harus tetap sinkron dengan CHECK constraint di
// migrations/000020_create_ntf_device_tokens.up.sql - test di
// repositories/device_token_repository_test.go menjaga keduanya cocok, karena
// nilai asing yang lolos ke INSERT akan ditolak Postgres (SQLSTATE 23514).
var DeviceTokenPlatforms = map[string]bool{
	"android": true,
	"ios":     true,
	"web":     true,
}

// IsValidDevicePlatform true bila platform termasuk whitelist.
func IsValidDevicePlatform(p string) bool { return DeviceTokenPlatforms[p] }

// MaxDeviceTokenLength membatasi ukuran token yang diterima endpoint.
// Token FCM v1 panjangnya ~150 karakter dan web-push endpoint bisa mendekati
// 2,5 KB; 4096 memberi ruang lapang sekaligus menutup serangan "body token
// raksasa" yang mengisi tabel tanpa batas.
const MaxDeviceTokenLength = 4096

// MaxDeviceNameLength harus sama dengan lebar kolom device_name di migrasi,
// supaya nama panjang gagal validasi di sini dan bukan error string-too-long
// dari database.
const MaxDeviceNameLength = 120

// DeviceToken menyimpan token push (FCM / web-push) satu perangkat milik satu
// user. Tabel ini adalah sisi "daftar" dari fitur push perangkat: aplikasi
// menulis tokennya di sini sekarang, dan implementasi FCM nanti membaca daftar
// itu tanpa perlu mengubah endpoint maupun preferensi user.
//
// Token SENGAJA tidak di-serialize ke JSON (`json:"-"`): satu-satunya bentuk
// yang boleh keluar dari API adalah versi ter-mask (deviceTokenView di
// controllers/reader/device_token_controller.go). Kalau suatu saat ada handler
// yang mengembalikan model ini langsung, token tidak ikut terbawa.
type DeviceToken struct {
	ID     uint64 `gorm:"primaryKey;autoIncrement;index:idx_ntf_device_tokens_user_created,priority:3,sort:DESC" json:"id"`
	UserID uint64 `gorm:"not null;uniqueIndex:uidx_ntf_device_tokens_user_token,priority:1;index:idx_ntf_device_tokens_user_created,priority:1" json:"user_id"`

	// Token adalah credential perangkat: rahasia, jangan di-log.
	Token string `gorm:"type:text;not null;uniqueIndex:uidx_ntf_device_tokens_user_token,priority:2" json:"-"`

	Platform string `gorm:"type:varchar(20);not null" json:"platform"`

	// DeviceName opsional - label yang dipilih user ("HP kamar", "Laptop").
	DeviceName *string `gorm:"type:varchar(120)" json:"device_name"`

	// LastSeenAt ditulis eksplisit oleh repository (bukan autoCreateTime):
	// pendaftaran ulang perangkat yang sama harus menyegarkannya, dan itulah
	// sinyal "token ini masih hidup" yang dipakai implementasi push nanti untuk
	// memangkas token mati tanpa perlu kolom tambahan.
	LastSeenAt time.Time `gorm:"not null" json:"last_seen_at"`

	CreatedAt time.Time `gorm:"autoCreateTime;index:idx_ntf_device_tokens_user_created,priority:2,sort:DESC" json:"created_at"`
	UpdatedAt time.Time `gorm:"autoUpdateTime" json:"updated_at"`

	// Asosiasi User hanya untuk kelengkapan relasi seperti model lain; tidak ada
	// query yang memuat objek User lewat token perangkat. FOREIGN KEY
	// user_id → usr_users(id) ON DELETE CASCADE disediakan migrasi
	// 000020_create_ntf_device_tokens.up.sql, karena AutoMigrate proyek ini
	// mematikan pembuatan FK (DisableForeignKeyConstraintWhenMigrating).
	User User `gorm:"foreignKey:UserID" json:"-"`
}

func (DeviceToken) TableName() string { return "ntf_device_tokens" }
