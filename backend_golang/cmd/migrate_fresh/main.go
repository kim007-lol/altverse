package main

import (
	"log"
)

// DILARANG MELAKUKAN PENGHAPUSAN DATABASE APAPUN YANG TERJADI.
// File ini telah dikunci permanen sesuai aturan ketat proyek di DATABASE_GUARD.md.
func main() {
	log.Fatalf("FATAL [DATABASE_GUARD]: Operasi migrate-fresh dan penghapusan database DIBLOKIR SECARA PERMANEN. Tidak ada script yang diizinkan melakukan DROP/TRUNCATE pada database ini.")
}
