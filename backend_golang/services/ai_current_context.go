package services

import (
	"strings"

	"aureader/backend/models"
	"aureader/backend/pkg/aiauthor"
	"aureader/backend/repositories"
)

func aiEffectivePromptChars(value int) int {
	if value <= 0 {
		return 1500
	}
	return value
}

// The current draft is not part of the chronological earlier-episode ledger.
// Keep its source coverage and any confirmed recap explicit instead of silently
// discarding that recap when assembling a continuation request.
func aiCurrentContext(snap *repositories.AICanvasSnapshot, ex aiauthor.Extraction, recap *models.AIEpisodeMemory) map[string]any {
	hash := aiSourceFingerprint(snap, ex)
	kind := "studio_native"
	if snap.Episode.IsExternalLink() {
		kind = "external_link_digest"
	} else if snap.Series.AuType == "classic" && ex.Quality != "native" {
		kind = "classic_image_vision"
	}
	confirmed := ex.Empty || ex.Quality == "native"
	summary, tail := "", ""
	if confirmed {
		summary, tail = ex.Summary, ex.TailText
	}
	stale := recap != nil && recap.SourceHash != hash
	quality := ex.Quality
	if recap != nil && !stale && recap.Confirmed {
		summary, tail, quality, confirmed = recap.Summary, recap.TailText, recap.Quality, true
	}
	if ex.Quality == "native" && stale {
		stale = false
	}
	needs := !confirmed && !ex.Empty && (snap.Episode.IsExternalLink() || strings.TrimSpace(ex.Text) == "")
	reason := ""
	if needs {
		reason = "Isi gambar atau tautan pada episode ini belum dipelajari. Konfirmasikan ringkasannya agar AI dapat melanjutkan dengan tepat."
	} else if !confirmed && len(ex.ImageKeys) > 0 {
		reason = "AI membaca teks yang tersimpan, tetapi belum memahami semua gambar pada draf ini. Tambahkan ringkasan bila gambarnya memuat bagian penting cerita."
	}
	return map[string]any{"episode_id": snap.Episode.ID, "episode_number": snap.Episode.EpisodeNumber, "title": snap.Episode.Title, "source_hash": hash, "source_kind": kind, "quality": quality, "confirmed": confirmed, "stale": stale, "needs_recap": needs, "summary": summary, "tail_text": tail, "has_images": len(ex.ImageKeys) > 0, "reason": reason}
}
