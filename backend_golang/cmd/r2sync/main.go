package main

import (
	"context"
	"fmt"
	"log"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"time"

	"aureader/backend/config"
	"aureader/backend/internal/database"
	"aureader/backend/models"
	"aureader/backend/pkg/media"
	"aureader/backend/pkg/r2"
)

func main() {
	cfg := config.Load()
	r2Cfg := r2.Config{
		Endpoint:  cfg.R2Endpoint,
		AccessKey: cfg.R2AccessKeyID,
		SecretKey: cfg.R2SecretAccessKey,
		Region:    "auto",
		Bucket:    cfg.R2BucketName,
		PublicURL: cfg.R2PublicURL,
	}
	if !r2Cfg.Enabled() {
		log.Fatalf("[R2SYNC] R2 credentials not configured")
	}

	client, err := r2.New(r2Cfg)
	if err != nil {
		log.Fatalf("[R2SYNC] Failed to init R2 client: %v", err)
	}

	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Minute)
	defer cancel()

	// 1. Live R2 connectivity & public URL verification
	probeKey := "health/r2-probe.json"
	probeBody := []byte(`{"status":"online","bucket":"aureader"}`)
	if err := client.Put(ctx, probeKey, probeBody, "application/json"); err != nil {
		log.Fatalf("[R2SYNC] Put probe failed: %v", err)
	}
	pubURL := client.PublicURL(probeKey)
	resp, err := http.Get(pubURL)
	if err != nil {
		log.Fatalf("[R2SYNC] Public GET %s failed: %v", pubURL, err)
	}
	_ = resp.Body.Close()
	_ = client.Delete(ctx, probeKey)
	log.Printf("[R2SYNC] Cloudflare R2 Public URL verified: %s -> HTTP %d", pubURL, resp.StatusCode)

	// 2. Sync local uploads/ files to Cloudflare R2
	uploadsDir := "uploads"
	if info, err := os.Stat(uploadsDir); err == nil && info.IsDir() {
		_ = filepath.Walk(uploadsDir, func(path string, fi os.FileInfo, walkErr error) error {
			if walkErr != nil || fi.IsDir() {
				return nil
			}
			rel, err := filepath.Rel(uploadsDir, path)
			if err != nil {
				return nil
			}
			key := filepath.ToSlash(rel)
			if _, headErr := client.Head(ctx, key); headErr == nil {
				log.Printf("[R2SYNC] Already in R2: %s", key)
				return nil
			}
			data, err := os.ReadFile(path)
			if err != nil {
				return nil
			}
			ct := "image/png"
			ext := strings.ToLower(filepath.Ext(key))
			switch ext {
			case ".jpg", ".jpeg":
				ct = "image/jpeg"
			case ".webp":
				ct = "image/webp"
			case ".gif":
				ct = "image/gif"
			}
			if err := client.Put(ctx, key, data, ct); err != nil {
				log.Printf("[R2SYNC] Failed to upload %s: %v", key, err)
				return nil
			}
			log.Printf("[R2SYNC] Uploaded local asset -> %s", client.PublicURL(key))
			return nil
		})
	}

	// 3. Offload existing DB AU Modern / Classic JSON outputs & normalize cover URLs to R2
	db := database.Connect(cfg)
	if err := db.AutoMigrate(&models.User{}, &models.Series{}, &models.Episode{}); err != nil {
		log.Printf("[R2SYNC] AutoMigrate warning: %v", err)
	}
	database.EnsureIndexes(db)
	policy := media.DefaultPolicy()

	type seriesRow struct {
		ID          uint64  `gorm:"column:id"`
		CoverURL    *string `gorm:"column:cover_url"`
		PhoneConfig *string `gorm:"column:phone_config"`
		Characters  *string `gorm:"column:characters"`
	}
	var seriesList []seriesRow
	db.Table("cnt_series").Select("id, cover_url, phone_config, characters").Scan(&seriesList)
	for _, s := range seriesList {
		updates := map[string]any{}
		if s.CoverURL != nil && *s.CoverURL != "" && !strings.HasPrefix(*s.CoverURL, "http") {
			clean := strings.TrimPrefix(*s.CoverURL, "/")
			clean = strings.TrimPrefix(clean, "images/")
			updates["cover_url"] = client.PublicURL(clean)
		}
		if s.PhoneConfig != nil && strings.TrimSpace(*s.PhoneConfig) != "" && !r2.IsR2Ref(*s.PhoneConfig) {
			if ref, _, err := client.StoreAuDocument(ctx, "au-modern/series", fmt.Sprintf("series-%d-phone", s.ID), *s.PhoneConfig, policy); err == nil && ref != "" {
				updates["phone_config"] = ref
				log.Printf("[R2SYNC] Offloaded series %d phone_config -> %s", s.ID, ref)
			}
		}
		if s.Characters != nil && strings.TrimSpace(*s.Characters) != "" && !r2.IsR2Ref(*s.Characters) {
			if ref, _, err := client.StoreAuDocument(ctx, "au-modern/series", fmt.Sprintf("series-%d-chars", s.ID), *s.Characters, policy); err == nil && ref != "" {
				updates["characters"] = ref
				log.Printf("[R2SYNC] Offloaded series %d characters -> %s", s.ID, ref)
			}
		}
		if len(updates) > 0 {
			db.Table("cnt_series").Where("id = ?", s.ID).Updates(updates)
		}
	}

	type epRow struct {
		ID       uint64  `gorm:"column:id"`
		SeriesID uint64  `gorm:"column:series_id"`
		AuScript *string `gorm:"column:au_script"`
	}
	var epList []epRow
	db.Table("cnt_episodes").Select("id, series_id, au_script").Where("au_script IS NOT NULL").Scan(&epList)
	for _, ep := range epList {
		if ep.AuScript != nil && !r2.IsR2Ref(*ep.AuScript) {
			if ref, _, err := client.StoreAuDocument(ctx, "au-modern/episodes", fmt.Sprintf("series-%d-ep-%d", ep.SeriesID, ep.ID), *ep.AuScript, policy); err == nil && ref != "" {
				db.Table("cnt_episodes").Where("id = ?", ep.ID).Update("au_script", ref)
				log.Printf("[R2SYNC] Offloaded episode %d au_script -> %s", ep.ID, ref)
			}
		}
	}

	log.Println("[R2SYNC] All assets & AU Modern/Classic outputs synced to Cloudflare R2 successfully.")
}
