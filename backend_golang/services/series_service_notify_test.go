package services

import (
	"errors"
	"strings"
	"sync"
	"testing"

	"aureader/backend/models"
	"aureader/backend/repositories"
)

type serFakeSeriesRepo struct {
	repositories.SeriesRepository
	mu    sync.Mutex
	items map[uint64]*models.Series
}

func (f *serFakeSeriesRepo) FindByID(id uint64) (*models.Series, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	s, ok := f.items[id]
	if !ok {
		return nil, errors.New("series tidak ditemukan")
	}
	copied := *s
	return &copied, nil
}

func (f *serFakeSeriesRepo) Update(series *models.Series) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	copied := *series
	f.items[series.ID] = &copied
	return nil
}

type serFakeUserRepo struct {
	repositories.UserRepository
	users map[uint64]*models.User
}

func (f *serFakeUserRepo) FindByID(id uint64) (*models.User, error) {
	u, ok := f.users[id]
	if !ok {
		return nil, errors.New("user tidak ada")
	}
	return u, nil
}

type serFakeRoleProfileRepo struct {
	repositories.RoleProfileRepository
	profiles map[string]*models.UserRoleProfile
}

func (f *serFakeRoleProfileRepo) Find(userID uint64, role string) (*models.UserRoleProfile, error) {
	key := role
	if p, ok := f.profiles[key]; ok && p.UserID == userID {
		return p, nil
	}
	return nil, errors.New("role profile tidak ada")
}

func TestSeriesPublishDraftFansOutNewSeriesExcludingAuthor(t *testing.T) {
	pen := "Pena Malam"
	seriesRepo := &serFakeSeriesRepo{
		items: map[uint64]*models.Series{
			10: {ID: 10, AuthorID: 42, Title: "Kabut Kota", Status: "draft"},
		},
	}
	userRepo := &serFakeUserRepo{
		users: map[uint64]*models.User{
			42: {ID: 42, Name: "Akun Biasa"},
		},
	}
	roleProfiles := &serFakeRoleProfileRepo{
		profiles: map[string]*models.UserRoleProfile{
			models.RoleAuthor: {UserID: 42, Role: models.RoleAuthor, PenName: &pen},
		},
	}
	notif := newEPFakeNotifSvc()
	followers := &epFakeFollowers{ids: []uint64{42, 7, 8}}

	svc := NewSeriesService(seriesRepo)
	svc.(SeriesNotificationWirer).SetNotificationFanout(notif, followers, userRepo, roleProfiles)

	ongoing := "ongoing"
	updated, err := svc.Update(10, 42, UpdateSeriesInput{Status: &ongoing})
	if err != nil {
		t.Fatalf("Update ongoing: %v", err)
	}
	if updated.Status != "ongoing" {
		t.Fatalf("status = %q, ingin ongoing", updated.Status)
	}

	notif.waitFor(t, 2)
	notif.expectSilence(t)

	gotUsers := map[uint64]bool{}
	for _, rec := range notif.snapshot() {
		if rec.ntype != "new_series" {
			t.Errorf("tipe = %q, ingin new_series", rec.ntype)
		}
		if rec.userID == 42 {
			t.Error("author tidak boleh menerima notifikasi new_series miliknya sendiri")
		}
		gotUsers[rec.userID] = true
		if !strings.Contains(rec.title, "Pena Malam") || !strings.Contains(rec.body, "Kabut Kota") {
			t.Errorf("title/body = (%q, %q), ingin memuat author dan judul series", rec.title, rec.body)
		}
		if rec.data["series_id"] != uint64(10) ||
			rec.data["author_id"] != uint64(42) ||
			rec.data["author_name"] != "Pena Malam" ||
			rec.data["action_url"] != "/series/10" {
			t.Errorf("data = %v, ingin series_id/author_id/author_name/action_url lengkap", rec.data)
		}
	}
	if !gotUsers[7] || !gotUsers[8] {
		t.Errorf("penerima = %v, ingin follower 7 dan 8", gotUsers)
	}

	// Update kedua dari ongoing -> completed tidak boleh memicu fan-out new_series ulang.
	completed := "completed"
	if _, err := svc.Update(10, 42, UpdateSeriesInput{Status: &completed}); err != nil {
		t.Fatalf("Update completed: %v", err)
	}
	notif.expectSilence(t)
}
