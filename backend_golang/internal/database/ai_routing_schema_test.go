package database

import (
	"os"
	"strings"
	"testing"
)

func TestAIRoutingSchemaIsAdditiveAndMatchesMigration(t *testing.T) {
	raw, err := os.ReadFile("../../migrations/000031_create_ai_provider_routing.up.sql")
	if err != nil {
		t.Fatal(err)
	}
	if strings.ReplaceAll(string(raw), "\r\n", "\n") != strings.ReplaceAll(aiRoutingSchemaSQL, "\r\n", "\n") {
		t.Fatal("bootstrap/migration routing schemas drifted")
	}
	for _, statement := range aiSchemaStatements(aiRoutingSchemaSQL) {
		upper := strings.ToUpper(strings.TrimSpace(statement))
		if !strings.HasPrefix(upper, "CREATE TABLE IF NOT EXISTS ") && !strings.HasPrefix(upper, "CREATE INDEX IF NOT EXISTS ") && !strings.HasPrefix(upper, "CREATE UNIQUE INDEX IF NOT EXISTS ") && !strings.HasPrefix(upper, "INSERT INTO AI_ROUTING_SETTINGS ") {
			t.Fatal("nonadditive routing schema statement")
		}
	}
	if EnsureAIRoutingSchema(nil) == nil {
		t.Fatal("nil DB bootstrap accepted")
	}
}
