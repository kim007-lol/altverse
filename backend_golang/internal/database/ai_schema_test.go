package database

import (
	"os"
	"strings"
	"testing"
)

func TestAISchemaBootstrapIgnoresSemicolonsInComments(t *testing.T) {
	statements := aiSchemaStatements("-- explanation; must never execute\nCREATE TABLE IF NOT EXISTS demo(id BIGINT);\n-- comment\nCREATE INDEX IF NOT EXISTS idx_demo ON demo(id);")
	if len(statements) != 2 || !strings.HasPrefix(strings.TrimSpace(statements[0]), "CREATE TABLE") || !strings.HasPrefix(strings.TrimSpace(statements[1]), "CREATE INDEX") {
		t.Fatalf("SQL bootstrap fragments: %#v", statements)
	}
}
func TestAIAdditiveMigrationMatchesEmbeddedBootstrap(t *testing.T) {
	raw, err := os.ReadFile("../../migrations/000030_create_ai_studio_series_memory.up.sql")
	if err != nil {
		t.Fatal(err)
	}
	if strings.TrimSpace(string(raw)) != strings.TrimSpace(aiSchemaSQL) {
		t.Fatal("migration and runtime additive schema drifted")
	}
	for _, sql := range aiSchemaStatements(aiSchemaSQL) {
		text := strings.TrimSpace(sql)
		addColumn := strings.HasPrefix(text, "ALTER TABLE ai_generation_logs ADD COLUMN IF NOT EXISTS digest_hash ") || strings.HasPrefix(text, "ALTER TABLE ai_private_attachments ADD COLUMN IF NOT EXISTS request_id ") || strings.HasPrefix(text, "ALTER TABLE ai_private_attachments ADD COLUMN IF NOT EXISTS content_hash ")
		if !strings.HasPrefix(text, "CREATE TABLE IF NOT EXISTS") && !strings.HasPrefix(text, "CREATE INDEX IF NOT EXISTS") && !strings.HasPrefix(text, "CREATE UNIQUE INDEX IF NOT EXISTS") && !addColumn {
			t.Fatalf("non-additive AI schema statement: %s", text)
		}
	}
}
