package repositories

import (
	"context"
	"database/sql/driver"
	"testing"
)

func TestClassicTemplatesUpdateOnlyOwnedSeriesColumn(t *testing.T) {
	db := episodeTestDB(t, episodeSQLStep{pattern: "^BEGIN$"}, episodeSQLStep{pattern: `^UPDATE "cnt_series" SET "classic_templates"=.*"updated_at"=.*WHERE id = .*author_id = .*deleted_at IS NULL`, check: func(args []driver.NamedValue) {
		if len(args) != 4 || args[0].Value != "r2://classic/templates/one.json" || args[2].Value != int64(5) || args[3].Value != int64(42) {
			t.Errorf("ownership/pointer args %v", args)
		}
	}}, episodeSQLStep{pattern: "^COMMIT$"})
	if err := (&seriesRepository{db}).SaveClassicTemplates(context.Background(), 5, 42, "r2://classic/templates/one.json"); err != nil {
		t.Fatal(err)
	}
}
