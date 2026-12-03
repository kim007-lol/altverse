package dto

import (
	"time"

	"aureader/backend/models"
)

// PublicUser adalah proyeksi user untuk payload yang berbicara tentang orang
// lain: papan peringkat, daftar pengikut/yang diikuti, dan komentar.
//
// models.User sengaja tidak dipakai langsung karena kolomnya ikut
// ter-serialisasi begitu repository memanggil Preload("User") - email, saldo
// coin, password hash (sudah `json:"-"`), social_links, dan preferensi tema
// orang lain tidak boleh keluar ke klien mana pun. Field di bawah diambil
// persis dari yang sudah ditampilkan profil publik reader
// (GET /reader/profile/:userId), jadi proyeksi ini tidak menambah data baru ke
// ruang publik, hanya membatasinya.
//
// Dipakai untuk payload "orang lain" SAJA. Profil milik user yang sedang
// login (GET /user/profile, /auth/me, respons login) harus tetap models.User
// penuh karena klien Flutter membacanya untuk saldo dan pengaturan.
type PublicUser struct {
	ID           uint64  `json:"id"`
	Name         string  `json:"name"`
	Username     *string `json:"username"`
	PenName      *string `json:"pen_name"`
	AvatarURL    *string `json:"avatar_url"`
	Bio          *string `json:"bio"`
	Level        int     `json:"level"`
	ExpPoints    int     `json:"exp_points"`
	Role         string  `json:"role"`
	NameplateID  string  `json:"nameplate_id"`
	SpecialBadge *string `json:"special_badge"`
}

func NewPublicUser(u models.User) PublicUser {
	nameplate := u.NameplateID
	if nameplate == "" || (nameplate == "pro_author" && !u.IsAuthorPro()) {
		nameplate = "default"
	}
	var specialBadge *string
	if u.Role == "admin" {
		badge := "staff"
		specialBadge = &badge
	} else if u.IsAuthorPro() {
		badge := "verified_pro"
		specialBadge = &badge
	}

	return PublicUser{
		ID:           u.ID,
		Name:         u.Name,
		Username:     u.Username,
		PenName:      u.PenName,
		AvatarURL:    u.AvatarURL,
		Bio:          u.Bio,
		Level:        u.Level,
		ExpPoints:    u.ExpPoints,
		Role:         u.Role,
		NameplateID:  nameplate,
		SpecialBadge: specialBadge,
	}
}

// ─── Papan peringkat musim ───────────────────────────────────────────────────

// LeaderboardEntry adalah satu baris papan peringkat. `rank` tetap disertakan
// karena kolomnya ada di baris (meski selalu NULL), sedangkan objek `season`
// dari models.SeasonXP dibuang: relasinya tidak pernah di-Preload sehingga
// yang terkirim hanya objek kosong di setiap baris.
type LeaderboardEntry struct {
	UserID    uint64      `json:"user_id"`
	SeasonID  uint64      `json:"season_id"`
	XP        int         `json:"xp"`
	Rank      *int        `json:"rank"`
	CreatedAt time.Time   `json:"created_at"`
	UpdatedAt time.Time   `json:"updated_at"`
	User      *PublicUser `json:"user,omitempty"`
}

// NewLeaderboardEntries memproyeksikan halaman pertama (offset 0).
func NewLeaderboardEntries(rows []models.SeasonXP) []LeaderboardEntry {
	return NewLeaderboardEntriesAt(rows, 0)
}

// NewLeaderboardEntriesAt memproyeksikan satu halaman leaderboard dan mengisi
// Rank global (offset + posisi + 1) bila belum ada. Nameplate/badge langka TIDAK
// dibuat di sini: keduanya hanya milik pemenang yang sudah di-finalize musimnya
// (tersimpan di usr_users). Klien menghitung plat podium sementara dari Rank.
func NewLeaderboardEntriesAt(rows []models.SeasonXP, offset int) []LeaderboardEntry {
	if offset < 0 {
		offset = 0
	}
	entries := make([]LeaderboardEntry, 0, len(rows))
	for i, r := range rows {
		rank := r.Rank
		if rank == nil {
			v := offset + i + 1
			rank = &v
		}
		e := LeaderboardEntry{
			UserID:    r.UserID,
			SeasonID:  r.SeasonID,
			XP:        r.XP,
			Rank:      rank,
			CreatedAt: r.CreatedAt,
			UpdatedAt: r.UpdatedAt,
		}
		// Preload("User") tidak menghasilkan apa pun bila baris usernya sudah
		// hilang; jangan kirim proyeksi kosong yang ID-nya 0.
		if r.User.ID != 0 {
			user := NewPublicUser(r.User)
			e.User = &user
		}
		entries = append(entries, e)
	}
	return entries
}

// ─── Pengikut / yang diikuti ─────────────────────────────────────────────────

// FollowEntry adalah satu baris daftar pengikut / yang diikuti. Arah relasinya
// tetap terbaca lewat follower_id / followed_id, tapi field publik user orang
// lain ditulis FLAT di tingkat atas - bukan di objek bersarang `follower` /
// `followed`.
//
// Alasannya kontrak klien: layar Pengikut/Yang Diikuti di Flutter
// (features/reader/screens/following_screen.dart) membaca avatar_url, pen_name,
// name, level dan id di tingkat atas baris. Selama field-field itu bersarang di
// dalam `user`, kedua tab selalu tampil kosong dan tombol unfollow tidak pernah
// cocok dengan id mana pun. Proyeksi ini membatasi datanya sekaligus memperbaiki
// bentuknya.
//
// Baris yang user-nya tidak ikut ter-Preload (akun keras terhapus) dibuang:
// entry tanpa nama/avatar tidak bisa dirender dan `id`-nya akan menunjuk 0.
type FollowEntry struct {
	FollowerID uint64    `json:"follower_id"`
	FollowedID uint64    `json:"followed_id"`
	CreatedAt  time.Time `json:"created_at"`
	PublicUser

	// Diisi hanya untuk daftar "yang diikuti": tile Following menampilkan jumlah
	// pengikut dan jumlah seri tiap author. omitempty supaya daftar pengikut tidak
	// mengirim dua angka yang tidak pernah dibacanya.
	FollowersCount *int64 `json:"followers_count,omitempty"`
	SeriesCount    *int64 `json:"series_count,omitempty"`
}

// FollowCounts adalah angka agregat untuk satu user pada daftar "yang diikuti".
type FollowCounts struct {
	Followers int64
	Series    int64
}

func NewFollowerEntries(rows []models.Follow) []FollowEntry {
	return newFollowEntries(rows, true, nil)
}

// NewFollowingEntriesWithCounts sama seperti NewFollowingEntries tapi menempel
// jumlah pengikut & seri. counts boleh nil atau tidak memuat sebuah ID - keduanya
// berarti "angka tidak diketahui", dikirim sebagai 0 bukan ditahan.
func NewFollowingEntriesWithCounts(rows []models.Follow, counts map[uint64]FollowCounts) []FollowEntry {
	return newFollowEntries(rows, false, counts)
}

func newFollowEntries(rows []models.Follow, withFollower bool, counts map[uint64]FollowCounts) []FollowEntry {
	items := make([]FollowEntry, 0, len(rows))
	for _, f := range rows {
		var (
			other models.User
			id    uint64
		)
		if withFollower {
			other, id = f.Follower, f.FollowerID
		} else {
			other, id = f.Followed, f.FollowedID
		}
		if other.ID == 0 {
			continue
		}
		e := FollowEntry{
			FollowerID: f.FollowerID,
			FollowedID: f.FollowedID,
			CreatedAt:  f.CreatedAt,
			PublicUser: NewPublicUser(other),
		}
		if counts != nil {
			if c, ok := counts[id]; ok {
				followers, series := c.Followers, c.Series
				e.FollowersCount = &followers
				e.SeriesCount = &series
			} else {
				var zero int64
				e.FollowersCount = &zero
				e.SeriesCount = &zero
			}
		}
		items = append(items, e)
	}
	return items
}

// ─── Komentar episode ────────────────────────────────────────────────────────

// CommentEntry dipakai untuk daftar komentar publik. Balasan ikut dipetakan
// karena Preload("Replies.User") menempelkan user orang lain di sana juga.
type CommentEntry struct {
	ID        uint64         `json:"id"`
	UserID    uint64         `json:"user_id"`
	EpisodeID uint64         `json:"episode_id"`
	ParentID  *uint64        `json:"parent_id"`
	Content   string         `json:"content"`
	IsPinned  bool           `json:"is_pinned"`
	// LikesCount dan IsLiked dipakai UI komentar untuk menampilkan jumlah suka
	// dan status like pengguna. Keduanya turunan, diisi repository.
	LikesCount int64          `json:"likes_count"`
	IsLiked    bool           `json:"is_liked"`
	CreatedAt  time.Time      `json:"created_at"`
	UpdatedAt  time.Time      `json:"updated_at"`
	User       *PublicUser    `json:"user,omitempty"`
	Replies    []CommentEntry `json:"replies,omitempty"`
}

func NewCommentEntries(rows []models.Comment) []CommentEntry {
	items := make([]CommentEntry, 0, len(rows))
	for _, cm := range rows {
		items = append(items, newCommentEntry(cm))
	}
	return items
}

func newCommentEntry(cm models.Comment) CommentEntry {
	e := CommentEntry{
		ID:         cm.ID,
		UserID:     cm.UserID,
		EpisodeID:  cm.EpisodeID,
		ParentID:   cm.ParentID,
		Content:    cm.Content,
		IsPinned:   cm.IsPinned,
		LikesCount: cm.LikesCount,
		IsLiked:    cm.IsLiked,
		CreatedAt:  cm.CreatedAt,
		UpdatedAt:  cm.UpdatedAt,
	}
	if cm.User.ID != 0 {
		user := NewPublicUser(cm.User)
		e.User = &user
	}
	if len(cm.Replies) > 0 {
		e.Replies = NewCommentEntries(cm.Replies)
	}
	return e
}
