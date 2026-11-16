package services

import "time"

// jakartaTime adalah zona WIB (UTC+7, tanpa DST). Batas hari untuk misi, XP
// harian, dan streak harus memakai zona ini - bukan zona server yang biasanya
// UTC - supaya reset terjadi pukul 00:00 WIB.
var jakartaTime = time.FixedZone("WIB", 7*60*60)

func jakartaNow() time.Time { return time.Now().In(jakartaTime) }

// jakartaDate mengembalikan tanggal kalender WIB dalam format YYYY-MM-DD.
func jakartaDate(t time.Time) string { return t.In(jakartaTime).Format("2006-01-02") }

// jakartaStartOfDay mengembalikan pukul 00:00 WIB pada hari kalender t. Dipakai
// sebagai batas bawah hitungan harian (mis. batas tip) yang disimpan timestamp.
func jakartaStartOfDay(t time.Time) time.Time {
	local := t.In(jakartaTime)
	return time.Date(local.Year(), local.Month(), local.Day(), 0, 0, 0, 0, jakartaTime)
}

// jakartaWeekStart mengembalikan tanggal Senin minggu berjalan (WIB).
func jakartaWeekStart(t time.Time) string {
	local := t.In(jakartaTime)
	offset := int(local.Weekday())
	if offset == 0 {
		offset = 7
	}
	return local.AddDate(0, 0, -(offset - 1)).Format("2006-01-02")
}
