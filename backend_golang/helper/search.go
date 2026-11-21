package helper

import "strings"

var likeLiterals = strings.NewReplacer(`\`, `\\`, `%`, `\%`, `_`, `\_`)

// ContainsILike matches text literally under PostgreSQL's default LIKE escape rules.
func ContainsILike(text string) string {
	return "%" + likeLiterals.Replace(text) + "%"
}
