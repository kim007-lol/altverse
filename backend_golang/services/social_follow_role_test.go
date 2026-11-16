package services

import (
	"errors"
	"net/http"
	"testing"

	"aureader/backend/config"
	"aureader/backend/errorhandler"
	"aureader/backend/models"
	"aureader/backend/repositories"

	"gorm.io/gorm"
)

type followFakeSocialRepo struct {
	repositories.SocialRepository
	pairs         map[[2]uint64]bool
	followCalls   int
	unfollowCalls int
}

func newFollowFakeSocialRepo() *followFakeSocialRepo {
	return &followFakeSocialRepo{pairs: map[[2]uint64]bool{}}
}

func (r *followFakeSocialRepo) Follow(followerID, followedID uint64) error {
	r.followCalls++
	r.pairs[[2]uint64{followerID, followedID}] = true
	return nil
}

func (r *followFakeSocialRepo) Unfollow(followerID, followedID uint64) error {
	r.unfollowCalls++
	delete(r.pairs, [2]uint64{followerID, followedID})
	return nil
}

func (r *followFakeSocialRepo) IsFollowing(followerID, followedID uint64) (bool, error) {
	return r.pairs[[2]uint64{followerID, followedID}], nil
}

func (r *followFakeSocialRepo) GetFollowers(userID uint64, page, perPage int) ([]models.Follow, int64, error) {
	return []models.Follow{{FollowerID: 10, FollowedID: userID}}, 1, nil
}

func (r *followFakeSocialRepo) GetFollowing(userID uint64, page, perPage int) ([]models.Follow, int64, error) {
	return []models.Follow{{FollowerID: userID, FollowedID: 20}}, 1, nil
}

type followFakeUserRepo struct {
	repositories.UserRepository
	users map[uint64]*models.User
}

func (r *followFakeUserRepo) FindByID(id uint64) (*models.User, error) {
	u, ok := r.users[id]
	if !ok {
		return nil, gorm.ErrRecordNotFound
	}
	cp := *u
	return &cp, nil
}

func (r *followFakeUserRepo) Update(user *models.User) error {
	cp := *user
	r.users[user.ID] = &cp
	return nil
}

func (r *followFakeUserRepo) UpdateColumns(id uint64, values map[string]any) error {
	u, ok := r.users[id]
	if !ok {
		return gorm.ErrRecordNotFound
	}
	if v, ok := values["name"].(string); ok {
		u.Name = v
	}
	if v, ok := values["pen_name"].(*string); ok {
		u.PenName = v
	}
	if v, ok := values["bio"].(*string); ok {
		u.Bio = v
	}
	if v, ok := values["username"].(*string); ok {
		u.Username = v
	}
	if v, ok := values["social_links"].(*string); ok {
		u.SocialLinks = v
	}
	if v, ok := values["avatar_url"].(string); ok {
		u.AvatarURL = &v
	}
	return nil
}

func (r *followFakeUserRepo) CreateRefreshToken(token *models.RefreshToken) error {
	return nil
}

type followFakeRoleProfileRepo struct {
	repositories.RoleProfileRepository
	authorIDs map[uint64]bool
	profiles  map[[2]any]*models.UserRoleProfile
}

func (r *followFakeRoleProfileRepo) HasAuthorProfile(userID uint64) (bool, error) {
	if r.profiles != nil {
		if _, ok := r.profiles[[2]any{userID, models.RoleAuthor}]; ok {
			return true, nil
		}
	}
	return r.authorIDs[userID], nil
}

func (r *followFakeRoleProfileRepo) Find(userID uint64, role string) (*models.UserRoleProfile, error) {
	if r.profiles == nil {
		return nil, nil
	}
	p, ok := r.profiles[[2]any{userID, role}]
	if !ok {
		return nil, nil
	}
	cp := *p
	return &cp, nil
}

func (r *followFakeRoleProfileRepo) Upsert(userID uint64, role string, values map[string]any) error {
	if r.profiles == nil {
		r.profiles = map[[2]any]*models.UserRoleProfile{}
	}
	key := [2]any{userID, role}
	p, ok := r.profiles[key]
	if !ok {
		p = &models.UserRoleProfile{UserID: userID, Role: role}
		r.profiles[key] = p
	}
	if v, ok := values["display_name"].(string); ok {
		p.DisplayName = &v
	}
	if v, ok := values["pen_name"].(string); ok {
		p.PenName = &v
	}
	if v, ok := values["bio"].(string); ok {
		p.Bio = &v
	}
	if v, ok := values["username"].(string); ok {
		p.Username = &v
	}
	if v, ok := values["social_links"].(string); ok {
		p.SocialLinks = &v
	}
	if v, ok := values["avatar_url"].(string); ok {
		p.AvatarURL = &v
	}
	if v, ok := values["banner_url"].(*string); ok {
		p.BannerURL = v
	} else if v, ok := values["banner_url"].(string); ok {
		p.BannerURL = &v
	}
	return nil
}

func assertAppStatus(t *testing.T, err error, wantStatus int) {
	t.Helper()
	if err == nil {
		t.Fatalf("expected error with status %d, got nil", wantStatus)
	}
	var appErr *errorhandler.AppError
	if !errors.As(err, &appErr) {
		t.Fatalf("expected *errorhandler.AppError, got %T (%v)", err, err)
	}
	if appErr.Code != wantStatus {
		t.Fatalf("status = %d, want %d (msg=%q)", appErr.Code, wantStatus, appErr.Message)
	}
}

func TestSocialFollowRoleEnforcement(t *testing.T) {
	userRepo := &followFakeUserRepo{
		users: map[uint64]*models.User{
			1: {ID: 1, Name: "Pure Reader", Role: models.RoleReader},
			2: {ID: 2, Name: "Another Reader", Role: models.RoleReader},
			3: {ID: 3, Name: "Active Author", Role: models.RoleAuthor},
			4: {ID: 4, Name: "Author Browsing As Reader", Role: models.RoleReader},
			5: {ID: 5, Name: "Second Author", Role: models.RoleAuthor},
			6: {ID: 6, Name: "Platform Admin", Role: models.RoleAdmin},
		},
	}
	roleProfiles := &followFakeRoleProfileRepo{
		authorIDs: map[uint64]bool{
			3: true,
			4: true, // dual-role creator temporarily switched into reader mode
			5: true,
		},
	}

	t.Run("reader follows active author succeeds", func(t *testing.T) {
		repo := newFollowFakeSocialRepo()
		svc := NewSocialService(repo, WithFollowUsers(userRepo, roleProfiles))

		if err := svc.Follow(1, 3); err != nil {
			t.Fatalf("Follow(reader->author) err = %v", err)
		}
		if !repo.pairs[[2]uint64{1, 3}] {
			t.Fatal("expected follow pair (1, 3) stored")
		}
	})

	t.Run("reader follows dual-role author in reader mode succeeds", func(t *testing.T) {
		repo := newFollowFakeSocialRepo()
		svc := NewSocialService(repo, WithFollowUsers(userRepo, roleProfiles))

		following, err := svc.ToggleFollow(1, 4)
		if err != nil || !following {
			t.Fatalf("ToggleFollow(reader->dualAuthor) = (%v, %v), want (true, nil)", following, err)
		}
	})

	t.Run("reader cannot follow pure reader", func(t *testing.T) {
		repo := newFollowFakeSocialRepo()
		svc := NewSocialService(repo, WithFollowUsers(userRepo, roleProfiles))

		assertAppStatus(t, svc.Follow(1, 2), http.StatusBadRequest)
		following, err := svc.ToggleFollow(1, 2)
		if following {
			t.Fatal("expected following=false when rejected")
		}
		assertAppStatus(t, err, http.StatusBadRequest)
		if repo.followCalls != 0 {
			t.Fatalf("expected 0 repo Follow calls, got %d", repo.followCalls)
		}
	})

	t.Run("reader cannot follow admin", func(t *testing.T) {
		repo := newFollowFakeSocialRepo()
		svc := NewSocialService(repo, WithFollowUsers(userRepo, roleProfiles))

		assertAppStatus(t, svc.Follow(1, 6), http.StatusForbidden)
		if repo.followCalls != 0 {
			t.Fatalf("expected 0 repo Follow calls, got %d", repo.followCalls)
		}
	})

	t.Run("author cannot follow another author or reader", func(t *testing.T) {
		repo := newFollowFakeSocialRepo()
		svc := NewSocialService(repo, WithFollowUsers(userRepo, roleProfiles))

		assertAppStatus(t, svc.Follow(3, 5), http.StatusForbidden)
		assertAppStatus(t, svc.Follow(3, 1), http.StatusForbidden)
		assertAppStatus(t, svc.Unfollow(3, 5), http.StatusForbidden)

		following, err := svc.ToggleFollow(3, 5)
		if following {
			t.Fatal("expected following=false for author")
		}
		assertAppStatus(t, err, http.StatusForbidden)

		if ok, err := svc.IsFollowing(3, 5); err != nil || ok {
			t.Fatalf("IsFollowing(author) = (%v, %v), want (false, nil)", ok, err)
		}
		if repo.followCalls != 0 || repo.unfollowCalls != 0 {
			t.Fatalf("author mutations should not touch repo: follow=%d unfollow=%d", repo.followCalls, repo.unfollowCalls)
		}
	})

	t.Run("reader can unfollow stale pure-reader row", func(t *testing.T) {
		repo := newFollowFakeSocialRepo()
		repo.pairs[[2]uint64{1, 2}] = true
		svc := NewSocialService(repo, WithFollowUsers(userRepo, roleProfiles))

		following, err := svc.ToggleFollow(1, 2)
		if err != nil || following {
			t.Fatalf("ToggleFollow cleanup = (%v, %v), want (false, nil)", following, err)
		}
		if repo.unfollowCalls != 1 {
			t.Fatalf("expected 1 unfollow call, got %d", repo.unfollowCalls)
		}
	})

	t.Run("author has followers only and no following list", func(t *testing.T) {
		repo := newFollowFakeSocialRepo()
		svc := NewSocialService(repo, WithFollowUsers(userRepo, roleProfiles))

		if _, _, err := svc.GetFollowers(3, 1, 20); err != nil {
			t.Fatalf("GetFollowers(author) unexpected err: %v", err)
		}
		if _, _, err := svc.GetFollowers(4, 1, 20); err != nil {
			t.Fatalf("GetFollowers(dualAuthor) unexpected err: %v", err)
		}
		_, _, err := svc.GetFollowers(1, 1, 20)
		assertAppStatus(t, err, http.StatusForbidden)

		_, _, err = svc.GetFollowing(3, 1, 20)
		assertAppStatus(t, err, http.StatusForbidden)

		if _, _, err := svc.GetFollowing(1, 1, 20); err != nil {
			t.Fatalf("GetFollowing(reader) unexpected err: %v", err)
		}
	})

	t.Run("author can remove follower and non-author cannot", func(t *testing.T) {
		repo := newFollowFakeSocialRepo()
		repo.pairs[[2]uint64{1, 3}] = true
		svc := NewSocialService(repo, WithFollowUsers(userRepo, roleProfiles))

		// Reader cannot call RemoveFollower
		assertAppStatus(t, svc.RemoveFollower(1, 2), http.StatusForbidden)
		// Author cannot remove self
		assertAppStatus(t, svc.RemoveFollower(3, 3), http.StatusBadRequest)
		// Non-follower returns 404
		assertAppStatus(t, svc.RemoveFollower(3, 2), http.StatusNotFound)

		// Author removes Reader 1 cleanly
		if err := svc.RemoveFollower(3, 1); err != nil {
			t.Fatalf("RemoveFollower unexpected err: %v", err)
		}
		if repo.pairs[[2]uint64{1, 3}] {
			t.Fatal("expected follow relationship to be deleted")
		}
		// Second removal returns 404
		assertAppStatus(t, svc.RemoveFollower(3, 1), http.StatusNotFound)
	})
}

func TestReaderAndAuthorProfileStrictSeparation(t *testing.T) {
	prevCfg := config.App
	config.App = &config.Config{
		JWTSecret:           "test-jwt-secret-key-32-bytes-long",
		JWTAccessExpMinutes: 15,
		JWTRefreshExpDays:   7,
	}
	defer func() { config.App = prevCfg }()

	strPtr := func(s string) *string { return &s }

	userRepo := &followFakeUserRepo{
		users: map[uint64]*models.User{
			10: {
				ID:   10,
				Name: "Reader Nama Awal",
				Role: models.RoleReader,
			},
		},
	}
	roleProfiles := &followFakeRoleProfileRepo{
		authorIDs: map[uint64]bool{},
		profiles:  map[[2]any]*models.UserRoleProfile{},
	}

	userSvc := NewUserService(userRepo, WithUserRoleProfiles(roleProfiles))
	authSvc := NewAuthService(userRepo, WithRoleProfiles(roleProfiles))

	// 1. Reader edits Reader profile (name, username, bio, social_links, avatar)
	readerSocial := `{"instagram":{"url":"https://instagram.com/reader_ig","is_visible":true},"tiktok":{"url":"https://tiktok.com/@reader_tt","is_visible":false}}`
	readerUser, err := userSvc.UpdateProfile(10, UpdateProfileInput{
		Role:        strPtr(models.RoleReader),
		Name:        strPtr("Kim Reader"),
		Username:    strPtr("kimreader"),
		Bio:         strPtr("Bio khusus Reader"),
		SocialLinks: strPtr(readerSocial),
		AvatarURL:   strPtr("https://cdn.example.com/reader-avatar.png"),
	})
	if err != nil {
		t.Fatalf("UpdateProfile(reader) unexpected err: %v", err)
	}
	if readerUser.Name != "Kim Reader" || readerUser.Bio == nil || *readerUser.Bio != "Bio khusus Reader" {
		t.Fatalf("unexpected reader profile after update: %+v", readerUser)
	}
	if readerUser.SocialLinks == nil || *readerUser.SocialLinks != readerSocial {
		t.Fatalf("unexpected reader social_links: %v", readerUser.SocialLinks)
	}

	// 2. Switch to Author role: Author profile must start clean for bio/avatar/social_links
	switchedAuthor, _, err := authSvc.SwitchRole(10, models.RoleAuthor, SwitchRoleProfile{
		PenName: "Kim Author Pena",
	})
	if err != nil {
		t.Fatalf("SwitchRole(author) unexpected err: %v", err)
	}
	if switchedAuthor.Role != models.RoleAuthor {
		t.Fatalf("role = %q, want author", switchedAuthor.Role)
	}
	if switchedAuthor.PenName == nil || *switchedAuthor.PenName != "Kim Author Pena" {
		t.Fatalf("author pen_name = %v, want Kim Author Pena", switchedAuthor.PenName)
	}
	if switchedAuthor.Bio != nil {
		t.Fatalf("expected author bio to be nil (not leaked from reader), got %q", *switchedAuthor.Bio)
	}
	if switchedAuthor.SocialLinks != nil {
		t.Fatalf("expected author social_links to be nil (not leaked from reader), got %q", *switchedAuthor.SocialLinks)
	}
	if switchedAuthor.AvatarURL != nil {
		t.Fatalf("expected author avatar_url to be nil (not leaked from reader), got %q", *switchedAuthor.AvatarURL)
	}

	// 3. Edit Author profile: must only update Author profile, leaving Reader profile intact
	authorSocial := `{"wattpad":{"url":"https://wattpad.com/user/kimauthor","is_visible":true},"twitter":{"url":"https://x.com/kimauthor","is_visible":true}}`
	updatedAuthor, err := userSvc.UpdateProfile(10, UpdateProfileInput{
		Role:        strPtr(models.RoleAuthor),
		PenName:     strPtr("Kim Kreator Resmi"),
		Username:    strPtr("kimauthor"),
		Bio:         strPtr("Bio khusus Author"),
		SocialLinks: strPtr(authorSocial),
		AvatarURL:   strPtr("https://cdn.example.com/author-avatar.png"),
	})
	if err != nil {
		t.Fatalf("UpdateProfile(author) unexpected err: %v", err)
	}
	if updatedAuthor.PenName == nil || *updatedAuthor.PenName != "Kim Kreator Resmi" {
		t.Fatalf("author pen_name = %v, want Kim Kreator Resmi", updatedAuthor.PenName)
	}
	if updatedAuthor.Bio == nil || *updatedAuthor.Bio != "Bio khusus Author" {
		t.Fatalf("author bio = %v, want Bio khusus Author", updatedAuthor.Bio)
	}
	if updatedAuthor.SocialLinks == nil || *updatedAuthor.SocialLinks != authorSocial {
		t.Fatalf("author social_links = %v, want %s", updatedAuthor.SocialLinks, authorSocial)
	}

	// Verify Reader role profile in repository was NOT overwritten by Author edits
	readerProf, _ := roleProfiles.Find(10, models.RoleReader)
	if readerProf == nil {
		t.Fatal("expected reader role profile to exist")
	}
	if readerProf.DisplayName == nil || *readerProf.DisplayName != "Kim Reader" {
		t.Fatalf("reader display_name = %v, want Kim Reader", readerProf.DisplayName)
	}
	if readerProf.Bio == nil || *readerProf.Bio != "Bio khusus Reader" {
		t.Fatalf("reader bio = %v, want Bio khusus Reader", readerProf.Bio)
	}
	if readerProf.SocialLinks == nil || *readerProf.SocialLinks != readerSocial {
		t.Fatalf("reader social_links = %v, want %s", readerProf.SocialLinks, readerSocial)
	}
	if readerProf.AvatarURL == nil || *readerProf.AvatarURL != "https://cdn.example.com/reader-avatar.png" {
		t.Fatalf("reader avatar_url = %v, want reader-avatar.png", readerProf.AvatarURL)
	}

	// 4. Switch back to Reader role: GetProfile must return Reader's isolated fields
	switchedReader, _, err := authSvc.SwitchRole(10, models.RoleReader, SwitchRoleProfile{})
	if err != nil {
		t.Fatalf("SwitchRole(reader) unexpected err: %v", err)
	}
	if switchedReader.Name != "Kim Reader" {
		t.Fatalf("switchedReader.Name = %q, want Kim Reader", switchedReader.Name)
	}
	if switchedReader.Bio == nil || *switchedReader.Bio != "Bio khusus Reader" {
		t.Fatalf("switchedReader.Bio = %v, want Bio khusus Reader", switchedReader.Bio)
	}
	if switchedReader.SocialLinks == nil || *switchedReader.SocialLinks != readerSocial {
		t.Fatalf("switchedReader.SocialLinks = %v, want readerSocial", switchedReader.SocialLinks)
	}
	if switchedReader.AvatarURL == nil || *switchedReader.AvatarURL != "https://cdn.example.com/reader-avatar.png" {
		t.Fatalf("switchedReader.AvatarURL = %v, want reader-avatar.png", switchedReader.AvatarURL)
	}

	// Verify Author role profile in repository is still intact after switching back to Reader
	authorProf, _ := roleProfiles.Find(10, models.RoleAuthor)
	if authorProf == nil || authorProf.PenName == nil || *authorProf.PenName != "Kim Kreator Resmi" {
		t.Fatalf("authorProf.PenName = %v, want Kim Kreator Resmi", authorProf)
	}
	if authorProf.SocialLinks == nil || *authorProf.SocialLinks != authorSocial {
		t.Fatalf("authorProf.SocialLinks = %v, want authorSocial", authorProf.SocialLinks)
	}
}
