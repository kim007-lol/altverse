package database

import (
	_ "embed"
	"fmt"
	"gorm.io/gorm"
)

//go:embed ai_routing_schema.sql
var aiRoutingSchemaSQL string

// EnsureAIRoutingSchema installs only additive tables/indexes. Runtime Admin
// changes are ordinary encrypted row writes, never schema changes or restarts.
func EnsureAIRoutingSchema(db *gorm.DB) error {
	if db == nil {
		return fmt.Errorf("AI routing database unavailable")
	}
	for _, statement := range aiSchemaStatements(aiRoutingSchemaSQL) {
		if err := db.Exec(statement).Error; err != nil {
			return err
		}
	}
	return nil
}
