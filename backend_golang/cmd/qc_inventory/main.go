// qc_inventory lists explicitly selected QC accounts and their series.
// It has no mutation or apply mode.
package main

import (
	"context"
	"encoding/json"
	"flag"
	"fmt"
	"os"
	"strings"
	"time"

	"github.com/jackc/pgx/v5"
)

func main() {
	selected := flag.String("usernames", "kimqc5reader,kimqc5author", "Exact comma-separated QC usernames to inventory")
	flag.Parse()
	if err := inventory(*selected); err != nil {
		fmt.Fprintln(os.Stderr, "QC inventory unavailable. Verify DATABASE_URL and selected usernames.")
		os.Exit(1)
	}
}

func inventory(selected string) error {
	var names []string
	for _, name := range strings.Split(selected, ",") {
		name = strings.TrimSpace(name)
		if name != "" && !strings.ContainsAny(name, "%_*?\\") {
			names = append(names, name)
		} else {
			return fmt.Errorf("exact username required")
		}
	}
	if len(names) == 0 || len(names) > 30 {
		return fmt.Errorf("invalid selection")
	}
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()
	conn, err := pgx.Connect(ctx, os.Getenv("DATABASE_URL"))
	if err != nil {
		return err
	}
	defer conn.Close(ctx)
	tx, err := conn.BeginTx(ctx, pgx.TxOptions{AccessMode: pgx.ReadOnly})
	if err != nil {
		return err
	}
	defer tx.Rollback(ctx)
	rows, err := tx.Query(ctx, `SELECT u.id, COALESCE(u.username, ''), u.deleted_at IS NOT NULL,
		COUNT(DISTINCT s.id), COUNT(DISTINCT e.id)
		FROM usr_users u LEFT JOIN cnt_series s ON s.author_id = u.id
		LEFT JOIN cnt_episodes e ON e.series_id = s.id
		WHERE u.username = ANY($1::text[]) GROUP BY u.id ORDER BY u.id`, names)
	if err != nil {
		return err
	}
	defer rows.Close()
	type account struct {
		ID       uint64 `json:"id"`
		Username string `json:"username"`
		Inactive bool   `json:"inactive"`
		Series   int    `json:"series"`
		Episodes int    `json:"episodes"`
	}
	accounts := []account{}
	for rows.Next() {
		var value account
		if err := rows.Scan(&value.ID, &value.Username, &value.Inactive, &value.Series, &value.Episodes); err != nil {
			return err
		}
		accounts = append(accounts, value)
	}
	if err := rows.Err(); err != nil {
		return err
	}
	return json.NewEncoder(os.Stdout).Encode(map[string]any{"read_only": true, "accounts": accounts})
}
