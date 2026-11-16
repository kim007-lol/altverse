package models

import "time"

// UserRoleProfile adalah identitas tampilan satu akun pada satu peran.
//
// Satu akun (usr_users) boleh punya dua baris: satu role='reader' dan satu
// role='author'. Keduanya menyimpan nama tampilan, bio, avatar, banner, dan
// tautan sosial sendiri, sehingga berganti peran benar-benar berganti profil,
// bukan sekadar mengganti label.
//
// Keberadaan baris role='author' adalah penanda "akun ini penulis sejati",
// terlepas dari peran yang sedang aktif. Cek seperti penerimaan tip memakai
// ini, bukan kolom usr_users.role yang bisa berubah-ubah.
type UserRoleProfile struct {
	ID          uint64    `gorm:"primaryKey;autoIncrement"                              json:"id"`
	UserID      uint64    `gorm:"not null;index;uniqueIndex:uq_usr_role_profiles_user_role" json:"user_id"`
	Role        string    `gorm:"type:usr_role;not null;index;uniqueIndex:uq_usr_role_profiles_user_role" json:"role"`
	DisplayName *string   `gorm:"type:varchar(255)"                                     json:"display_name"`
	Username    *string   `gorm:"type:varchar(255)"                                     json:"username"`
	Bio         *string   `gorm:"type:text"                                             json:"bio"`
	AvatarURL   *string   `gorm:"type:varchar(512)"                                     json:"avatar_url"`
	BannerURL   *string   `gorm:"type:varchar(512)"                                     json:"banner_url"`
	PenName     *string   `gorm:"type:varchar(255)"                                     json:"pen_name"`
	SocialLinks *string   `gorm:"type:jsonb"                                            json:"social_links"`
	CreatedAt   time.Time `gorm:"autoCreateTime"                                        json:"created_at"`
	UpdatedAt   time.Time `gorm:"autoUpdateTime"                                        json:"updated_at"`
}

func (UserRoleProfile) TableName() string { return "usr_role_profiles" }

// RoleReader dan RoleAuthor adalah nilai kolom role yang dipakai di sini.
const (
	RoleReader = "reader"
	RoleAuthor = "author"
	RoleAdmin  = "admin"
)
