package reader

import (
	"net/http"
	"net/http/httptest"
	"testing"

	"aureader/backend/middleware"
	"aureader/backend/models"
	"aureader/backend/repositories"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

type routeTestSocialRepo struct {
	repositories.SocialRepository
	pairs map[[2]uint64]bool
}

func (r *routeTestSocialRepo) Follow(followerID, followedID uint64) error {
	r.pairs[[2]uint64{followerID, followedID}] = true
	return nil
}

func (r *routeTestSocialRepo) Unfollow(followerID, followedID uint64) error {
	delete(r.pairs, [2]uint64{followerID, followedID})
	return nil
}

func (r *routeTestSocialRepo) IsFollowing(followerID, followedID uint64) (bool, error) {
	return r.pairs[[2]uint64{followerID, followedID}], nil
}

func (r *routeTestSocialRepo) GetFollowers(userID uint64, page, perPage int) ([]models.Follow, int64, error) {
	return []models.Follow{}, 0, nil
}

func (r *routeTestSocialRepo) GetFollowing(userID uint64, page, perPage int) ([]models.Follow, int64, error) {
	return []models.Follow{}, 0, nil
}

type routeTestUserRepo struct {
	repositories.UserRepository
	users map[uint64]*models.User
}

func (r *routeTestUserRepo) FindByID(id uint64) (*models.User, error) {
	u, ok := r.users[id]
	if !ok {
		return nil, gorm.ErrRecordNotFound
	}
	return u, nil
}

type routeTestRoleProfileRepo struct {
	repositories.RoleProfileRepository
	authorIDs map[uint64]bool
}

func (r *routeTestRoleProfileRepo) HasAuthorProfile(userID uint64) (bool, error) {
	return r.authorIDs[userID], nil
}

func setupFollowRoleRouter() *gin.Engine {
	gin.SetMode(gin.TestMode)
	socialRepo := &routeTestSocialRepo{pairs: map[[2]uint64]bool{}}
	userRepo := &routeTestUserRepo{
		users: map[uint64]*models.User{
			1: {ID: 1, Name: "Reader One", Role: models.RoleReader},
			2: {ID: 2, Name: "Pure Reader Two", Role: models.RoleReader},
			3: {ID: 3, Name: "Author Three", Role: models.RoleAuthor},
			4: {ID: 4, Name: "Author Four", Role: models.RoleAuthor},
		},
	}
	roleProfiles := &routeTestRoleProfileRepo{authorIDs: map[uint64]bool{3: true, 4: true}}
	svc := services.NewSocialService(socialRepo, services.WithFollowUsers(userRepo, roleProfiles))
	ctrl := NewSocialController(svc, nil, nil, nil, nil)

	r := gin.New()
	r.Use(func(c *gin.Context) {
		switch c.GetHeader("X-Test-Role") {
		case "author":
			c.Set("user_id", uint(3))
			c.Set("user_role", models.RoleAuthor)
		default:
			c.Set("user_id", uint(1))
			c.Set("user_role", models.RoleReader)
		}
		c.Next()
	})

	r.POST("/users/:id/follow", middleware.ReaderOnly(), ctrl.Follow)
	r.DELETE("/users/:id/follow", middleware.ReaderOnly(), ctrl.Unfollow)
	r.GET("/users/:id/followers", ctrl.GetFollowers)
	r.GET("/users/:id/following", ctrl.GetFollowing)

	r.GET("/reader/following", middleware.ReaderOnly(), ctrl.GetMyFollowing)
	r.GET("/reader/followers", middleware.AuthorOnly(), ctrl.GetMyFollowers)
	r.POST("/reader/follow/:userId/toggle", middleware.ReaderOnly(), ctrl.ToggleFollow)
	r.GET("/reader/follow/:userId/check", middleware.ReaderOnly(), ctrl.CheckFollow)
	r.POST("/reader/authors/:userId/follow", middleware.ReaderOnly(), ctrl.ToggleFollow)
	r.DELETE("/reader/authors/:userId/follow", middleware.ReaderOnly(), ctrl.Unfollow)
	r.GET("/author/followers", middleware.AuthorOnly(), ctrl.GetMyFollowers)
	r.DELETE("/author/followers/:followerId", middleware.AuthorOnly(), ctrl.RemoveMyFollower)

	return r
}

func TestFollowRoutesEnforceReaderAndAuthorRoles(t *testing.T) {
	router := setupFollowRoleRouter()

	authorBlocked := []struct {
		method string
		path   string
	}{
		{"POST", "/users/4/follow"},
		{"DELETE", "/users/4/follow"},
		{"POST", "/users/2/follow"},
		{"GET", "/reader/following"},
		{"POST", "/reader/follow/4/toggle"},
		{"POST", "/reader/follow/2/toggle"},
		{"GET", "/reader/follow/4/check"},
		{"POST", "/reader/authors/4/follow"},
		{"DELETE", "/reader/authors/4/follow"},
		{"GET", "/users/3/following"},
	}

	for _, tc := range authorBlocked {
		req := httptest.NewRequest(tc.method, tc.path, nil)
		req.Header.Set("X-Test-Role", "author")
		w := httptest.NewRecorder()
		router.ServeHTTP(w, req)
		if w.Code != http.StatusForbidden {
			t.Errorf("Author %s %s = %d, want 403 (body=%s)", tc.method, tc.path, w.Code, w.Body.String())
		}
	}

	// Author CAN access their own followers list
	req := httptest.NewRequest("GET", "/author/followers", nil)
	req.Header.Set("X-Test-Role", "author")
	w := httptest.NewRecorder()
	router.ServeHTTP(w, req)
	if w.Code != http.StatusOK {
		t.Fatalf("Author GET /author/followers = %d, want 200", w.Code)
	}

	// Reader CANNOT query /reader/followers or /users/<pureReader>/followers
	for _, path := range []string{"/reader/followers", "/users/2/followers"} {
		req := httptest.NewRequest("GET", path, nil)
		req.Header.Set("X-Test-Role", "reader")
		w := httptest.NewRecorder()
		router.ServeHTTP(w, req)
		if w.Code != http.StatusForbidden {
			t.Errorf("Reader GET %s = %d, want 403", path, w.Code)
		}
	}

	// Reader CANNOT follow another pure Reader
	req = httptest.NewRequest("POST", "/reader/follow/2/toggle", nil)
	req.Header.Set("X-Test-Role", "reader")
	w = httptest.NewRecorder()
	router.ServeHTTP(w, req)
	if w.Code != http.StatusBadRequest {
		t.Fatalf("Reader follow pure Reader = %d, want 400", w.Code)
	}

	// Reader CAN follow an Author
	req = httptest.NewRequest("POST", "/reader/follow/4/toggle", nil)
	req.Header.Set("X-Test-Role", "reader")
	w = httptest.NewRecorder()
	router.ServeHTTP(w, req)
	if w.Code != http.StatusOK {
		t.Fatalf("Reader follow Author = %d, want 200 (body=%s)", w.Code, w.Body.String())
	}

	// Reader CAN unfollow Author via DELETE /reader/authors/:userId/follow
	req = httptest.NewRequest("DELETE", "/reader/authors/4/follow", nil)
	req.Header.Set("X-Test-Role", "reader")
	w = httptest.NewRecorder()
	router.ServeHTTP(w, req)
	if w.Code != http.StatusOK {
		t.Fatalf("Reader DELETE /reader/authors/4/follow = %d, want 200 (body=%s)", w.Code, w.Body.String())
	}

	// Reader follows Author 3, then Author 3 removes Reader 1 from followers
	req = httptest.NewRequest("POST", "/reader/follow/3/toggle", nil)
	req.Header.Set("X-Test-Role", "reader")
	w = httptest.NewRecorder()
	router.ServeHTTP(w, req)
	if w.Code != http.StatusOK {
		t.Fatalf("Reader follow Author 3 = %d, want 200", w.Code)
	}

	// Reader cannot call author follower removal endpoint
	req = httptest.NewRequest("DELETE", "/author/followers/1", nil)
	req.Header.Set("X-Test-Role", "reader")
	w = httptest.NewRecorder()
	router.ServeHTTP(w, req)
	if w.Code != http.StatusForbidden {
		t.Fatalf("Reader DELETE /author/followers/1 = %d, want 403", w.Code)
	}

	// Author removes follower 1 cleanly
	req = httptest.NewRequest("DELETE", "/author/followers/1", nil)
	req.Header.Set("X-Test-Role", "author")
	w = httptest.NewRecorder()
	router.ServeHTTP(w, req)
	if w.Code != http.StatusOK {
		t.Fatalf("Author DELETE /author/followers/1 = %d, want 200 (body=%s)", w.Code, w.Body.String())
	}

	// Removing again yields 404
	req = httptest.NewRequest("DELETE", "/author/followers/1", nil)
	req.Header.Set("X-Test-Role", "author")
	w = httptest.NewRecorder()
	router.ServeHTTP(w, req)
	if w.Code != http.StatusNotFound {
		t.Fatalf("Author second DELETE /author/followers/1 = %d, want 404", w.Code)
	}
}
