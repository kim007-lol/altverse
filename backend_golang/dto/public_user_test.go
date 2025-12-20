package dto

import (
	"encoding/json"
	"regexp"
	"strings"
	"testing"
	"time"

	"aureader/backend/models"
)

// Fixture models.User yang SEMUA kolom sensitifnya terisi. Kalau proyeksi
// someday bocor, nilai-nilai di bawah ini yang akan muncul di payload.
func privateUser() models.User {
	var (
		now        = time.Date(2026, 11, 3, 10, 0, 0, 0, time.UTC)
		deletedAt  = now
		avatar     = "https://cdn.example.test/avatar.png"
		banner     = "https://cdn.example.test/banner.png"
		penName    = "B."
		bio        = "halo"
		social     = `{"x":"https://x.com/rahasia"}`
		themeColor = "#12ab34"
		username   = "budi-asli"
	)
	return models.User{
		ID:              42,
		Name:            "Budi",
		Email:           "budi@rahasia.test",
		Password:        "hash-jangan-dibocorkan",
		Role:            "author",
		AvatarURL:       &avatar,
		PenName:         &penName,
		Bio:             &bio,
		SocialLinks:     &social,
		Username:        &username,
		ThemeColor:      &themeColor,
		BannerURL:       &banner,
		Level:           7,
		ExpPoints:       1234,
		Coins:              999999,
		AuthorTier:         "gold",
		ThemePreference:    "light",
		LanguagePreference: "en",
		CreatedAt:          now,
		UpdatedAt:       now,
		DeletedAt:       &deletedAt,
		RefreshTokens: []models.RefreshToken{{
			ID:      1,
			UserID:  42,
			TokenID: "jwt-refresh-rahasia",
		}},
	}
}

// Kunci JSON yang tidak boleh ada di payload tentang user lain.
var forbiddenUserKeys = []string{
	"email",
	"password",
	"coins",
	"social_links",
	"theme_color",
	"banner_url",
	"author_tier",
	"theme_preference",
	"language_preference",
	"deleted_at",
	"refresh_tokens",
	"token_id",
}

// Assert setiap kunci larangan tidak muncul sebagai KEY JSON (bukan cuma
// substring kebetulan di dalam nilai string).
func assertNoForbiddenKeys(t *testing.T, payload string) {
	t.Helper()
	for _, key := range forbiddenUserKeys {
		re := regexp.MustCompile(`"` + key + `"\s*:`)
		if re.MatchString(payload) {
			t.Errorf("payload memuat kunci privat %q:\n%s", key, payload)
		}
	}
}

// Sanity check: fixture-nya memang berisi data privat, jadi test di bawah
// benar-benar bisa menangkap regresi (bukan cuma lolos karena objek kosong).
func TestPrivateUserFixtureActuallyLeaksWhenUnprojected(t *testing.T) {
	raw, err := json.Marshal(privateUser())
	if err != nil {
		t.Fatalf("marshal models.User: %v", err)
	}
	for _, key := range []string{`"email"`, `"coins"`, `"social_links"`, `"theme_preference"`, `"language_preference"`} {
		if !strings.Contains(string(raw), key) {
			t.Fatalf("fixture tidak terisi, kunci %s hilang - test proyeksi jadi palsu", key)
		}
	}
}

func TestLeaderboardEntryProjection(t *testing.T) {
	user := privateUser()
	rows := []models.SeasonXP{
		{UserID: user.ID, SeasonID: 9, XP: 500, Rank: nil, User: user},
		{UserID: 7, SeasonID: 9, XP: 100}, // Preload("User") tidak menghasilkan baris
	}

	raw, err := json.Marshal(NewLeaderboardEntries(rows))
	if err != nil {
		t.Fatalf("marshal entri leaderboard: %v", err)
	}
	payload := string(raw)
	assertNoForbiddenKeys(t, payload)

	for _, key := range []string{"user_id", "season_id", "xp", "rank", "user", "name", "username", "pen_name", "avatar_url", "bio", "level", "exp_points", "role"} {
		if !strings.Contains(payload, `"`+key+`"`) {
			t.Errorf("leaderboard kehilangan kunci %s:\n%s", key, payload)
		}
	}

	// models.SeasonXP punya relasi Season non-pointer yang selalu dikirim sebagai
	// objek kosong; proyeksi baru harus membuangnya.
	if strings.Contains(payload, `"season"`) {
		t.Errorf("leaderboard masih mengirim objek season kosong:\n%s", payload)
	}

	// Baris tanpa user tidak boleh memuat proyeksi hantu ber-ID 0.
	if strings.Contains(payload, `"id":0`) {
		t.Errorf("baris tanpa user tetap mengirim user kosong:\n%s", payload)
	}
}

func TestFollowEntryProjection(t *testing.T) {
	other := privateUser()
	rows := []models.Follow{
		{FollowerID: other.ID, FollowedID: 5, CreatedAt: other.CreatedAt, Follower: other, Followed: models.User{ID: 5, Name: "Author"}},
		// Baris yang sisi "user lain"-nya tidak ikut ter-Preload (akun keras
		// terhapus) tidak bisa dirender; tidak boleh keluar sebagai tile kosong.
		{FollowerID: 99, FollowedID: 5},
	}

	followers, err := json.Marshal(NewFollowerEntries(rows))
	if err != nil {
		t.Fatalf("marshal followers: %v", err)
	}
	payload := string(followers)
	assertNoForbiddenKeys(t, payload)

	// Flat: layar Pengikut/Yang Diikuti membaca kunci tingkat atas, bukan objek
	// bersarang. Kalau bentuknya berubah lagi, kedua tab tampil kosong.
	var followerEntries []map[string]any
	if err := json.Unmarshal(followers, &followerEntries); err != nil {
		t.Fatalf("decode followers: %v", err)
	}
	if len(followerEntries) != 1 {
		t.Fatalf("jumlah entri pengikut = %d, ingin 1 (baris tanpa user dibuang)", len(followerEntries))
	}
	first := followerEntries[0]
	for _, key := range []string{"follower_id", "followed_id", "created_at", "id", "name", "pen_name", "avatar_url", "level", "role"} {
		if _, ok := first[key]; !ok {
			t.Errorf("entri pengikut kehilangan kunci datar %q:\n%s", key, payload)
		}
	}
	if got := first["id"]; got != float64(other.ID) {
		t.Errorf("id entri = %v, ingin id pengikut %d", got, other.ID)
	}
	for _, key := range []string{`"follower"`, `"followed"`, `"followers_count"`} {
		if strings.Contains(payload, key) {
			t.Errorf("entri pengikut memuat %s yang tidak dibaca klien:\n%s", key, payload)
		}
	}

	following, err := json.Marshal(NewFollowingEntriesWithCounts(rows, map[uint64]FollowCounts{5: {Followers: 12, Series: 3}}))
	if err != nil {
		t.Fatalf("marshal following: %v", err)
	}
	assertNoForbiddenKeys(t, string(following))

	var followingEntries []map[string]any
	if err := json.Unmarshal(following, &followingEntries); err != nil {
		t.Fatalf("decode following: %v", err)
	}
	if len(followingEntries) != 1 {
		t.Fatalf("jumlah entri diikuti = %d, ingin 1", len(followingEntries))
	}
	one := followingEntries[0]
	if one["id"] != float64(5) || one["name"] != "Author" {
		t.Errorf("entri diikuti tidak memuat author: %v", one)
	}
	if one["followers_count"] != float64(12) || one["series_count"] != float64(3) {
		t.Errorf("angka agregat author salah: %v", one)
	}

	// ID yang tidak ada di peta counts tetap dikirim, dengan angka 0 - klien tidak
	// boleh membedakan " nol" dan "tidak dihitung".
	zero, err := json.Marshal(NewFollowingEntriesWithCounts(rows[:1], map[uint64]FollowCounts{}))
	if err != nil {
		t.Fatalf("marshal following tanpa counts: %v", err)
	}
	var zeroEntries []map[string]any
	if err := json.Unmarshal(zero, &zeroEntries); err != nil {
		t.Fatalf("decode following tanpa counts: %v", err)
	}
	if zeroEntries[0]["followers_count"] != float64(0) || zeroEntries[0]["series_count"] != float64(0) {
		t.Errorf("counts yang hilang tidak dinolkan: %v", zeroEntries[0])
	}
}

func TestCommentEntryProjectionCoversReplies(t *testing.T) {
	author := privateUser()
	replier := privateUser()
	replier.ID = 43
	replier.Name = "Siti"

	rows := []models.Comment{{
		ID:        1,
		UserID:    author.ID,
		EpisodeID: 2,
		Content:   "komentar",
		IsPinned:  true,
		User:      author,
		Replies: []models.Comment{{
			ID:        2,
			UserID:    replier.ID,
			EpisodeID: 2,
			ParentID:  ptr(uint64(1)),
			Content:   "balasan",
			User:      replier,
		}},
	}}

	raw, err := json.Marshal(NewCommentEntries(rows))
	if err != nil {
		t.Fatalf("marshal komentar: %v", err)
	}
	payload := string(raw)
	assertNoForbiddenKeys(t, payload)

	// Balasan ikut dipetakan: Preload("Replies.User") menempelkan user orang
	// lain, jadi kunci publik dan larangan yang sama berlaku di dalam `replies`.
	if !strings.Contains(payload, `"replies"`) || !strings.Contains(payload, "Siti") {
		t.Errorf("balasan tidak ikut diproyeksikan:\n%s", payload)
	}
	for _, key := range []string{`"is_pinned"`, `"parent_id"`, `"content"`, `"episode_id"`} {
		if !strings.Contains(payload, key) {
			t.Errorf("payload komentar kehilangan kunci %s:\n%s", key, payload)
		}
	}
}

func TestPublicUserCarriesOnlyPublicProfileFields(t *testing.T) {
	raw, err := json.Marshal(NewPublicUser(privateUser()))
	if err != nil {
		t.Fatalf("marshal PublicUser: %v", err)
	}
	assertNoForbiddenKeys(t, string(raw))

	var decoded map[string]any
	if err := json.Unmarshal(raw, &decoded); err != nil {
		t.Fatalf("decode PublicUser: %v", err)
	}
	want := map[string]struct{}{
		"id": {}, "name": {}, "username": {}, "pen_name": {}, "avatar_url": {},
		"bio": {}, "level": {}, "exp_points": {}, "role": {},
		"nameplate_id": {}, "special_badge": {},
	}
	if len(decoded) != len(want) {
		t.Errorf("PublicUser punya %d kunci, ingin %d: %s", len(decoded), len(want), raw)
	}
	for key := range decoded {
		if _, ok := want[key]; !ok {
			t.Errorf("PublicUser memuat kunci tak terduga %q", key)
		}
	}
}

func ptr[T any](v T) *T { return &v }
