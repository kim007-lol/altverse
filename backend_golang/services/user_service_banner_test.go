package services

import (
	"testing"
	"time"

	"aureader/backend/models"
	"aureader/backend/repositories"

	"gorm.io/gorm"
)

type bannerTestUserRepo struct {
	repositories.UserRepository
	users map[uint64]*models.User
}

func (r *bannerTestUserRepo) FindByID(id uint64) (*models.User, error) {
	u, ok := r.users[id]
	if !ok {
		return nil, gorm.ErrRecordNotFound
	}
	cp := *u
	return &cp, nil
}

func (r *bannerTestUserRepo) UpdateColumns(userID uint64, values map[string]any) error {
	u, ok := r.users[userID]
	if !ok {
		return gorm.ErrRecordNotFound
	}
	if v, ok := values["banner_url"]; ok {
		switch tv := v.(type) {
		case nil:
			u.BannerURL = nil
		case *string:
			if tv == nil {
				u.BannerURL = nil
			} else {
				s := *tv
				u.BannerURL = &s
			}
		case string:
			s := tv
			u.BannerURL = &s
		}
	}
	return nil
}

type bannerTestRoleRepo struct {
	rows map[uint64]map[string]*models.UserRoleProfile
}

func newBannerTestRoleRepo() *bannerTestRoleRepo {
	return &bannerTestRoleRepo{rows: map[uint64]map[string]*models.UserRoleProfile{}}
}

func (r *bannerTestRoleRepo) Find(userID uint64, role string) (*models.UserRoleProfile, error) {
	if byRole, ok := r.rows[userID]; ok {
		if p, ok := byRole[role]; ok {
			cp := *p
			return &cp, nil
		}
	}
	return nil, nil
}

func (r *bannerTestRoleRepo) FindAll(userID uint64) ([]models.UserRoleProfile, error) {
	var out []models.UserRoleProfile
	for _, p := range r.rows[userID] {
		out = append(out, *p)
	}
	return out, nil
}

func (r *bannerTestRoleRepo) Upsert(userID uint64, role string, values map[string]any) error {
	if r.rows[userID] == nil {
		r.rows[userID] = map[string]*models.UserRoleProfile{}
	}
	p := r.rows[userID][role]
	if p == nil {
		p = &models.UserRoleProfile{UserID: userID, Role: role}
		r.rows[userID][role] = p
	}
	if v, ok := values["banner_url"]; ok {
		switch tv := v.(type) {
		case nil:
			p.BannerURL = nil
		case *string:
			if tv == nil {
				p.BannerURL = nil
			} else {
				s := *tv
				p.BannerURL = &s
			}
		case string:
			s := tv
			p.BannerURL = &s
		}
	}
	if v, ok := values["display_name"].(string); ok {
		s := v
		p.DisplayName = &s
	}
	if v, ok := values["pen_name"].(string); ok {
		s := v
		p.PenName = &s
	}
	return nil
}

func (r *bannerTestRoleRepo) HasAuthorProfile(userID uint64) (bool, error) {
	_, ok := r.rows[userID][models.RoleAuthor]
	return ok, nil
}

func TestBannerEligibilityRules(t *testing.T) {
	if CanCustomizeReaderBanner(1) || CanCustomizeReaderBanner(4) {
		t.Fatal("reader below level 5 must be locked")
	}
	if !CanCustomizeReaderBanner(5) || !CanCustomizeReaderBanner(12) {
		t.Fatal("reader level 5+ must be unlocked")
	}
	if CanCustomizeAuthorBanner("bronze", false) {
		t.Fatal("bronze author without Author Pro must be locked")
	}
	if !CanCustomizeAuthorBanner("bronze", true) {
		t.Fatal("bronze author WITH Author Pro must be unlocked")
	}
	if !CanCustomizeAuthorBanner("silver", false) {
		t.Fatal("silver author without Author Pro must be unlocked")
	}
	if !CanCustomizeAuthorBanner("popular", false) {
		t.Fatal("popular author must be unlocked")
	}
}

func TestSetBannerForRoleIsolationAndGates(t *testing.T) {
	future := time.Now().Add(24 * time.Hour)
	past := time.Now().Add(-24 * time.Hour)

	userRepo := &bannerTestUserRepo{
		users: map[uint64]*models.User{
			1: {ID: 1, Name: "Newbie", Role: models.RoleReader, Level: 2, ExpPoints: 150, AuthorTier: "bronze"},
			2: {ID: 2, Name: "Dual Pro", PenName: strPtr("Pen Pro"), Role: models.RoleAuthor, Level: 6, ExpPoints: 1500, AuthorTier: "bronze", AuthorProUntil: &future},
			3: {ID: 3, Name: "Bronze Expired", PenName: strPtr("Old Pen"), Role: models.RoleAuthor, Level: 1, ExpPoints: 10, AuthorTier: "bronze", AuthorProUntil: &past, BannerURL: strPtr("https://img.example/old.jpg")},
			4: {ID: 4, Name: "Silver Creator", PenName: strPtr("Silver Pen"), Role: models.RoleAuthor, Level: 1, ExpPoints: 0, AuthorTier: "silver"},
		},
	}
	roleRepo := newBannerTestRoleRepo()
	_ = roleRepo.Upsert(2, models.RoleAuthor, map[string]any{"pen_name": "Pen Pro"})
	_ = roleRepo.Upsert(2, models.RoleReader, map[string]any{"display_name": "Dual Pro"})
	_ = roleRepo.Upsert(3, models.RoleAuthor, map[string]any{"pen_name": "Old Pen", "banner_url": "https://img.example/old.jpg"})

	svc := NewUserService(userRepo, WithUserRoleProfiles(roleRepo))

	// 1. Reader level 2 cannot upload reader banner
	if err := svc.SetBannerForRole(1, models.RoleReader, strPtr("https://img.example/r.jpg")); err == nil {
		t.Fatal("expected error for reader level 2")
	}
	// 2. Pure reader cannot upload author banner
	if err := svc.SetBannerForRole(1, models.RoleAuthor, strPtr("https://img.example/a.jpg")); err == nil {
		t.Fatal("expected error for pure reader targeting author banner")
	}

	// 3. Dual-role user (active author, Author Pro + Reader Lv 6) can set SEPARATE banners for author & reader
	if err := svc.SetBannerForRole(2, models.RoleAuthor, strPtr("https://img.example/author-banner.jpg")); err != nil {
		t.Fatalf("author banner upload failed: %v", err)
	}
	if err := svc.SetBannerForRole(2, models.RoleReader, strPtr("https://img.example/reader-banner.jpg")); err != nil {
		t.Fatalf("reader banner upload failed: %v", err)
	}

	authorProf, _ := roleRepo.Find(2, models.RoleAuthor)
	readerProf, _ := roleRepo.Find(2, models.RoleReader)
	if authorProf == nil || authorProf.BannerURL == nil || *authorProf.BannerURL != "https://img.example/author-banner.jpg" {
		t.Fatalf("author banner mismatch: %+v", authorProf)
	}
	if readerProf == nil || readerProf.BannerURL == nil || *readerProf.BannerURL != "https://img.example/reader-banner.jpg" {
		t.Fatalf("reader banner mismatch: %+v", readerProf)
	}
	// usr_users.banner_url must remain synced ONLY with active role (author), NOT overwritten by reader banner edit!
	if userRepo.users[2].BannerURL == nil || *userRepo.users[2].BannerURL != "https://img.example/author-banner.jpg" {
		t.Fatalf("active role usr_users.banner_url leaked: %v", userRepo.users[2].BannerURL)
	}

	// 4. Expired Bronze Author cannot upload new banner, but CAN still delete old banner
	if err := svc.SetBannerForRole(3, models.RoleAuthor, strPtr("https://img.example/new.jpg")); err == nil {
		t.Fatal("expected error for bronze author with expired pro")
	}
	if err := svc.SetBannerForRole(3, models.RoleAuthor, nil); err != nil {
		t.Fatalf("deleting existing banner must always succeed even when locked: %v", err)
	}
	prof3, _ := roleRepo.Find(3, models.RoleAuthor)
	if prof3.BannerURL != nil {
		t.Fatalf("expected nil banner after delete, got %v", *prof3.BannerURL)
	}

	// 5. Silver Author without Pro CAN upload author banner, cannot upload reader banner (Lv 1)
	if err := svc.SetBannerForRole(4, models.RoleAuthor, strPtr("https://img.example/silver.jpg")); err != nil {
		t.Fatalf("silver author banner should succeed: %v", err)
	}
	if err := svc.SetBannerForRole(4, models.RoleReader, strPtr("https://img.example/r4.jpg")); err == nil {
		t.Fatal("silver author at reader level 1 must NOT bypass reader level 5 gate")
	}

	// 6. GetProfile populates banner eligibility metadata accurately
	p2, err := svc.GetProfile(2)
	if err != nil {
		t.Fatalf("GetProfile(2) err: %v", err)
	}
	if !p2.IsAuthorProActive || !p2.CanCustomizeAuthorBanner || !p2.CanCustomizeReaderBanner || !p2.CanCustomizeBanner || p2.ReaderBannerMinLevel != 5 {
		t.Fatalf("unexpected banner meta on user 2: %+v", p2)
	}
}
