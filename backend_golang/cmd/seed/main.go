package main

import (
	"fmt"
	"log"
	"os"
	"time"

	"aureader/backend/config"
	"aureader/backend/internal/database"
	"aureader/backend/services"

	"github.com/joho/godotenv"
	"golang.org/x/crypto/bcrypt"
	"gorm.io/gorm"
)

// Seeder idempoten: aman dijalankan berulang kali.
//   - Admin user di-upsert berdasarkan email.
//   - Misi di-upsert berdasarkan condition_type (satu misi per kode activity).
//   - Badge di-upsert berdasarkan slug.
//   - Season aktif dibuat hanya jika belum ada season aktif.
func main() {
	// .env ada di root backend_golang; jalur relatifnya beda tergantung cwd,
	// jadi coba keduanya sebelum jatuh ke OS env.
	for _, p := range []string{".env", "../../.env"} {
		if err := godotenv.Load(p); err == nil {
			break
		}
	}

	// Validasi kode misi/badge sebelum menyentuh database: salah ketik
	// condition_type membuat misi mustahil selesai / badge tidak pernah terbit.
	if err := validateSeedData(missionSeeds, badgeSeeds); err != nil {
		log.Fatalf("[seed] data seed tidak valid: %v", err)
	}

	cfg := config.Load()
	db := database.Connect(cfg)

	if err := seedAdmin(db); err != nil {
		log.Fatalf("[seed] admin: %v", err)
	}
	if err := seedMissions(db); err != nil {
		log.Fatalf("[seed] missions: %v", err)
	}
	if err := seedBadges(db); err != nil {
		log.Fatalf("[seed] badges: %v", err)
	}
	if err := seedSeason(db); err != nil {
		log.Fatalf("[seed] season: %v", err)
	}

	fmt.Println("[seed] Selesai. Semua data gamifikasi siap dipakai.")
}

func seedAdmin(db *gorm.DB) error {
	name := envOr("ADMIN_NAME", "Super Admin")
	email := envOr("ADMIN_EMAIL", "admin@aureader.com")
	password := envOr("ADMIN_PASSWORD", "Admin@1234")

	hash, err := bcrypt.GenerateFromPassword([]byte(password), 12)
	if err != nil {
		return fmt.Errorf("bcrypt: %w", err)
	}

	sql := `
		INSERT INTO usr_users (name, email, password, role, level, exp_points, coins, author_tier, theme_preference, created_at, updated_at)
		VALUES (?, ?, ?, 'admin', 1, 0, 0, 'bronze', 'light', NOW(), NOW())
		ON CONFLICT (email) DO UPDATE SET
			name     = EXCLUDED.name,
			password = EXCLUDED.password,
			role     = 'admin'
	`
	if err := db.Exec(sql, name, email, string(hash)).Error; err != nil {
		return fmt.Errorf("insert admin: %w", err)
	}

	fmt.Printf("[seed] Admin user siap:\n  email   : %s\n  password: %s\n", email, password)
	return nil
}

type missionSeed struct {
	title       string
	description string
	missionType string
	condition   string
	target      int
	xp          int
	coins       int
}

// condition wajib sama dengan kode di services.activityMissionMap agar progres
// bisa dilacak otomatis.
var missionSeeds = []missionSeed{
	{"Login Harian", "Masuk ke aplikasi hari ini.", "daily", "daily_login", 1, 10, 5},
	{"Pembaca Rajin", "Baca 5 episode hari ini.", "daily", "daily_read_5", 5, 20, 10},
	{"Komentator Aktif", "Tinggalkan 3 komentar hari ini.", "daily", "daily_comment_3", 3, 15, 5},
	{"Suka Mendukung", "Sukai 5 episode hari ini.", "daily", "daily_like_5", 5, 10, 5},
	{"Pembaca Mingguan", "Baca 25 episode minggu ini.", "weekly", "weekly_read_25", 25, 60, 30},
	{"Diskusi Mingguan", "Tinggalkan 15 komentar minggu ini.", "weekly", "weekly_comment_15", 15, 40, 25},
	{"Jaringan Sosial", "Ikuti 5 author minggu ini.", "weekly", "weekly_follow_5", 5, 30, 20},
	{"Kolektor", "Tandai 5 series minggu ini.", "weekly", "weekly_bookmark_5", 5, 25, 15},
}

func seedMissions(db *gorm.DB) error {
	created, updated := 0, 0

	for _, m := range missionSeeds {
		res := db.Exec(`
			UPDATE gam_missions
			SET title = ?, description = ?, type = ?::gam_mission_type,
			    xp_reward = ?, coin_reward = ?, condition_value = ?, updated_at = NOW()
			WHERE condition_type = ?
		`, m.title, m.description, m.missionType, m.xp, m.coins, m.target, m.condition)
		if res.Error != nil {
			return fmt.Errorf("update mission %s: %w", m.condition, res.Error)
		}
		if res.RowsAffected > 0 {
			updated++
			continue
		}

		ins := db.Exec(`
			INSERT INTO gam_missions
				(title, description, type, xp_reward, coin_reward, condition_type, condition_value, is_active, created_at, updated_at)
			VALUES (?, ?, ?::gam_mission_type, ?, ?, ?, ?, TRUE, NOW(), NOW())
		`, m.title, m.description, m.missionType, m.xp, m.coins, m.condition, m.target)
		if ins.Error != nil {
			return fmt.Errorf("insert mission %s: %w", m.condition, ins.Error)
		}
		created++
	}

	fmt.Printf("[seed] Misi: %d dibuat, %d diperbarui (total %d).\n", created, updated, len(missionSeeds))
	return nil
}

type badgeSeed struct {
	name        string
	slug        string
	description string
	condition   string
	value       int
}

// condition hanya boleh salah satu yang dievaluasi badge_service.go:
// followers_count, follows_count, episodes_read, coins_spent.
var badgeSeeds = []badgeSeed{
	{"Penggemar Pertama", "first-fan", "Mendapatkan follower pertamanya.", "followers_count", 1},
	{"Penulis Populer", "popular-author", "Dikuti oleh 50 pembaca.", "followers_count", 50},
	{"Bintang Platform", "rising-star", "Dikuti oleh 500 pembaca.", "followers_count", 500},
	{"Pembaca Pertama", "first-read", "Menyelesaikan episode pertamanya.", "episodes_read", 1},
	{"Pembaca Setia", "avid-reader", "Menyelesaikan 50 episode.", "episodes_read", 50},
	{"Kutu Buku", "bookworm", "Menyelesaikan 200 episode.", "episodes_read", 200},
	{"Pendukung", "patron", "Menghabiskan 100 coin untuk dukungan.", "coins_spent", 100},
	{"Sultan Dukungan", "big-spender", "Menghabiskan 1.000 coin untuk dukungan.", "coins_spent", 1000},
	{"Sosialita", "social-butterfly", "Mengikuti 10 author.", "follows_count", 10},
}

// validateSeedData memastikan setiap condition_type yang ditanam benar-benar
// dievaluasi oleh service terkait. Tanpa ini, salah ketik kode hanya terlihat
// sebagai misi yang progresnya tidak pernah naik.
func validateSeedData(missions []missionSeed, badges []badgeSeed) error {
	for _, m := range missions {
		if !services.IsKnownMissionCode(m.condition) {
			return fmt.Errorf("misi %q memakai condition_type %q yang tidak dilacak activityMissionMap", m.title, m.condition)
		}
	}
	for _, b := range badges {
		if !services.IsKnownBadgeCondition(b.condition) {
			return fmt.Errorf("badge %q memakai condition_type %q yang tidak dievaluasi badge service", b.slug, b.condition)
		}
	}
	return nil
}

func seedBadges(db *gorm.DB) error {
	for _, b := range badgeSeeds {
		err := db.Exec(`
			INSERT INTO gam_badges (name, slug, description, condition_type, condition_value, created_at)
			VALUES (?, ?, ?, ?, ?, NOW())
			ON CONFLICT (slug) DO UPDATE SET
				name            = EXCLUDED.name,
				description     = EXCLUDED.description,
				condition_type  = EXCLUDED.condition_type,
				condition_value = EXCLUDED.condition_value
		`, b.name, b.slug, b.description, b.condition, b.value).Error
		if err != nil {
			return fmt.Errorf("upsert badge %s: %w", b.slug, err)
		}
	}

	fmt.Printf("[seed] Badge: %d siap.\n", len(badgeSeeds))
	return nil
}

func seedSeason(db *gorm.DB) error {
	var active int64
	if err := db.Table("gam_seasons").Where("is_active = TRUE").Count(&active).Error; err != nil {
		return fmt.Errorf("count active seasons: %w", err)
	}
	if active > 0 {
		fmt.Println("[seed] Season aktif sudah ada, tidak membuat season baru.")
		return nil
	}

	var total int64
	if err := db.Table("gam_seasons").Count(&total).Error; err != nil {
		return fmt.Errorf("count seasons: %w", err)
	}

	now := time.Now()
	start := time.Date(now.Year(), now.Month(), now.Day(), 0, 0, 0, 0, now.Location())
	end := start.AddDate(0, 0, 30)
	name := fmt.Sprintf("Season %d", total+1)

	err := db.Exec(`
		INSERT INTO gam_seasons (name, start_date, end_date, is_active, created_at, updated_at)
		VALUES (?, ?::date, ?::date, TRUE, NOW(), NOW())
	`, name, dateOnly(start), dateOnly(end)).Error
	if err != nil {
		return fmt.Errorf("insert season: %w", err)
	}

	fmt.Printf("[seed] Season aktif dibuat: %s (%s s/d %s).\n", name, dateOnly(start), dateOnly(end))
	return nil
}

func envOr(key, fallback string) string {
	if v := os.Getenv(key); v != "" {
		return v
	}
	return fallback
}

func dateOnly(t time.Time) string {
	return t.Format("2006-01-02")
}
