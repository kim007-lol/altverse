package accountstate

import (
	"regexp"
)

var sqlAlias = regexp.MustCompile(`^[a-z_][a-z0-9_]*$`)

// ActiveSQL takes an internal table alias, never request input. Use the same
// predicate for public visibility and fresh authentication after a timed ban.
func ActiveSQL(alias string) string {
	if !sqlAlias.MatchString(alias) {
		panic("invalid internal account table alias")
	}
	return alias + ".deleted_at IS NULL AND " + alias + ".account_erased_at IS NULL AND (" + alias + ".banned_until IS NULL OR " + alias + ".banned_until <= CURRENT_TIMESTAMP)"
}

// SeriesAuthorSQL does not multiply rows, preserving pagination and aggregates.
func SeriesAuthorSQL(seriesAlias string) string {
	if !sqlAlias.MatchString(seriesAlias) {
		panic("invalid internal series table alias")
	}
	return "EXISTS (SELECT 1 FROM usr_users AS visible_author WHERE visible_author.id = " + seriesAlias + ".author_id AND " + ActiveSQL("visible_author") + ")"
}

func EpisodeParentSQL(episodeAlias string) string {
	if !sqlAlias.MatchString(episodeAlias) {
		panic("invalid internal episode table alias")
	}
	return "EXISTS (SELECT 1 FROM cnt_series AS visible_series WHERE visible_series.id = " + episodeAlias + ".series_id AND visible_series.deleted_at IS NULL AND " + SeriesAuthorSQL("visible_series") + ")"
}
