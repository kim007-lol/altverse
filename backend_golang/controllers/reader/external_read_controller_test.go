package reader

import (
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"aureader/backend/config"
	"aureader/backend/helper"
	"aureader/backend/models"
	"aureader/backend/services"
	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

type externalReadActivity struct {
	services.ActivityService
	count int
}

func (a *externalReadActivity) Record(uint64, string) { a.count++ }

func TestExternalQualifiedReadRequiresElapsedTokenAndCurrentApprovedSnapshot(t *testing.T) {
	prior := config.App
	config.App = &config.Config{JWTSecret: strings.Repeat("reader-test-key", 4)}
	t.Cleanup(func() { config.App = prior })
	for _, tc := range []struct {
		name                      string
		age                       time.Duration
		stale, revoked            bool
		guest, owner, priceRaised bool
		want                      int
	}{
		{name: "qualified", age: 16 * time.Second, want: 200},
		{name: "guest no XP", age: 16 * time.Second, guest: true, want: 200},
		{name: "own episode no XP", age: 16 * time.Second, owner: true, want: 200},
		{name: "price raised during request", age: 16 * time.Second, priceRaised: true, want: 403},
		{name: "too early", age: time.Second, want: 425},
		{name: "changed source", age: 16 * time.Second, stale: true, want: 409},
		{name: "review revoked", age: 16 * time.Second, revoked: true, want: 404},
	} {
		t.Run(tc.name, func(t *testing.T) {
			gin.SetMode(gin.TestMode)
			db := newDryRunDB(t)
			pool := &proofTxPool{}
			db.Config.ConnPool = pool
			db.Statement.ConnPool = pool
			source := "https://story.pages.dev/part"
			ep := &models.Episode{ID: 11, SeriesID: 1, Status: "published", ModernSourceType: "external_link", ExternalURL: &source, ExternalURLNormalized: &source, ExternalRevision: 3, ExternalReviewStatus: "approved"}
			svc := &fakeModernEpisodeSvc{ep: ep, series: &models.Series{ID: 1, AuType: "modern", Status: "published", AuthorID: 42}}
			uid := uint64(7)
			if tc.guest {
				uid = 0
			}
			if tc.owner {
				svc.series.AuthorID = uid
			}
			activity := &externalReadActivity{}
			ctrl := NewReadingController(svc, nil, &visibilityUnlock{}, nil, activity)
			writes, logs := 0, 0
			seriesLocked := false
			db.Callback().Query().After("gorm:query").Register("test:external_read", func(tx *gorm.DB) {
				switch dest := tx.Statement.Dest.(type) {
				case *models.Episode:
					if !seriesLocked {
						t.Error("qualified read lock order must match series then episode")
					}
					*dest = *ep
					if !strings.Contains(tx.Statement.SQL.String(), "FOR UPDATE") {
						t.Error("qualified read must lock current source")
					}
					if tc.stale {
						dest.ExternalRevision = 4
					}
					if tc.revoked {
						dest.ExternalReviewStatus = "rejected"
					}
					if tc.priceRaised {
						dest.PriceCoins = 10
					}
					tx.RowsAffected = 1
				case *models.Series:
					seriesLocked = true
					*dest = *svc.series
					tx.RowsAffected = 1
				case *int64:
					*dest = int64(logs)
					tx.RowsAffected = 1
				}
			})
			db.Callback().Create().After("gorm:create").Register("test:qualified_log", func(tx *gorm.DB) {
				writes++
				if tx.Statement.Table == "trc_views_log" {
					logs++
				}
				tx.RowsAffected = 1
			})
			db.Callback().Update().After("gorm:update").Register("test:qualified_counter", func(tx *gorm.DB) { writes++; tx.RowsAffected = 1 })
			peer := helper.ExternalReadPeer("203.0.113.7", "test-agent")
			token, err := helper.GenerateExternalReadToken(uid, 1, 11, 3, source, peer, time.Now().Add(-tc.age))
			if err != nil {
				t.Fatal(err)
			}
			call := func() *httptest.ResponseRecorder {
				w := httptest.NewRecorder()
				c, _ := gin.CreateTestContext(w)
				c.Params = gin.Params{{Key: "id", Value: "1"}, {Key: "episodeId", Value: "11"}}
				c.Set("user_id", uint(uid))
				c.Request = httptest.NewRequest("POST", "/reader/series/1/episodes/11/external-read", strings.NewReader(`{"token":"`+token+`"}`))
				c.Request.RemoteAddr = "203.0.113.7:1234"
				c.Request.Header.Set("User-Agent", "test-agent")
				c.Request.Header.Set("Content-Type", "application/json")
				ctrl.ExternalReadHandler(db)(c)
				return w
			}
			w := call()
			if w.Code != tc.want {
				t.Fatalf("status=%d want=%d body=%s", w.Code, tc.want, w.Body.String())
			}
			if tc.want != 200 {
				if writes != 0 || activity.count != 0 {
					t.Fatalf("unqualified read recorded activity: writes=%d xp=%d", writes, activity.count)
				}
				return
			}
			wantActivity := 1
			if tc.owner || tc.guest {
				wantActivity = 0
			}
			if logs != 1 || activity.count != wantActivity {
				t.Fatalf("qualified read not recorded exactly once: logs=%d xp=%d", logs, activity.count)
			}
			w = call()
			if w.Code != 200 || logs != 1 || activity.count != wantActivity {
				t.Fatalf("replay farmed another qualified read: status=%d logs=%d xp=%d", w.Code, logs, activity.count)
			}
		})
	}
}
