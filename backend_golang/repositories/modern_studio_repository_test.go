package repositories

import (
	"aureader/backend/models"
	"database/sql/driver"
	"errors"
	"regexp"
	"strings"
	"testing"
)

func modernParentStep() episodeSQLStep {
	return episodeSQLStep{pattern: `^SELECT .* FROM "cnt_series" WHERE .*author_id.*FOR UPDATE$`, columns: []string{"id"}, values: [][]driver.Value{{int64(5)}}}
}
func modernEpisodeStep(revision int64, published bool) episodeSQLStep {
	status := "draft"
	if published {
		status = "published"
	}
	return episodeSQLStep{pattern: `^SELECT .* FROM "cnt_episodes" WHERE .*FOR UPDATE$`, columns: []string{"id", "series_id", "modern_revision", "modern_draft", "status"}, values: [][]driver.Value{{int64(12), int64(5), revision, `{"r2_key":"au-modern/draft.json"}`, status}}}
}
func TestModernDraftAtomicPointerCommit(t *testing.T) {
	db := episodeTestDB(t, episodeSQLStep{pattern: "^BEGIN$"}, modernParentStep(), modernEpisodeStep(2, true), episodeSQLStep{pattern: `^UPDATE "cnt_episodes" SET .*"modern_draft".*"modern_published".*"modern_revision".*WHERE id`, check: func(args []driver.NamedValue) {
		var all []string
		for _, a := range args {
			if v, ok := a.Value.(string); ok {
				all = append(all, v)
			}
		}
		if !strings.Contains(strings.Join(all, " "), "draft-new") || !strings.Contains(strings.Join(all, " "), "published-old") {
			t.Error("both pointers must be committed together")
		}
	}}, episodeSQLStep{pattern: "^COMMIT$"})
	base := "published-old"
	err := (&episodeRepository{db}).SaveModernDraft(12, 5, 42, 2, "draft-new", &base)
	if err != nil {
		t.Fatal(err)
	}
}
func TestModernStaleSaveRollsBackWithoutUpdate(t *testing.T) {
	db := episodeTestDB(t, episodeSQLStep{pattern: "^BEGIN$"}, modernParentStep(), modernEpisodeStep(3, true), episodeSQLStep{pattern: "^ROLLBACK$"})
	err := (&episodeRepository{db}).SaveModernDraft(12, 5, 42, 2, "new", nil)
	if !errors.Is(err, ErrModernRevisionConflict) {
		t.Fatalf("expected conflict, got %v", err)
	}
}

func TestModernWritesRejectSourceSwitchedToExternalWhileWaitingForLock(t *testing.T) {
	for _, operation := range []string{"save", "publish", "clone"} {
		t.Run(operation, func(t *testing.T) {
			step := modernEpisodeStep(2, false)
			step.columns = append(step.columns, "modern_source_type")
			step.values[0] = append(step.values[0], "external_link")
			db := episodeTestDB(t, episodeSQLStep{pattern: "^BEGIN$"}, modernParentStep(), step, episodeSQLStep{pattern: "^ROLLBACK$"})
			repo := &episodeRepository{db}
			var err error
			switch operation {
			case "save":
				err = repo.SaveModernDraft(12, 5, 42, 2, "native-draft", nil)
			case "publish":
				err = repo.PublishModernDraft(12, 5, 42, 2)
			case "clone":
				err = repo.CreateModernClone(&models.Episode{SeriesID: 5}, 42, 12, 2, false)
			}
			if !errors.Is(err, ErrModernRevisionConflict) {
				t.Fatalf("stale native %s bypassed external mode: %v", operation, err)
			}
		})
	}
}

func TestExternalSourceMutationInvalidatesNativeRevisionAtomically(t *testing.T) {
	db := episodeTestDB(t,
		episodeSQLStep{pattern: "^BEGIN$"}, episodeParentLock(),
		episodeSQLStep{pattern: `^UPDATE "cnt_episodes" SET .*"modern_revision"=modern_revision \+ 1.* WHERE .*external_revision = \$\d+$`, check: func(args []driver.NamedValue) {
			if args[len(args)-1].Value != int64(4) {
				t.Errorf("expected source revision guard, args=%v", args)
			}
		}}, episodeSQLStep{pattern: "^COMMIT$"},
	)
	fields := map[string]any{"modern_source_type": "external_link", "external_revision": int64(5), "_external_expected_revision": int64(4), "status": "draft"}
	if err := (&episodeRepository{db}).UpdateFields(12, 5, fields, nil); err != nil {
		t.Fatal(err)
	}
}
func TestModernPublishSingleStatementAndRollback(t *testing.T) {
	db := episodeTestDB(t, episodeSQLStep{pattern: "^BEGIN$"}, modernParentStep(), modernEpisodeStep(4, false), episodeSQLStep{pattern: `^UPDATE "cnt_episodes" SET .*"modern_published".*"modern_published_revision".*"published_at".*"status".*WHERE id`, err: errors.New("write failed")}, episodeSQLStep{pattern: "^ROLLBACK$"})
	if err := (&episodeRepository{db}).PublishModernDraft(12, 5, 42, 4); err == nil {
		t.Fatal("write failure hidden")
	}
}
func TestModernCloneQuotaCheckedUnderLock(t *testing.T) {
	db := episodeTestDB(t, episodeSQLStep{pattern: "^BEGIN$"}, modernParentStep(), modernEpisodeStep(1, true), episodeSQLStep{pattern: "^" + regexp.QuoteMeta(`SELECT count(*) FROM "cnt_episodes"`), check: func(args []driver.NamedValue) {
		if len(args) != 1 || args[0].Value != int64(5) {
			t.Errorf("quota args %v", args)
		}
	}, columns: []string{"count"}, values: [][]driver.Value{{int64(3)}}}, episodeSQLStep{pattern: "^ROLLBACK$"})
	err := (&episodeRepository{db}).CreateModernClone(&models.Episode{SeriesID: 5}, 42, 12, 1, true)
	if !errors.Is(err, ErrModernEpisodeQuota) {
		t.Fatalf("quota bypass: %v", err)
	}
}

func TestModernEpisodeCreateQuotaCheckedUnderParentLock(t *testing.T) {
	db := episodeTestDB(t,
		episodeSQLStep{pattern: "^BEGIN$"},
		episodeParentLock(),
		episodeSQLStep{pattern: "^" + regexp.QuoteMeta(`SELECT count(*) FROM "cnt_episodes"`), check: func(args []driver.NamedValue) {
			if len(args) != 1 || args[0].Value != int64(5) {
				t.Errorf("quota args %v", args)
			}
		}, columns: []string{"count"}, values: [][]driver.Value{{int64(3)}}},
		episodeSQLStep{pattern: "^ROLLBACK$"},
	)
	err := (&episodeRepository{db}).CreateModernEpisodeWithQuota(&models.Episode{SeriesID: 5}, nil, true)
	if !errors.Is(err, ErrModernEpisodeQuota) {
		t.Fatalf("expected Free Author quota rejection, got %v", err)
	}
}

func TestModernEpisodeCreateProSkipsQuotaAndCreatesWithinLock(t *testing.T) {
	db := episodeTestDB(t,
		episodeSQLStep{pattern: "^BEGIN$"},
		episodeParentLock(),
		episodeSQLStep{pattern: "^" + regexp.QuoteMeta(`SELECT COALESCE(MAX(episode_number), 0) FROM "cnt_episodes"`), columns: []string{"coalesce"}, values: [][]driver.Value{{float64(7)}}},
		episodeInsert(),
		episodeSQLStep{pattern: "^COMMIT$"},
	)
	ep := &models.Episode{SeriesID: 5, Title: "Pro episode", Status: "draft"}
	if err := (&episodeRepository{db}).CreateModernEpisodeWithQuota(ep, nil, false); err != nil {
		t.Fatal(err)
	}
	if ep.EpisodeNumber != 8 || ep.ID != 11 {
		t.Fatalf("episode identity invalid: %+v", ep)
	}
}

func TestModernCloneInsertsOnlyAfterNumberAndQuota(t *testing.T) {
	db := episodeTestDB(t, episodeSQLStep{pattern: "^BEGIN$"}, modernParentStep(), modernEpisodeStep(1, true), episodeSQLStep{pattern: "^" + regexp.QuoteMeta(`SELECT count(*) FROM "cnt_episodes"`), check: func(args []driver.NamedValue) {
		if len(args) != 1 || args[0].Value != int64(5) {
			t.Errorf("quota args %v", args)
		}
	}, columns: []string{"count"}, values: [][]driver.Value{{int64(2)}}}, episodeSQLStep{pattern: "^" + regexp.QuoteMeta(`SELECT COALESCE(MAX(episode_number), 0) FROM "cnt_episodes"`), columns: []string{"coalesce"}, values: [][]driver.Value{{float64(7)}}}, episodeInsert(), episodeSQLStep{pattern: "^COMMIT$"})
	ref := "r2://au-modern/clone.json"
	ep := &models.Episode{SeriesID: 5, Title: "Clone", Status: "draft", ModernDraft: &ref, ModernRevision: 1}
	if err := (&episodeRepository{db}).CreateModernClone(ep, 42, 12, 1, true); err != nil {
		t.Fatal(err)
	}
	if ep.EpisodeNumber != 8 || ep.ID != 11 {
		t.Fatalf("clone identity invalid: %+v", ep)
	}
}
