package services

import (
	"sync"
	"time"

	"aureader/backend/models"
	"aureader/backend/repositories"
)

// definitionsTTL adalah umur cache definisi misi & badge.
//
// Kedua tabel itu hanya berubah lewat admin dan dibaca pada SETIAP aksi user
// (login, baca, like, komentar, follow, bookmark). Tanpa cache, satu like episode
// berarti dua query definisi yang isinya selalu sama. 30 detik membuat perubahan
// admin cepat tampak tanpa membebani database.
const definitionsTTL = 30 * time.Second

// definitionsCache menyimpan definisi misi dan badge yang sudah dibaca.
//
// Ini pembatas yang aman: cache tidak pernah dipakai untuk angka progres/user,
// hanya untuk "misi/badge apa yang ada". Harga yang dibayar adalah stale
// definitionsTTL: misi yang baru dibuat admin baru mulai menghitung progres
// pembaca dalam ≤30 detik, dan misi yang baru dinonaktifkan masih bisa diklaim
// sampai TTL itu lewat. Dua-duanya bukan jalur uang dan tidak merusak angka
// yang sudah tersimpan.
type definitionsCache struct {
	repo repositories.GamificationRepository

	mu       sync.RWMutex
	loadedAt time.Time
	missions []models.Mission
	misByCod map[string]*models.Mission
	misByID  map[uint64]*models.Mission
	badges   []models.Badge
}

// NewDefinitionsCache membuat cache definisi misi & badge. Satu instance dipakai
// bersama oleh MissionService dan BadgeService - dibuat di cmd/main dan
// diinjeksikan, supaya kedua evaluator melihat definisi yang sama dalam satu
// proses.
func NewDefinitionsCache(repo repositories.GamificationRepository) *definitionsCache {
	return &definitionsCache{repo: repo}
}

func (c *definitionsCache) fresh() bool {
	c.mu.RLock()
	defer c.mu.RUnlock()
	return !c.loadedAt.IsZero() && time.Since(c.loadedAt) < definitionsTTL
}

// load memastikan definisi terisi. Error dikembalikan supaya pemanggil boleh
// jatuh ke query langsung, bukan mengira tidak ada misi.
func (c *definitionsCache) load() error {
	if c.fresh() {
		return nil
	}
	c.mu.Lock()
	defer c.mu.Unlock()
	// Double-check: banyak goroutine bisa datang bersamaan saat cache kedaluwarsa.
	if !c.loadedAt.IsZero() && time.Since(c.loadedAt) < definitionsTTL {
		return nil
	}

	missions, err := c.repo.GetActiveMissions()
	if err != nil {
		return err
	}
	badges, err := c.repo.GetAllBadges()
	if err != nil {
		return err
	}

	byCode := make(map[string]*models.Mission, len(missions))
	byID := make(map[uint64]*models.Mission, len(missions))
	for i := range missions {
		m := &missions[i]
		if m.ConditionType != "" {
			byCode[m.ConditionType] = m
		}
		byID[m.ID] = m
	}

	c.missions = missions
	c.misByCod = byCode
	c.misByID = byID
	c.badges = badges
	c.loadedAt = time.Now()
	return nil
}

// missionByCode mengembalikan misi aktif dengan condition_type tertentu.
// Hanya membaca cache: kunci yang tidak ada adalah kasus normal (kode activity
// yang memang tidak punya misi), jadi menyegarkan cache saat miss akan membuat
// SETIAP aksi user membayar dua query. Pointer hasil adalah milik cache -
// pemanggil wajib memakainya read-only.
func (c *definitionsCache) missionByCode(code string) (*models.Mission, bool) {
	if err := c.load(); err != nil {
		return nil, false
	}
	c.mu.RLock()
	defer c.mu.RUnlock()
	m, ok := c.misByCod[code]
	return m, ok
}

// missionByID dipakai ClaimReward. Sama seperti missionByCode: satu baca cache,
// tanpa query definisi tambahan. Misi yang tidak ada di set aktif (termasuk
// yang baru dinonaktifkan admin) menghasilkan NotFound, persis seperti
// sebelumnya.
func (c *definitionsCache) missionByID(id uint64) (*models.Mission, bool) {
	if err := c.load(); err != nil {
		return nil, false
	}
	c.mu.RLock()
	defer c.mu.RUnlock()
	m, ok := c.misByID[id]
	return m, ok
}

// activeMissions mengembalikan slice definisi misi aktif. Slice-nya milik cache
// dan tidak boleh diubah pemanggil.
func (c *definitionsCache) activeMissions() ([]models.Mission, error) {
	if err := c.load(); err != nil {
		return nil, err
	}
	c.mu.RLock()
	defer c.mu.RUnlock()
	return c.missions, nil
}

// allBadges mengembalikan definisi badge. Sama seperti activeMissions: hasil
// dibaca, tidak ditulis.
func (c *definitionsCache) allBadges() ([]models.Badge, error) {
	if err := c.load(); err != nil {
		return nil, err
	}
	c.mu.RLock()
	defer c.mu.RUnlock()
	return c.badges, nil
}
