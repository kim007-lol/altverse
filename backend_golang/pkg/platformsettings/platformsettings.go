// Package platformsettings stores the platform-wide values that admins can
// change at runtime (withdrawal rate, fees, limits). Values are persisted in
// sys_settings under a single JSONB key and cached in-process so money paths
// (withdrawals, unlocks, tips) do not hit the database on every request.
package platformsettings

import (
	"encoding/json"
	"errors"
	"fmt"
	"math"
	"strings"
	"sync"

	"aureader/backend/models"
	"aureader/backend/pkg/media"

	"gorm.io/gorm"
)

// Key is the sys_settings row holding the platform settings document.
const Key = "platform_settings"

// CoinPackage mendefinisikan satu paket top-up koin yang bisa dikustomisasi
// admin dari Web Admin dan langsung tampil di aplikasi pembaca.
type CoinPackage struct {
	ID       string `json:"id"`
	Name     string `json:"name"`
	Coins    int    `json:"coins"`
	Bonus    int    `json:"bonus"`
	PriceIDR int    `json:"price_idr"`
}

// AuthorProPackage mendefinisikan paket langganan Author Pro (bulanan,
// tahunan, maupun Lifetime / sekali bayar selamanya) yang bisa diubah admin.
type AuthorProPackage struct {
	ID                   string `json:"id"`
	Name                 string `json:"name"`
	DurationDays         int    `json:"duration_days"`
	PriceIDR             int    `json:"price_idr"`
	MonthlyEquivalentIDR int    `json:"monthly_equivalent_idr"`
	Badge                string `json:"badge"`
	IsLifetime           bool   `json:"is_lifetime"`
}

// Settings is the JSON document shape consumed by the admin panel.
type Settings struct {
	MinWithdrawalIDR   int     `json:"min_withdrawal_idr"`
	PlatformFeePercent float64 `json:"platform_fee_percent"`
	MaxTipsPerDay      int     `json:"max_tips_per_day"`
	MaintenanceMode    bool    `json:"maintenance_mode"`
	CoinToIDRRate      float64 `json:"coin_to_idr_rate"`

	// ── Media pipeline ───────────────────────────────────────────────────────
	// Every upload (episode page, music, cover, avatar) is checked against these
	// values before it is written to R2, so the limits are real rules rather
	// than client-side suggestions.
	MaxImageMB       int `json:"max_image_mb"`
	MaxAudioMB       int `json:"max_audio_mb"`
	ImageMaxEdge     int `json:"image_max_edge"`
	ImageJPEGQuality int `json:"image_jpeg_quality"`
	AudioMaxSeconds  int `json:"audio_max_seconds"`
	AudioBitrateKbps int `json:"audio_bitrate_kbps"`

	// MediaCompress is a pointer on purpose. A row saved before the media
	// fields existed has no "media_compress" key at all, and a plain bool would
	// deserialize that as false - silently turning compression off for every
	// existing install. nil means "admin never chose", which normalizes to the
	// default (on).
	MediaCompress *bool `json:"media_compress"`

	// Dynamic packages configurable by admin in /dashboard/settings.
	CoinPackages                      []CoinPackage      `json:"coin_packages"`
	AuthorProPackages                 []AuthorProPackage `json:"author_pro_packages"`
	ExternalTrustedDomains            []string           `json:"external_trusted_domains"`
	ExternalBlockedDomains            []string           `json:"external_blocked_domains"`
	ExternalShortenerDomains          []string           `json:"external_shortener_domains"`
	ExternalAllowCustomDomains        bool               `json:"external_allow_custom_domains"`
	AIStudioEnabled                   bool               `json:"ai_studio_enabled"`
	AIFreeDailyChatLimit              int                `json:"ai_free_daily_chat_limit"`
	AIProDailyChatLimit               int                `json:"ai_pro_daily_chat_limit"`
	AIFreeDailyApplyLimit             int                `json:"ai_free_daily_apply_limit"`
	AIProDailyApplyLimit              int                `json:"ai_pro_daily_apply_limit"`
	AIFreeDailyDigestLimit            int                `json:"ai_free_daily_digest_limit"`
	AIProDailyDigestLimit             int                `json:"ai_pro_daily_digest_limit"`
	AIMaxPromptChars                  int                `json:"ai_max_prompt_chars"`
	AIVisionDigestMaxImagesPerEpisode int                `json:"ai_vision_digest_max_images_per_episode"`
	AIMaxOutputTokens                 int                `json:"ai_max_output_tokens"`
}

func boolPtr(v bool) *bool { return &v }

// CompressEnabled reports whether pkg/media may re-encode/transcode uploads.
// Missing key => enabled, because that is the product rule: nothing reaches R2
// uncompressed unless an admin explicitly turns it off.
func (s Settings) CompressEnabled() bool {
	return s.MediaCompress == nil || *s.MediaCompress
}

// Defaults returns the canonical values used by the money domain: author
// withdrawals pay Rp 80/coin with a minimum of 1.000 coins (Rp 80.000), and the
// platform keeps 20% of each unlock (author royalty 80%).
//
// The media defaults are tuned for a comic reader: a page may arrive as a big
// PNG but is stored at most 2048 px on its longest edge, and anything that
// already fits is never re-encoded (see pkg/media).
func Defaults() Settings {
	return Settings{
		AIStudioEnabled: true, AIFreeDailyChatLimit: 25, AIProDailyChatLimit: 250,
		AIFreeDailyApplyLimit: 3, AIProDailyApplyLimit: 35, AIFreeDailyDigestLimit: 5, AIProDailyDigestLimit: 50,
		AIMaxPromptChars: 1500, AIVisionDigestMaxImagesPerEpisode: 15, AIMaxOutputTokens: 12000,
		MinWithdrawalIDR:           80000,
		PlatformFeePercent:         20,
		MaxTipsPerDay:              20,
		MaintenanceMode:            false,
		CoinToIDRRate:              80,
		ExternalTrustedDomains:     []string{"pages.dev", "workers.dev", "vercel.app", "netlify.app", "github.io", "gitlab.io", "web.app", "firebaseapp.com", "au.jeanverseis.com", "carrd.co", "itch.io", "neocities.org"},
		ExternalBlockedDomains:     []string{},
		ExternalShortenerDomains:   []string{"bit.ly", "tinyurl.com", "t.co", "s.id", "shorturl.at", "cutt.ly", "rb.gy", "is.gd"},
		ExternalAllowCustomDomains: true,

		MaxImageMB:       8,
		MaxAudioMB:       12,
		ImageMaxEdge:     2048,
		ImageJPEGQuality: 88,
		AudioMaxSeconds:  600,
		AudioBitrateKbps: 128,
		MediaCompress:    boolPtr(true),

		CoinPackages: []CoinPackage{
			{ID: "pkg_100", Name: "Starter Pack", Coins: 100, Bonus: 0, PriceIDR: 15000},
			{ID: "pkg_300", Name: "Popular Pack", Coins: 300, Bonus: 30, PriceIDR: 42000},
			{ID: "pkg_500", Name: "Value Pack", Coins: 500, Bonus: 75, PriceIDR: 65000},
			{ID: "pkg_1000", Name: "Mega Pack", Coins: 1000, Bonus: 200, PriceIDR: 120000},
			{ID: "pkg_2500", Name: "Sultan Pack", Coins: 2500, Bonus: 600, PriceIDR: 275000},
		},
		AuthorProPackages: []AuthorProPackage{
			{
				ID:                   "pro_1m",
				Name:                 "Author Pro 1 Bulan",
				DurationDays:         30,
				PriceIDR:             29000,
				MonthlyEquivalentIDR: 29000,
				Badge:                "Fleksibel",
				IsLifetime:           false,
			},
			{
				ID:                   "pro_3m",
				Name:                 "Author Pro 3 Bulan",
				DurationDays:         90,
				PriceIDR:             75000,
				MonthlyEquivalentIDR: 25000,
				Badge:                "Hemat 14%",
				IsLifetime:           false,
			},
			{
				ID:                   "pro_12m",
				Name:                 "Author Pro 1 Tahun",
				DurationDays:         365,
				PriceIDR:             249000,
				MonthlyEquivalentIDR: 20750,
				Badge:                "PALING HEMAT (28%)",
				IsLifetime:           false,
			},
			{
				ID:                   "pro_lifetime",
				Name:                 "Author Pro Lifetime (Selamanya)",
				DurationDays:         36500,
				PriceIDR:             499000,
				MonthlyEquivalentIDR: 0,
				Badge:                "LIFETIME • SEKALI BAYAR SELAMANYA",
				IsLifetime:           true,
			},
		},
	}
}

var (
	mu      sync.RWMutex
	current = Defaults()
)

// Current returns the cached settings. Safe for concurrent use.
func Current() Settings {
	mu.RLock()
	defer mu.RUnlock()
	return current
}

// Init loads persisted settings into the cache. Call once at startup; on error
// the defaults remain active.
func Init(db *gorm.DB) Settings {
	s := Load(db)
	mu.Lock()
	current = s
	mu.Unlock()
	return s
}

// Load reads the persisted document without touching the cache. Missing rows,
// empty values or unreadable JSON fall back to defaults.
func Load(db *gorm.DB) Settings {
	s := Defaults()
	if db == nil {
		return s
	}
	var row models.Setting
	if err := db.Where("key = ?", Key).First(&row).Error; err != nil {
		return s
	}
	if len(row.Value) == 0 {
		return s
	}
	if err := json.Unmarshal(row.Value, &s); err != nil {
		return Defaults()
	}
	return s.normalized()
}

// Save validates, persists and caches the settings atomically (the cache is
// only replaced after the database write succeeds).
func Save(db *gorm.DB, s Settings) (Settings, error) {
	s = s.normalized()
	if err := s.Validate(); err != nil {
		return Settings{}, err
	}
	if db == nil {
		return Settings{}, errors.New("database unavailable")
	}
	raw, err := json.Marshal(s)
	if err != nil {
		return Settings{}, err
	}
	// Pakai cast ?::jsonb eksplisit: lebih aman daripada mengandalkan GORM
	// mengirim json.RawMessage sebagai jsonb (driver bisa menganggapnya bytea).
	description := "Platform settings (admin panel)"
	if err := db.Exec(`
		INSERT INTO sys_settings (key, value, description, created_at, updated_at)
		VALUES (?, ?::jsonb, ?, NOW(), NOW())
		ON CONFLICT (key) DO UPDATE SET
			value       = EXCLUDED.value,
			description = EXCLUDED.description,
			updated_at  = NOW()
	`, Key, string(raw), description).Error; err != nil {
		return Settings{}, err
	}
	mu.Lock()
	current = s
	mu.Unlock()
	return s, nil
}

// Validate rejects values that would break the money domain.
func (s Settings) Validate() error {
	for _, n := range []int{s.AIFreeDailyChatLimit, s.AIProDailyChatLimit, s.AIFreeDailyApplyLimit, s.AIProDailyApplyLimit, s.AIFreeDailyDigestLimit, s.AIProDailyDigestLimit} {
		if n < 0 || n > 10000 {
			return errors.New("Kuota AI harian harus antara 0 dan 10.000.")
		}
	}
	if s.AIMaxPromptChars < 0 || s.AIMaxPromptChars > 10000 || s.AIVisionDigestMaxImagesPerEpisode < 0 || s.AIVisionDigestMaxImagesPerEpisode > 15 || s.AIMaxOutputTokens < 0 || s.AIMaxOutputTokens > 16000 {
		return errors.New("Batas sumber daya AI tidak valid. Prompt maksimal 10.000 karakter, 15 gambar, dan 16.000 token output.")
	}
	if s.CoinToIDRRate <= 0 {
		return errors.New("coin_to_idr_rate harus lebih dari 0")
	}
	if s.MinWithdrawalIDR < 0 {
		return errors.New("min_withdrawal_idr tidak boleh negatif")
	}
	if s.PlatformFeePercent < 0 || s.PlatformFeePercent > 100 {
		return errors.New("platform_fee_percent harus antara 0 dan 100")
	}
	if s.MaxTipsPerDay < 1 {
		return errors.New("max_tips_per_day minimal 1")
	}
	if s.MaxImageMB < 1 || s.MaxImageMB > 50 {
		return errors.New("max_image_mb harus antara 1 dan 50")
	}
	if s.MaxAudioMB < 1 || s.MaxAudioMB > 100 {
		return errors.New("max_audio_mb harus antara 1 dan 100")
	}
	if s.ImageMaxEdge < 600 || s.ImageMaxEdge > 6000 {
		return errors.New("image_max_edge harus antara 600 dan 6000")
	}
	if s.ImageJPEGQuality < 60 || s.ImageJPEGQuality > 100 {
		return errors.New("image_jpeg_quality harus antara 60 dan 100")
	}
	if s.AudioMaxSeconds < 10 || s.AudioMaxSeconds > 3600 {
		return errors.New("audio_max_seconds harus antara 10 dan 3600")
	}
	if s.AudioBitrateKbps < 32 || s.AudioBitrateKbps > 320 {
		return errors.New("audio_bitrate_kbps harus antara 32 dan 320")
	}
	for _, pkg := range s.CoinPackages {
		if strings.TrimSpace(pkg.ID) == "" || strings.TrimSpace(pkg.Name) == "" {
			return errors.New("setiap paket koin wajib memiliki id dan nama")
		}
		if pkg.Coins < 1 || pkg.Bonus < 0 || pkg.PriceIDR < 1000 {
			return errors.New("paket koin harus memiliki koin >= 1, bonus >= 0, dan harga minimal Rp 1.000")
		}
	}
	for _, pkg := range s.AuthorProPackages {
		if strings.TrimSpace(pkg.ID) == "" || strings.TrimSpace(pkg.Name) == "" {
			return errors.New("setiap paket Author Pro wajib memiliki id dan nama")
		}
		if pkg.DurationDays < 1 || pkg.PriceIDR < 1000 {
			return errors.New("paket Author Pro harus memiliki durasi >= 1 hari dan harga minimal Rp 1.000")
		}
	}
	return nil
}

// Media returns the runtime media policy used by pkg/media before anything is
// written to R2.
func (s Settings) Media() media.Policy {
	return media.Policy{
		MaxImageBytes:         int64(s.MaxImageMB) << 20,
		MaxAudioBytes:         int64(s.MaxAudioMB) << 20,
		MaxEdge:               s.ImageMaxEdge,
		JPEGQuality:           s.ImageJPEGQuality,
		PassThroughUnderBytes: media.DefaultPolicy().PassThroughUnderBytes,
		MaxAudioSeconds:       s.AudioMaxSeconds,
		AudioBitrateKbps:      s.AudioBitrateKbps,
		CompressEnabled:       s.CompressEnabled(),
	}
}

// MediaPolicy returns the policy under the currently cached settings.
func MediaPolicy() media.Policy { return Current().Media() }

// MinWithdrawalCoins converts the IDR minimum to whole coins at the current
// exchange rate.
func (s Settings) MinWithdrawalCoins() int {
	if s.CoinToIDRRate <= 0 {
		return 0
	}
	coins := int(math.Ceil(float64(s.MinWithdrawalIDR) / s.CoinToIDRRate))
	if coins < 1 {
		coins = 1
	}
	return coins
}

// RoyaltyPercent is the share of an unlock credited to the author. Author kini
// dikredit penuh; potongan platform diambil saat penarikan (WithdrawalFeePercent).
func (s Settings) RoyaltyPercent() int { return 100 }

// WithdrawalFeePercent is the platform cut taken when an author cashes out.
// Author Pro tidak dipotong; PlatformFeePercent tetap satu-satunya angka yang
// diatur admin untuk author gratis.
func (s Settings) WithdrawalFeePercent(authorPro bool) float64 {
	if authorPro {
		return 0
	}
	return s.PlatformFeePercent
}

// RoyaltyPercent returns the author share under the cached settings.
func RoyaltyPercent() int { return Current().RoyaltyPercent() }

// normalized repairs partial or legacy documents field by field. Rows saved
// before the media fields existed deserialize to zeros, so every media value
// falls back to its default instead of disabling the pipeline.
func (s Settings) normalized() Settings {
	s.ExternalTrustedDomains = NormalizeExternalDomains(s.ExternalTrustedDomains)
	s.ExternalBlockedDomains = NormalizeExternalDomains(s.ExternalBlockedDomains)
	s.ExternalShortenerDomains = NormalizeExternalDomains(s.ExternalShortenerDomains)
	d := Defaults()
	if s.CoinToIDRRate <= 0 {
		s.CoinToIDRRate = d.CoinToIDRRate
	}
	if s.MinWithdrawalIDR < 0 {
		s.MinWithdrawalIDR = d.MinWithdrawalIDR
	}
	if s.PlatformFeePercent < 0 || s.PlatformFeePercent > 100 {
		s.PlatformFeePercent = d.PlatformFeePercent
	}
	if s.MaxTipsPerDay < 1 {
		s.MaxTipsPerDay = d.MaxTipsPerDay
	}
	if s.MaxImageMB < 1 || s.MaxImageMB > 50 {
		s.MaxImageMB = d.MaxImageMB
	}
	if s.MaxAudioMB < 1 || s.MaxAudioMB > 100 {
		s.MaxAudioMB = d.MaxAudioMB
	}
	if s.ImageMaxEdge < 600 || s.ImageMaxEdge > 6000 {
		s.ImageMaxEdge = d.ImageMaxEdge
	}
	if s.ImageJPEGQuality < 60 || s.ImageJPEGQuality > 100 {
		s.ImageJPEGQuality = d.ImageJPEGQuality
	}
	if s.AudioMaxSeconds < 10 || s.AudioMaxSeconds > 3600 {
		s.AudioMaxSeconds = d.AudioMaxSeconds
	}
	if s.AudioBitrateKbps < 32 || s.AudioBitrateKbps > 320 {
		s.AudioBitrateKbps = d.AudioBitrateKbps
	}
	// Kunci media_compress belum ada di baris lama: nil berarti "belum dipilih",
	// dan default-nya ON, bukan false.
	if s.MediaCompress == nil {
		s.MediaCompress = d.MediaCompress
	}
	if len(s.CoinPackages) == 0 {
		s.CoinPackages = d.CoinPackages
	}
	if len(s.AuthorProPackages) == 0 {
		s.AuthorProPackages = d.AuthorProPackages
	} else {
		// Pastikan paket Lifetime selalu tersedia bila dokumen lama belum punya
		hasLifetime := false
		for i := range s.AuthorProPackages {
			if s.AuthorProPackages[i].ID == "pro_lifetime" || s.AuthorProPackages[i].IsLifetime || s.AuthorProPackages[i].DurationDays >= 3650 {
				s.AuthorProPackages[i].IsLifetime = true
				if s.AuthorProPackages[i].DurationDays < 3650 {
					s.AuthorProPackages[i].DurationDays = 36500
				}
				hasLifetime = true
			} else if s.AuthorProPackages[i].MonthlyEquivalentIDR <= 0 && s.AuthorProPackages[i].DurationDays > 0 {
				s.AuthorProPackages[i].MonthlyEquivalentIDR = (s.AuthorProPackages[i].PriceIDR * 30) / s.AuthorProPackages[i].DurationDays
			}
		}
		if !hasLifetime {
			s.AuthorProPackages = append(s.AuthorProPackages, AuthorProPackage{
				ID:                   "pro_lifetime",
				Name:                 "Author Pro Lifetime (Selamanya)",
				DurationDays:         36500,
				PriceIDR:             499000,
				MonthlyEquivalentIDR: 0,
				Badge:                "LIFETIME • SEKALI BAYAR SELAMANYA",
				IsLifetime:           true,
			})
		}
	}
	return s
}

// String implements fmt.Stringer for logging without leaking admin input.
func (s Settings) String() string {
	return fmt.Sprintf(
		"settings{rate=%.2f min_idr=%d fee=%.2f max_tips=%d maintenance=%t media{img=%dMB audio=%dMB edge=%d q=%d dur=%ds br=%dkbps compress=%t}}",
		s.CoinToIDRRate, s.MinWithdrawalIDR, s.PlatformFeePercent, s.MaxTipsPerDay, s.MaintenanceMode,
		s.MaxImageMB, s.MaxAudioMB, s.ImageMaxEdge, s.ImageJPEGQuality, s.AudioMaxSeconds, s.AudioBitrateKbps, s.CompressEnabled())
}
