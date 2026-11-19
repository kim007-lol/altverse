package database

import (
	_ "embed"
	"fmt"
	"gorm.io/gorm"
	"strings"
)

//go:embed ai_schema.sql
var aiSchemaSQL string

func aiSchemaStatements(raw string) []string {
	lines := []string{}
	for _, line := range strings.Split(raw, "\n") {
		if !strings.HasPrefix(strings.TrimSpace(line), "--") {
			lines = append(lines, line)
		}
	}
	statements := []string{}
	for _, statement := range strings.Split(strings.Join(lines, "\n"), ";") {
		if strings.TrimSpace(statement) != "" {
			statements = append(statements, statement)
		}
	}
	return statements
}

// EnsureAIStudioSchema runs only additive DDL, before HTTP listeners/workers.
func EnsureAIStudioSchema(db *gorm.DB) error {
	if db == nil {
		return fmt.Errorf("AI database unavailable")
	}
	for _, statement := range aiSchemaStatements(aiSchemaSQL) {
		if strings.TrimSpace(statement) != "" {
			if err := db.Exec(statement).Error; err != nil {
				return err
			}
		}
	}
	return nil
}
