package main

import "testing"

func TestSeedDataConditionsAreKnown(t *testing.T) {
	if err := validateSeedData(missionSeeds, badgeSeeds); err != nil {
		t.Fatalf("data seed memakai kode yang tidak dilacak: %v", err)
	}
	if len(missionSeeds) == 0 || len(badgeSeeds) == 0 {
		t.Fatal("daftar seed kosong — validasi tidak memeriksa apa pun")
	}
}

func TestValidateSeedDataRejectsUnknownMissionCode(t *testing.T) {
	bad := []missionSeed{
		{"Misi Salah Ketik", "Tidak akan pernah selesai.", "daily", "daily_reads_5", 5, 10, 5},
	}
	if err := validateSeedData(bad, nil); err == nil {
		t.Fatal("kode misi yang tidak dikenal seharusnya ditolak")
	}
}

func TestValidateSeedDataRejectsUnknownBadgeCondition(t *testing.T) {
	bad := []badgeSeed{
		{"Badge Salah Ketik", "typo-badge", "Tidak akan pernah terbit.", "followers_count_total", 1},
	}
	if err := validateSeedData(nil, bad); err == nil {
		t.Fatal("condition_type badge yang tidak dikenal seharusnya ditolak")
	}
}
