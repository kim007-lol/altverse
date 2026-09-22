package services

import "testing"

// Level & cap harian dipakai langsung oleh layar gamifikasi, jadi dijaga di sini:
// progress bar salah kalau xpNeeded/MaxActions bergeser.
func TestLevelProgress(t *testing.T) {
	cases := []struct {
		totalXP            int
		level, inLvl, need int
	}{
		{0, 1, 0, 100},
		{99, 1, 99, 100},
		{100, 2, 0, 150},  // threshold level 2 = 100, level 3 = 250
		{300, 3, 50, 250}, // 250..500
		{999999, len(levelThresholds), 999999 - levelThresholds[len(levelThresholds)-1], 999999 - levelThresholds[len(levelThresholds)-1]},
	}
	for _, c := range cases {
		lvl, in, need := LevelProgress(c.totalXP)
		if lvl != c.level || in != c.inLvl || need != c.need {
			t.Errorf("LevelProgress(%d) = (%d,%d,%d), mau (%d,%d,%d)", c.totalXP, lvl, in, need, c.level, c.inLvl, c.need)
		}
	}
}

func TestDailySourcesRespectsCaps(t *testing.T) {
	// read_episode: Amount 5, DailyCap 50 → 10 aksi maksimum.
	list, earned, max := DailySources(map[string]int{"read_episode": 20, "comment": 999})
	if earned == 0 || max == 0 {
		t.Fatalf("total kosong: earned=%d max=%d", earned, max)
	}

	bySource := map[string]DailySource{}
	for _, d := range list {
		bySource[d.Source] = d
	}

	read := bySource["read_episode"]
	if read.ActionCount != 4 || read.MaxActions != 10 || read.IsMaxed {
		t.Errorf("read_episode = %+v", read)
	}

	// Nilai di atas cap harus dijepit, bukan bocor ke UI.
	comment := bySource["comment"]
	if comment.XPEarned != 25 || !comment.IsMaxed || comment.ActionCount != comment.MaxActions {
		t.Errorf("comment = %+v", comment)
	}

	if _, ok := bySource["mission_complete"]; ok {
		t.Error("mission_complete tidak punya cap tetap, seharusnya tidak muncul")
	}

	if earned != 20+25 {
		t.Errorf("totalEarned = %d, mau 45", earned)
	}
}
