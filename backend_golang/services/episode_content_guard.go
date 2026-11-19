package services

import (
	"context"
	"encoding/json"

	"aureader/backend/errorhandler"
	"aureader/backend/models"
)

// scriptSceneCount menghitung adegan pada naskah AU Modern (flow.scenes dan
// checkpoints[].scenes). Dokumen tak terbaca dihitung 0.
func scriptSceneCount(raw string) int {
	var doc struct {
		Scenes []json.RawMessage `json:"scenes"`
		Flow   *struct {
			Scenes []json.RawMessage `json:"scenes"`
		} `json:"flow"`
		Checkpoints []struct {
			Scenes []json.RawMessage `json:"scenes"`
		} `json:"checkpoints"`
	}
	if json.Unmarshal([]byte(raw), &doc) != nil {
		return 0
	}
	n := len(doc.Scenes)
	if doc.Flow != nil {
		n += len(doc.Flow.Scenes)
	}
	for _, cp := range doc.Checkpoints {
		n += len(cp.Scenes)
	}
	return n
}

// ensureEpisodeHasContent menolak publish episode kosong (422).
func (s *episodeService) ensureEpisodeHasContent(series *models.Series, ep *models.Episode) error {
	if ep.IsExternalLink() {
		if series.AuType != "modern" || !ep.ExternalApproved() {
			return errorhandler.NewValidation("Tautan eksternal harus disetujui admin sebelum diterbitkan.")
		}
		return nil
	}
	if series.AuType == "modern" {
		hydrated := s.hydrateEpisode(ep)
		if hydrated.AuScript == nil || scriptSceneCount(*hydrated.AuScript) == 0 {
			return errorhandler.NewValidation("Episode AU Modern belum punya adegan tersimpan. Isi minimal 1 adegan lalu simpan studio sebelum menerbitkan.")
		}
		return nil
	}
	if s.classicChecker != nil {
		unrendered, checkErr := s.classicChecker.FindUnrenderedPanels(context.Background(), ep.ID)
		if checkErr != nil {
			return errorhandler.NewServiceUnavailable("Kesiapan panel belum dapat diperiksa. Silakan coba lagi.")
		}
		if len(unrendered) > 0 {
			return errorhandler.NewValidationWithDetails(
				"Semua panel AU Classic harus selesai dirender sebelum menerbitkan.",
				map[string]interface{}{"unrendered_panels": unrendered},
			)
		}
	}
	pages, err := s.episodeRepo.FindPagesByEpisodeID(ep.ID)
	if err == nil && len(pages) > 0 {
		return nil
	}
	return errorhandler.NewValidation("Episode AU Classic belum punya halaman. Buat slide di Studio Classic atau unggah minimal 1 foto sebelum menerbitkan.")
}
