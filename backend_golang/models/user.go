package models

import (
	"time"

	"gorm.io/gorm"
)

type User struct {
	ID   uint64 `gorm:"primaryKey;autoIncrement"             json:"id"`
	Name string `gorm:"type:varchar(255);not null"           json:"name"`
	// `unique`, bukan `uniqueIndex`: migrasi SQL membuat UNIQUE constraint
	// kolom (usr_users_email_key). GORM membandingkan UNIQUE constraint dengan
	// tag `unique`; saat model memakai `uniqueIndex`, AutoMigrate menganggap
	// constraint itu milik skema lama lalu mencoba DROP CONSTRAINT
	// "uni_usr_users_email" yang tidak pernah ada - error itu membatalkan
	// seluruh batch AutoMigrate.
	Email       string  `gorm:"type:varchar(255);not null;unique" json:"email"`
	Password    string  `gorm:"type:varchar(255);not null"           json:"-"`
	Role        string  `gorm:"type:usr_role;not null;default:reader;index" json:"role"`
	AvatarURL   *string `gorm:"type:varchar(512)"                    json:"avatar_url"`
	PenName     *string `gorm:"type:varchar(255)"                    json:"pen_name"`
	Bio         *string `gorm:"type:text"                            json:"bio"`
	SocialLinks *string `gorm:"type:jsonb"                           json:"social_links"`
	Username    *string `gorm:"type:varchar(255);index"              json:"username"`
	ThemeColor  *string `gorm:"type:varchar(20)"                     json:"theme_color"`
	BannerURL   *string `gorm:"type:varchar(512)"                    json:"banner_url"`
	Level       int     `gorm:"not null;default:1"                   json:"level"`
	ExpPoints   int     `gorm:"not null;default:0"                   json:"exp_points"`
	XP          int     `gorm:"-"                                    json:"xp"`
	LifetimeXP  int     `gorm:"-"                                    json:"lifetime_xp"`
	Coins       int     `gorm:"not null;default:0"                   json:"coins"`
	AuthorTier  string  `gorm:"type:varchar(50);not null;default:bronze" json:"author_tier"`
	NameplateID string  `gorm:"type:varchar(50);not null;default:default" json:"nameplate_id"`
	// AuthorProUntil: Author Pro aktif selama nilainya di masa depan.
	AuthorProUntil     *time.Time `gorm:"type:timestamptz" json:"author_pro_until"`
	ThemePreference    string     `gorm:"type:varchar(20);not null;default:light"  json:"theme_preference"`
	LanguagePreference string     `gorm:"type:varchar(10);not null;default:en"     json:"language_preference"`
	CreatedAt          time.Time  `gorm:"autoCreateTime"                       json:"created_at"`
	UpdatedAt       time.Time  `gorm:"autoUpdateTime"                       json:"updated_at"`
	DeletedAt       *time.Time `gorm:"index"                                json:"deleted_at,omitempty"`
	TokenValidAfter *time.Time `gorm:"type:timestamptz"                     json:"-"`
	TosAcceptedAt   *time.Time `gorm:"type:timestamptz"                     json:"-"`
	AgeConfirmed    bool       `gorm:"not null;default:false"               json:"-"`
	PasswordAuth    *bool      `gorm:"type:boolean"                         json:"-"`
	AccountErasedAt *time.Time `gorm:"type:timestamptz"                     json:"-"`
	BannedUntil     *time.Time `gorm:"type:timestamptz;index"               json:"-"`

	RefreshTokens []RefreshToken `gorm:"foreignKey:UserID" json:"-"`

	// Turunan (bukan kolom): menandakan akun punya profil per peran. Diisi
	// handler profil. Klien memakai ini alih-alih menebak dari pen_name, supaya
	// label "author" tidak bergantung pada peran yang sedang aktif.
	HasAuthorProfile         bool `gorm:"-" json:"has_author_profile"`
	HasReaderProfile         bool `gorm:"-" json:"has_reader_profile"`
	IsAuthorProActive        bool `gorm:"-" json:"is_author_pro"`
	CanCustomizeBanner       bool `gorm:"-" json:"can_customize_banner"`
	CanCustomizeReaderBanner bool `gorm:"-" json:"can_customize_reader_banner"`
	CanCustomizeAuthorBanner bool `gorm:"-" json:"can_customize_author_banner"`
	ReaderBannerMinLevel     int  `gorm:"-" json:"reader_banner_min_level"`
}

func (User) TableName() string { return "usr_users" }

// IsRestricted separates a reversible moderation window from account erasure.
// Expiry permits a fresh login; the old session epoch remains revoked.
func (u User) IsRestricted(now time.Time) bool {
	return u.DeletedAt != nil || u.AccountErasedAt != nil || (u.BannedUntil != nil && u.BannedUntil.After(now))
}

type RefreshToken struct {
	ID     uint64 `gorm:"primaryKey;autoIncrement"                json:"id"`
	UserID uint64 `gorm:"not null;index"                          json:"user_id"`
	// Sama seperti User.Email: DB memakai UNIQUE constraint kolom, jadi tag
	// harus `unique` agar AutoMigrate tidak mencoba menghapus constraint
	// bernama lain.
	TokenID   string    `gorm:"type:varchar(255);not null;unique"  json:"token_id"`
	ExpiresAt time.Time `gorm:"not null"                                json:"expires_at"`
	CreatedAt time.Time `gorm:"autoCreateTime"                          json:"created_at"`

	User User `gorm:"foreignKey:UserID" json:"-"`
}

func (RefreshToken) TableName() string { return "usr_refresh_tokens" }

// IsAuthorPro: langganan Author Pro masih berlaku saat ini.
func (u User) IsAuthorPro() bool {
	return u.AuthorProUntil != nil && u.AuthorProUntil.After(time.Now())
}

func (u *User) AfterFind(*gorm.DB) error {
	u.XP = u.ExpPoints
	u.LifetimeXP = u.ExpPoints
	if u.LanguagePreference == "" {
		u.LanguagePreference = "en"
	}
	return nil
}

type UserNameplate struct {
	UserID      uint64    `gorm:"primaryKey;not null" json:"user_id"`
	NameplateID string    `gorm:"primaryKey;type:varchar(50);not null" json:"nameplate_id"`
	EarnedAt    time.Time `gorm:"autoCreateTime" json:"earned_at"`
	IsEquipped  bool      `gorm:"not null;default:false" json:"is_equipped"`

	User User `gorm:"foreignKey:UserID" json:"user,omitempty"`
}

func (UserNameplate) TableName() string { return "usr_user_nameplates" }
