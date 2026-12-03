package services

import (
	"fmt"
	"testing"

	"aureader/backend/models"
	"aureader/backend/repositories"

	"gorm.io/gorm"
)

// ─── tiruan minimal untuk alur switch-role ───────────────────────────────────

type srUserRepo struct {
	repositories.UserRepository
	byID map[uint64]*models.User
}

func newSRUserRepo(users ...*models.User) *srUserRepo {
	r := &srUserRepo{byID: map[uint64]*models.User{}}
	for _, u := range users {
		r.byID[u.ID] = u
	}
	return r
}

func (r *srUserRepo) FindByID(id uint64) (*models.User, error) {
	if u, ok := r.byID[id]; ok {
		return u, nil
	}
	return nil, gorm.ErrRecordNotFound
}

func (r *srUserRepo) FindByEmail(email string) (*models.User, error) {
	for _, u := range r.byID {
		if u.Email == email {
			return u, nil
		}
	}
	return nil, gorm.ErrRecordNotFound
}

func (r *srUserRepo) FindByUsername(username string) (*models.User, error) {
	return nil, gorm.ErrRecordNotFound
}

func (r *srUserRepo) Create(u *models.User) error {
	u.ID = uint64(len(r.byID) + 100)
	r.byID[u.ID] = u
	return nil
}

func (r *srUserRepo) Update(u *models.User) error {
	r.byID[u.ID] = u
	return nil
}

func (r *srUserRepo) CreateRefreshToken(*models.RefreshToken) error { return nil }

type srProfileRepo struct {
	repositories.RoleProfileRepository
	rows map[string]*models.UserRoleProfile
}

func newSRProfileRepo() *srProfileRepo {
	return &srProfileRepo{rows: map[string]*models.UserRoleProfile{}}
}

func srKey(userID uint64, role string) string {
	return fmt.Sprintf("%d:%s", userID, role)
}

func (r *srProfileRepo) Upsert(userID uint64, role string, values map[string]any) error {
	k := srKey(userID, role)
	row, ok := r.rows[k]
	if !ok {
		row = &models.UserRoleProfile{UserID: userID, Role: role}
		r.rows[k] = row
	}
	if v, ok := values["display_name"].(string); ok {
		row.DisplayName = &v
	}
	if v, ok := values["pen_name"].(string); ok {
		row.PenName = &v
	}
	if v, ok := values["bio"].(string); ok {
		row.Bio = &v
	}
	if v, ok := values["avatar_url"].(string); ok {
		row.AvatarURL = &v
	}
	return nil
}

func (r *srProfileRepo) Find(userID uint64, role string) (*models.UserRoleProfile, error) {
	if row, ok := r.rows[srKey(userID, role)]; ok {
		return row, nil
	}
	return nil, nil
}

func (r *srProfileRepo) FindAll(userID uint64) ([]models.UserRoleProfile, error) {
	var out []models.UserRoleProfile
	for _, row := range r.rows {
		if row.UserID == userID {
			out = append(out, *row)
		}
	}
	return out, nil
}

func (r *srProfileRepo) HasAuthorProfile(userID uint64) (bool, error) {
	_, ok := r.rows[srKey(userID, models.RoleAuthor)]
	return ok, nil
}

func srStringPtr(s string) *string { return &s }

// ─── test ────────────────────────────────────────────────────────────────────

// TestSwitchToAuthorCreatesAuthorProfile: beralih ke author harus membuat baris
// profil author. Keberadaan baris itulah yang membuat penulis boleh menerima
// tip, bukan nilai kolom role yang bisa berubah-ubah.
func TestSwitchToAuthorCreatesAuthorProfile(t *testing.T) {
	pasangConfig(t, configGoogle())
	user := &models.User{ID: 7, Name: "Budi", Role: "reader", Email: "budi@test.id"}
	users := newSRUserRepo(user)
	profiles := newSRProfileRepo()

	svc := NewAuthService(users, WithRoleProfiles(profiles))
	if _, _, err := svc.SwitchRole(7, "author", SwitchRoleProfile{PenName: "Budi Tulis"}); err != nil {
		t.Fatalf("switch ke author: %v", err)
	}

	has, err := profiles.HasAuthorProfile(7)
	if err != nil {
		t.Fatal(err)
	}
	if !has {
		t.Fatal("beralih ke author tidak membuat profil author; tip akan ditolak")
	}

	row, _ := profiles.Find(7, "author")
	if row == nil || row.PenName == nil || *row.PenName != "Budi Tulis" {
		t.Fatalf("pen_name tidak tersimpan di profil author: %+v", row)
	}
}

// TestSwitchSyncsUserRowPreventsLostPenName: kolom usr_users masih dibaca oleh
// banyak tampilan lama (kartu author pada seri, papan peringkat). Setelah switch
// ke author, pen_name harus ikut tersinkron agar nama author tampil.
func TestSwitchSyncsUserRowPreventsLostPenName(t *testing.T) {
	pasangConfig(t, configGoogle())
	user := &models.User{ID: 7, Name: "Budi", Role: "reader", Email: "budi@test.id"}
	users := newSRUserRepo(user)

	svc := NewAuthService(users, WithRoleProfiles(newSRProfileRepo()))
	if _, _, err := svc.SwitchRole(7, "author", SwitchRoleProfile{PenName: "Budi Tulis"}); err != nil {
		t.Fatalf("switch: %v", err)
	}

	if user.PenName == nil || *user.PenName != "Budi Tulis" {
		t.Fatalf("usr_users.pen_name tidak disinkronkan: %+v", user.PenName)
	}
}

// TestSwitchBackToReaderKeepsAuthorPenName: beralih kembali ke reader tidak boleh
// mengosongkan pen_name, karena nama author pada seri terbitan tetap dibaca.
func TestSwitchBackToReaderKeepsAuthorPenName(t *testing.T) {
	pasangConfig(t, configGoogle())
	user := &models.User{ID: 7, Name: "Budi", Role: "author", Email: "budi@test.id"}
	users := newSRUserRepo(user)
	profiles := newSRProfileRepo()

	svc := NewAuthService(users, WithRoleProfiles(profiles))
	// Jadikan penulis sungguhan lebih dulu.
	if _, _, err := svc.SwitchRole(7, "author", SwitchRoleProfile{PenName: "Budi Tulis"}); err != nil {
		t.Fatalf("switch ke author: %v", err)
	}

	// Buat profil reader tanpa pen_name (inilah yang menimpa kalau salah).
	_ = profiles.Upsert(7, "reader", map[string]any{"display_name": "Budi"})

	if _, _, err := svc.SwitchRole(7, "reader", SwitchRoleProfile{}); err != nil {
		t.Fatalf("switch ke reader: %v", err)
	}

	if user.PenName == nil || *user.PenName != "Budi Tulis" {
		t.Fatalf("pen_name hilang setelah beralih ke reader: %+v", user.PenName)
	}
}

// TestSwitchToAuthorWithoutProfileYetDoesNotFail: beralih ke peran yang belum
// punya baris profil tidak boleh gagal; barisnya dibuat saat itu juga.
func TestSwitchToAuthorWithoutProfileYetDoesNotFail(t *testing.T) {
	pasangConfig(t, configGoogle())
	user := &models.User{ID: 9, Name: "Sari", Role: "reader", Email: "sari@test.id"}
	svc := NewAuthService(newSRUserRepo(user), WithRoleProfiles(newSRProfileRepo()))

	if _, _, err := svc.SwitchRole(9, "author", SwitchRoleProfile{}); err != nil {
		t.Fatalf("switch ke author tanpa profil awal harusnya berhasil: %v", err)
	}
}

// TestRegisterCreatesRoleProfile: mendaftar sebagai author harus langsung punya
// profil author, supaya tidak perlu switch dulu untuk bisa menerima tip.
func TestRegisterCreatesRoleProfile(t *testing.T) {
	pasangConfig(t, configGoogle())
	users := newSRUserRepo()
	profiles := newSRProfileRepo()
	svc := NewAuthService(users,
		WithRoleProfiles(profiles),
		WithPasswordHasher(func(p string) (string, error) { return "hash:" + p, nil }),
		WithSocialAccountStore(newGASocialStore()),
	)

	user, _, err := svc.Register(RegisterInput{
		Name: "Penulis Baru", Email: "baru@test.id", Password: "rahasia123", Role: "author", PenName: "Nama Penulis", TosAccepted: true, AgeConfirmed: true,
	})
	if err != nil {
		t.Fatalf("register: %v", err)
	}

	has, _ := profiles.HasAuthorProfile(user.ID)
	if !has {
		t.Fatal("akun author yang baru daftar tidak punya profil author")
	}
	if row, _ := profiles.Find(user.ID, "author"); row == nil || row.PenName == nil || *row.PenName != "Nama Penulis" {
		t.Fatalf("pen_name author tidak tersimpan saat register: %+v", row)
	}
	_ = srStringPtr // menjaga helper tetap terpakai bila kelak diperlukan
}
