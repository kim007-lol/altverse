package reader

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"
	"time"

	"aureader/backend/dto"
	"aureader/backend/models"
	"aureader/backend/services"

	"github.com/gin-gonic/gin"
	"gorm.io/driver/postgres"
	"gorm.io/gorm"
)

// ─── fakes ──────────────────────────────────────────────────────────────────
//
// Tanpa database sungguhan (pola health_controller_test): service interface
// di-embed, handler dipanggil lewat gin.CreateTestContext. Notifikasi dilempar
// lewat helper.SafeGo, jadi fake menyalurkan Create ke kanal ber-buffer dan
// test menunggu dengan timeout.

type socNotifRecord struct {
	userID uint64
	ntype  string
	title  string
	body   string
	data   map[string]any
}

type socFakeNotifSvc struct {
	services.NotificationService

	mu      sync.Mutex
	created []socNotifRecord
	fired   chan socNotifRecord
	err     error
}

func newSocFakeNotifSvc() *socFakeNotifSvc {
	return &socFakeNotifSvc{fired: make(chan socNotifRecord, 64)}
}

func (f *socFakeNotifSvc) Create(in services.CreateNotificationInput) (*models.Notification, error) {
	rec := socNotifRecord{
		userID: in.UserID, ntype: in.Type, title: in.Title, body: in.Body, data: in.Data,
	}
	f.mu.Lock()
	f.created = append(f.created, rec)
	f.mu.Unlock()
	f.fired <- rec
	return nil, f.err
}

func (f *socFakeNotifSvc) waitFor(t *testing.T, n int) []socNotifRecord {
	t.Helper()
	for i := 0; i < n; i++ {
		select {
		case <-f.fired:
		case <-time.After(2 * time.Second):
			t.Fatalf("hanya %d/%d notifikasi tiba tepat waktu", i, n)
		}
	}
	f.mu.Lock()
	defer f.mu.Unlock()
	return append([]socNotifRecord(nil), f.created...)
}

func (f *socFakeNotifSvc) expectSilence(t *testing.T) {
	t.Helper()
	select {
	case rec := <-f.fired:
		t.Fatalf("notifikasi tak terduga: user %d tipe %q", rec.userID, rec.ntype)
	case <-time.After(150 * time.Millisecond):
	}
}

type socFakeSocialSvc struct {
	services.SocialService

	followErr       error
	unfollowErr     error
	toggleFollowing bool
	toggleErr       error
	liked            bool
	likeErr          error
	likeCreated      bool
	comment          *models.Comment
	commentErr       error
	commentLikeErr   error
	commentLiked     bool
	commentLikeCount int64
}

func (f *socFakeSocialSvc) Follow(followerID, followedID uint64) error { return f.followErr }
func (f *socFakeSocialSvc) Unfollow(followerID, followedID uint64) error {
	return f.unfollowErr
}
func (f *socFakeSocialSvc) ToggleFollow(followerID, followedID uint64) (bool, error) {
	return f.toggleFollowing, f.toggleErr
}
func (f *socFakeSocialSvc) LikeSeries(userID, seriesID uint64) (bool, bool, error) {
	return f.liked, f.likeCreated, f.likeErr
}
func (f *socFakeSocialSvc) ToggleEpisodeLike(userID, episodeID uint64) (bool, error) {
	return f.liked, f.likeErr
}
func (f *socFakeSocialSvc) CreateComment(userID uint64, in services.CreateCommentInput) (*models.Comment, error) {
	if f.commentErr != nil {
		return nil, f.commentErr
	}
	return f.comment, nil
}
func (f *socFakeSocialSvc) ToggleCommentLike(userID, commentID uint64) (bool, int64, error) {
	if f.commentLikeErr != nil {
		return false, 0, f.commentLikeErr
	}
	liked := f.commentLiked
	count := f.commentLikeCount
	if liked {
		count++
	}
	return liked, count, nil
}

type socFakeOwners struct {
	services.OwnerResolver

	episodeOwner   uint64
	episodeSeries  uint64
	episodeTitle   string
	episodeErr     error
	seriesOwner    uint64
	seriesTitle    string
	seriesErr      error
	commentOwner   uint64
	commentEpisode uint64
	commentErr     error
	actors         map[uint64]services.ActorIdentity
}

func (f *socFakeOwners) ResolveActorIdentity(userID uint64, role string) services.ActorIdentity {
	if f.actors == nil {
		return services.ActorIdentity{}
	}
	return f.actors[userID]
}

func (f *socFakeOwners) EpisodeOwner(episodeID uint64) (uint64, uint64, string, error) {
	if f.episodeErr != nil {
		return 0, 0, "", f.episodeErr
	}
	return f.episodeOwner, f.episodeSeries, f.episodeTitle, nil
}

func (f *socFakeOwners) SeriesOwner(seriesID uint64) (uint64, string, error) {
	if f.seriesErr != nil {
		return 0, "", f.seriesErr
	}
	return f.seriesOwner, f.seriesTitle, nil
}

func (f *socFakeOwners) CommentOwner(commentID uint64) (uint64, uint64, error) {
	if f.commentErr != nil {
		return 0, 0, f.commentErr
	}
	return f.commentOwner, f.commentEpisode, nil
}

// ToggleCommentLike berjalan lewat raw SQL. DryRun + ConnPool mati (pola
// repositories/list_order_test.go) membuat query tersusun tanpa menyentuh DB;
// baris hasil selalu kosong sehingga COUNT = 0 → jalur "baru saja suka".
var errSocDeadPool = errors.New("social_controller_notify_test: DryRun tidak boleh menyentuh ConnPool")

type socDeadConnPool struct{}

func (socDeadConnPool) PrepareContext(context.Context, string) (*sql.Stmt, error) {
	return nil, errSocDeadPool
}
func (socDeadConnPool) ExecContext(context.Context, string, ...any) (sql.Result, error) {
	return nil, errSocDeadPool
}
func (socDeadConnPool) QueryContext(context.Context, string, ...any) (*sql.Rows, error) {
	return nil, errSocDeadPool
}
func (socDeadConnPool) QueryRowContext(context.Context, string, ...any) *sql.Row { return nil }

func socDryRunDB(t *testing.T) *gorm.DB {
	t.Helper()
	db, err := gorm.Open(postgres.New(postgres.Config{Conn: socDeadConnPool{}}), &gorm.Config{
		DryRun:                 true,
		DisableAutomaticPing:   true,
		SkipDefaultTransaction: true,
	})
	if err != nil {
		t.Fatalf("gorm.Open DryRun: %v", err)
	}
	return db
}

// socCall menjalankan satu handler dengan user_id dan path param given.
func socCall(t *testing.T, ctrl *SocialController, handler func(*gin.Context),
	userID uint, params gin.Params, body any,
) (int, map[string]any) {
	t.Helper()

	w := httptest.NewRecorder()
	c, _ := gin.CreateTestContext(w)
	c.Params = params
	c.Set("user_id", userID)

	var reader io.Reader
	if body != nil {
		raw, err := json.Marshal(body)
		if err != nil {
			t.Fatalf("marshal body: %v", err)
		}
		reader = strings.NewReader(string(raw))
	}
	c.Request = httptest.NewRequest(http.MethodPost, "/", reader)
	if body != nil {
		c.Request.Header.Set("Content-Type", "application/json")
	}

	handler(c)

	var decoded map[string]any
	_ = json.Unmarshal(w.Body.Bytes(), &decoded)
	return w.Code, decoded
}

func socID(v string) gin.Params { return gin.Params{{Key: "id", Value: v}} }

// ─── new_follower ────────────────────────────────────────────────────────────

func TestFollowEmitsNewFollowerOnce(t *testing.T) {
	notif := newSocFakeNotifSvc()
	ctrl := NewSocialController(&socFakeSocialSvc{}, nil, nil, notif, &socFakeOwners{})

	code, _ := socCall(t, ctrl, ctrl.Follow, 5, socID("7"), nil)
	if code != http.StatusOK {
		t.Fatalf("status = %d", code)
	}
	recs := notif.waitFor(t, 1)
	notif.expectSilence(t)

	rec := recs[0]
	if rec.userID != 7 || rec.ntype != "new_follower" {
		t.Fatalf("recipient/tipe = (%d, %q), ingin (7, new_follower)", rec.userID, rec.ntype)
	}
	if rec.data["user_id"] != uint64(5) {
		t.Errorf("data = %v, ingin user_id 5", rec.data)
	}
	if rec.title == "" || rec.body == "" {
		t.Errorf("title/body kosong: %q %q", rec.title, rec.body)
	}
}

func TestFollowServiceErrorEmitsNothing(t *testing.T) {
	notif := newSocFakeNotifSvc()
	svc := &socFakeSocialSvc{followErr: errors.New("conflict")}
	ctrl := NewSocialController(svc, nil, nil, notif, &socFakeOwners{})

	code, _ := socCall(t, ctrl, ctrl.Follow, 5, socID("7"), nil)
	if code == http.StatusOK {
		t.Errorf("Follow gagal tapi status 200")
	}
	notif.expectSilence(t)
}

func TestUnfollowEmitsNothing(t *testing.T) {
	notif := newSocFakeNotifSvc()
	ctrl := NewSocialController(&socFakeSocialSvc{}, nil, nil, notif, &socFakeOwners{})

	code, _ := socCall(t, ctrl, ctrl.Unfollow, 5, socID("7"), nil)
	if code != http.StatusOK {
		t.Fatalf("status = %d", code)
	}
	notif.expectSilence(t)
}

func TestToggleFollowOnEmitsOffStaysSilent(t *testing.T) {
	notif := newSocFakeNotifSvc()
	svc := &socFakeSocialSvc{toggleFollowing: true}
	ctrl := NewSocialController(svc, nil, nil, notif, &socFakeOwners{})

	code, _ := socCall(t, ctrl, ctrl.ToggleFollow, 5, gin.Params{{Key: "userId", Value: "7"}}, nil)
	if code != http.StatusOK {
		t.Fatalf("status = %d", code)
	}
	recs := notif.waitFor(t, 1)
	if recs[0].ntype != "new_follower" || recs[0].userID != 7 {
		t.Errorf("rec = %+v", recs[0])
	}

	// Transisi negatif (unfollow via toggle) tidak boleh berbunyi.
	svc.toggleFollowing = false
	_, _ = socCall(t, ctrl, ctrl.ToggleFollow, 5, gin.Params{{Key: "userId", Value: "7"}}, nil)
	notif.expectSilence(t)
}

// Self-follow tidak pernah dinotifikasi. Jalur HTTP-nya sudah ditolak service,
// jadi guard controller diuji langsung.
func TestSelfFollowNeverNotifies(t *testing.T) {
	notif := newSocFakeNotifSvc()
	ctrl := NewSocialController(&socFakeSocialSvc{}, nil, nil, notif, &socFakeOwners{})
	ctrl.notifyNewFollower(5, 5)
	notif.expectSilence(t)
}

// ─── series_like ─────────────────────────────────────────────────────────────

func TestSeriesLikeFirstLikeEmitsOnce(t *testing.T) {
	notif := newSocFakeNotifSvc()
	svc := &socFakeSocialSvc{liked: true, likeCreated: true}
	owners := &socFakeOwners{seriesOwner: 42, seriesTitle: "Senja Digital"}
	ctrl := NewSocialController(svc, nil, nil, notif, owners)

	code, _ := socCall(t, ctrl, ctrl.LikeSeries, 7, socID("5"), nil)
	if code != http.StatusOK {
		t.Fatalf("status = %d", code)
	}
	recs := notif.waitFor(t, 1)
	notif.expectSilence(t)

	rec := recs[0]
	if rec.userID != 42 || rec.ntype != "series_like" {
		t.Fatalf("rec = %+v", rec)
	}
	if rec.data["series_id"] != uint64(5) || rec.data["user_id"] != uint64(7) {
		t.Errorf("data = %v", rec.data)
	}
	if !strings.Contains(rec.body, "Senja Digital") {
		t.Errorf("body tidak memuat judul seri: %q", rec.body)
	}
}

func TestSeriesLikeRepeatPressEmitsNothing(t *testing.T) {
	notif := newSocFakeNotifSvc()
	// created=false: like sudah pernah tersimpan, jadi tidak ada notifikasi baru.
	svc := &socFakeSocialSvc{liked: true, likeCreated: false}
	ctrl := NewSocialController(svc, nil, nil, notif, &socFakeOwners{seriesOwner: 42, seriesTitle: "Senja Digital"})

	code, _ := socCall(t, ctrl, ctrl.LikeSeries, 7, socID("5"), nil)
	if code != http.StatusOK {
		t.Fatalf("status = %d", code)
	}
	notif.expectSilence(t)
}

func TestSeriesLikeSelfLikeAndBrokenOwnerSkipped(t *testing.T) {
	notif := newSocFakeNotifSvc()
	svc := &socFakeSocialSvc{liked: true, likeCreated: true}

	// Author menyukai serinya sendiri.
	ctrl := NewSocialController(svc, nil, nil, notif, &socFakeOwners{seriesOwner: 7})
	_, _ = socCall(t, ctrl, ctrl.LikeSeries, 7, socID("5"), nil)
	notif.expectSilence(t)

	// Lookup pemilik gagal → notifikasi dilewati, aksi user tetap sukses.
	brokenNotif := newSocFakeNotifSvc()
	ctrl = NewSocialController(svc, nil, nil, brokenNotif, &socFakeOwners{seriesErr: errors.New("db mati")})
	code, _ := socCall(t, ctrl, ctrl.LikeSeries, 7, socID("5"), nil)
	if code != http.StatusOK {
		t.Errorf("status = %d, ingin aksi tidak digagalkan", code)
	}
	brokenNotif.expectSilence(t)
}

// ─── episode_like ────────────────────────────────────────────────────────────

func TestEpisodeLikeBothRoutesEmit(t *testing.T) {
	owners := &socFakeOwners{episodeOwner: 42, episodeSeries: 5, episodeTitle: "Babak Dua"}

	for _, tc := range []struct {
		name   string
		pick   func(*SocialController) func(*gin.Context)
		params gin.Params
	}{
		{"flat", func(c *SocialController) func(*gin.Context) { return c.ToggleEpisodeLike }, socID("11")},
		{"nested", func(c *SocialController) func(*gin.Context) { return c.ToggleEpisodeLikeNested },
			gin.Params{{Key: "episodeId", Value: "11"}}},
	} {
		t.Run(tc.name, func(t *testing.T) {
			notif := newSocFakeNotifSvc()
			svc := &socFakeSocialSvc{liked: true}
			ctrl := NewSocialController(svc, nil, nil, notif, owners)
			handler := tc.pick(ctrl)

			code, _ := socCall(t, ctrl, handler, 7, tc.params, nil)
			if code != http.StatusOK {
				t.Fatalf("status = %d", code)
			}
			recs := notif.waitFor(t, 1)
			notif.expectSilence(t)

			rec := recs[0]
			if rec.userID != 42 || rec.ntype != "episode_like" {
				t.Fatalf("rec = %+v", rec)
			}
			if rec.data["episode_id"] != uint64(11) || rec.data["series_id"] != uint64(5) ||
				rec.data["user_id"] != uint64(7) {
				t.Errorf("data = %v", rec.data)
			}

			// Unlike lewat route yang sama: senyap.
			svc.liked = false
			_, _ = socCall(t, ctrl, handler, 7, tc.params, nil)
			notif.expectSilence(t)
		})
	}
}

func TestEpisodeLikeSelfLikeSkipped(t *testing.T) {
	notif := newSocFakeNotifSvc()
	// Pembuat like adalah author episode itu sendiri.
	owners := &socFakeOwners{episodeOwner: 7, episodeSeries: 5}
	ctrl := NewSocialController(&socFakeSocialSvc{liked: true}, nil, nil, notif, owners)

	_, _ = socCall(t, ctrl, ctrl.ToggleEpisodeLike, 7, socID("11"), nil)
	notif.expectSilence(t)
}

// ─── new_comment / comment_reply ─────────────────────────────────────────────

func TestCreateTopLevelCommentEmitsNewCommentToEpisodeAuthor(t *testing.T) {
	notif := newSocFakeNotifSvc()
	comment := &models.Comment{ID: 31, UserID: 7, EpisodeID: 11}
	svc := &socFakeSocialSvc{comment: comment}
	owners := &socFakeOwners{episodeOwner: 42, episodeSeries: 5, episodeTitle: "Babak Dua"}
	ctrl := NewSocialController(svc, nil, nil, notif, owners)

	code, _ := socCall(t, ctrl, ctrl.CreateComment, 7, socID("11"),
		dto.CreateCommentRequest{Content: "Keren banget!"})
	if code != http.StatusCreated {
		t.Fatalf("status = %d", code)
	}
	recs := notif.waitFor(t, 1)
	notif.expectSilence(t)

	rec := recs[0]
	if rec.userID != 42 || rec.ntype != "new_comment" {
		t.Fatalf("rec = %+v", rec)
	}
	want := map[string]any{"comment_id": uint64(31), "episode_id": uint64(11),
		"series_id": uint64(5), "user_id": uint64(7)}
	for k, v := range want {
		if rec.data[k] != v {
			t.Errorf("data[%q] = %v, ingin %v (semua: %v)", k, rec.data[k], v, rec.data)
		}
	}
}

func TestAuthorCommentingOnOwnEpisodeDoesNotNotify(t *testing.T) {
	notif := newSocFakeNotifSvc()
	comment := &models.Comment{ID: 31, UserID: 42, EpisodeID: 11}
	owners := &socFakeOwners{episodeOwner: 42, episodeSeries: 5}
	ctrl := NewSocialController(&socFakeSocialSvc{comment: comment}, nil, nil, notif, owners)

	_, _ = socCall(t, ctrl, ctrl.CreateComment, 42, socID("11"),
		dto.CreateCommentRequest{Content: "Catatan author"})
	notif.expectSilence(t)
}

func TestReplyEmitsCommentReplyToParentOwner(t *testing.T) {
	notif := newSocFakeNotifSvc()
	parentID := uint64(9)
	comment := &models.Comment{ID: 32, UserID: 7, EpisodeID: 11, ParentID: &parentID}
	owners := &socFakeOwners{
		commentOwner: 66, commentEpisode: 11, // pemilik komentar induk
		episodeOwner: 42, episodeSeries: 5,
	}
	ctrl := NewSocialController(&socFakeSocialSvc{comment: comment}, nil, nil, notif, owners)

	code, _ := socCall(t, ctrl, ctrl.CreateComment, 7, socID("11"),
		dto.CreateCommentRequest{Content: "Balasan", ParentID: &parentID})
	if code != http.StatusCreated {
		t.Fatalf("status = %d", code)
	}
	recs := notif.waitFor(t, 1)
	notif.expectSilence(t)

	rec := recs[0]
	if rec.userID != 66 || rec.ntype != "comment_reply" {
		t.Fatalf("rec = %+v, ingin recipient pemilik komentar induk", rec)
	}
	if rec.data["comment_id"] != uint64(9) || rec.data["reply_id"] != uint64(32) ||
		rec.data["episode_id"] != uint64(11) || rec.data["series_id"] != uint64(5) ||
		rec.data["user_id"] != uint64(7) {
		t.Errorf("data = %v", rec.data)
	}
}

func TestReplyToYourOwnCommentDoesNotNotify(t *testing.T) {
	notif := newSocFakeNotifSvc()
	parentID := uint64(9)
	comment := &models.Comment{ID: 32, UserID: 7, EpisodeID: 11, ParentID: &parentID}
	// Pemilik komentar induk = commenter itu sendiri.
	owners := &socFakeOwners{commentOwner: 7, commentEpisode: 11}
	ctrl := NewSocialController(&socFakeSocialSvc{comment: comment}, nil, nil, notif, owners)

	_, _ = socCall(t, ctrl, ctrl.CreateComment, 7, socID("11"),
		dto.CreateCommentRequest{Content: "Sunting", ParentID: &parentID})
	notif.expectSilence(t)
}

// ─── comment_like ────────────────────────────────────────────────────────────

func TestToggleCommentLikeEmitsToCommentOwner(t *testing.T) {
	notif := newSocFakeNotifSvc()
	owners := &socFakeOwners{commentOwner: 66, commentEpisode: 11, episodeSeries: 5}
	ctrl := NewSocialController(&socFakeSocialSvc{commentLiked: true}, socDryRunDB(t), nil, notif, owners)

	code, _ := socCall(t, ctrl, ctrl.ToggleCommentLike, 7, socID("3"), nil)
	if code != http.StatusOK {
		t.Fatalf("status = %d", code)
	}
	recs := notif.waitFor(t, 1)
	notif.expectSilence(t)

	rec := recs[0]
	if rec.userID != 66 || rec.ntype != "comment_like" {
		t.Fatalf("rec = %+v", rec)
	}
	if rec.data["comment_id"] != uint64(3) || rec.data["episode_id"] != uint64(11) ||
		rec.data["series_id"] != uint64(5) || rec.data["user_id"] != uint64(7) {
		t.Errorf("data = %v", rec.data)
	}
}

func TestCommentLikeSelfLikeAndUnlikeSkipped(t *testing.T) {
	notif := newSocFakeNotifSvc()
	// Self-like: pemilik komentar = yang memberi like.
	owners := &socFakeOwners{commentOwner: 7, commentEpisode: 11}
	ctrl := NewSocialController(&socFakeSocialSvc{commentLiked: true}, socDryRunDB(t), nil, notif, owners)
	_, _ = socCall(t, ctrl, ctrl.ToggleCommentLike, 7, socID("3"), nil)
	notif.expectSilence(t)

	// Unlike (liked == false) tidak pernah berbunyi; jalur raw SQL tidak bisa
	// menghasilkan liked=false tanpa DB, jadi guard-nya diuji langsung.
	ctrl.notifyCommentLike(7, 3, false)
	notif.expectSilence(t)
}

// ─── ketahanan pipeline ──────────────────────────────────────────────────────

// Kegagalan Create tidak boleh mengubah hasil handler apa pun.
func TestNotificationFailureNeverChangesHandlerOutcome(t *testing.T) {
	notif := newSocFakeNotifSvc()
	notif.err = errors.New("notification store mati")
	owners := &socFakeOwners{seriesOwner: 42, episodeOwner: 42, episodeSeries: 5, commentOwner: 66}
	ctrl := NewSocialController(&socFakeSocialSvc{
		liked:        true,
		likeCreated:  true,
		commentLiked: true,
		comment:      &models.Comment{ID: 31, UserID: 7, EpisodeID: 11},
	}, socDryRunDB(t), nil, notif, owners)

	if code, _ := socCall(t, ctrl, ctrl.Follow, 5, socID("7"), nil); code != http.StatusOK {
		t.Errorf("Follow = %d", code)
	}
	if code, _ := socCall(t, ctrl, ctrl.LikeSeries, 7, socID("5"), nil); code != http.StatusOK {
		t.Errorf("LikeSeries = %d", code)
	}
	if code, _ := socCall(t, ctrl, ctrl.CreateComment, 7, socID("11"),
		dto.CreateCommentRequest{Content: "Halo"}); code != http.StatusCreated {
		t.Errorf("CreateComment = %d", code)
	}
	if code, _ := socCall(t, ctrl, ctrl.ToggleCommentLike, 7, socID("3"), nil); code != http.StatusOK {
		t.Errorf("ToggleCommentLike = %d", code)
	}
	notif.waitFor(t, 4) // keempatnya tetap DICOBA meski Create gagal
}

// Notifikasi boleh tidak terpasang sama sekali (notifSvc/owners nil) - semua
// handler harus tetap melayani aksi user.
func TestNilNotificationWiringKeepsHandlersWorking(t *testing.T) {
	ctrl := NewSocialController(&socFakeSocialSvc{
		liked:        true,
		commentLiked: true,
		comment:      &models.Comment{ID: 31, UserID: 7, EpisodeID: 11},
	}, socDryRunDB(t), nil, nil, nil)

	if code, _ := socCall(t, ctrl, ctrl.Follow, 5, socID("7"), nil); code != http.StatusOK {
		t.Errorf("Follow = %d", code)
	}
	if code, _ := socCall(t, ctrl, ctrl.LikeSeries, 7, socID("5"), nil); code != http.StatusOK {
		t.Errorf("LikeSeries = %d", code)
	}
	if code, _ := socCall(t, ctrl, ctrl.ToggleEpisodeLike, 7, socID("11"), nil); code != http.StatusOK {
		t.Errorf("ToggleEpisodeLike = %d", code)
	}
	if code, _ := socCall(t, ctrl, ctrl.CreateComment, 7, socID("11"),
		dto.CreateCommentRequest{Content: "Halo"}); code != http.StatusCreated {
		t.Errorf("CreateComment = %d", code)
	}
	if code, _ := socCall(t, ctrl, ctrl.ToggleCommentLike, 7, socID("3"), nil); code != http.StatusOK {
		t.Errorf("ToggleCommentLike = %d", code)
	}
}

func TestFollowIncludesReaderNameAndBacklinkInNotification(t *testing.T) {
	notif := newSocFakeNotifSvc()
	owners := &socFakeOwners{
		actors: map[uint64]services.ActorIdentity{
			10: {DisplayName: "Rina Readers", Username: "rina_baca"},
		},
	}
	ctrl := NewSocialController(&socFakeSocialSvc{}, nil, nil, notif, owners)

	code, _ := socCall(t, ctrl, ctrl.Follow, 10, socID("7"), nil)
	if code != http.StatusOK {
		t.Fatalf("status = %d", code)
	}
	recs := notif.waitFor(t, 1)
	notif.expectSilence(t)

	rec := recs[0]
	if !strings.Contains(rec.title, "Rina Readers") {
		t.Errorf("title = %q, ingin memuat nama reader", rec.title)
	}
	if !strings.Contains(rec.body, "Rina Readers") || !strings.Contains(rec.body, "@rina_baca") {
		t.Errorf("body = %q, ingin memuat nama dan username reader", rec.body)
	}
	if rec.data["follower_id"] != uint64(10) || rec.data["follower_name"] != "Rina Readers" ||
		rec.data["follower_username"] != "rina_baca" || rec.data["action_url"] != "/u/10" {
		t.Errorf("data = %v, ingin follower_id/follower_name/follower_username/action_url terisi", rec.data)
	}
}
