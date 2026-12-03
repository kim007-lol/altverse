package l10n

import (
	"strings"
	"testing"
)

func TestParseAcceptLanguage(t *testing.T) {
	cases := []struct {
		header string
		want   string
	}{
		{"", ""},
		{"   ", ""},
		{"en", "en"},
		{"en-US,en;q=0.9,id;q=0.8", "en"},
		{"EN_GB;q=0.9", "en"},
		{"id", "id"},
		{"id-ID,id;q=0.9,en-US;q=0.8", "id"},
		{"in-ID,in;q=0.9", "id"},
		{"fr-FR,fr;q=0.9", ""},
		{"ja", ""},
	}
	for _, tc := range cases {
		if got := ParseAcceptLanguage(tc.header); got != tc.want {
			t.Errorf("ParseAcceptLanguage(%q) = %q, want %q", tc.header, got, tc.want)
		}
	}
}

func TestTranslateMessageBackwardCompatibilityWhenLocaleEmpty(t *testing.T) {
	samples := []string{
		"Email atau kata sandi salah.",
		"Data yang dikirimkan tidak valid.",
		"pen_name wajib diisi",
		"Unauthorized",
		"Profile fetched",
	}
	for _, msg := range samples {
		if got := TranslateMessage("", msg); got != msg {
			t.Errorf("TranslateMessage(\"\", %q) = %q, want unchanged", msg, got)
		}
	}
}

func TestTranslateMessageToEnglish(t *testing.T) {
	cases := map[string]string{
		"Email atau kata sandi salah.":                                  "Invalid email or password.",
		"Data yang dikirimkan tidak valid.":                             "The submitted data is invalid.",
		"Pengguna tidak ditemukan.":                                     "User not found.",
		"Koin kamu tidak cukup untuk tindakan ini.":                     "You do not have enough coins for this action.",
		"Ketik HAPUS untuk mengonfirmasi penghapusan akun.":             "Type DELETE to confirm account deletion.",
		"Terlalu banyak permintaan. Tunggu 45 detik lalu coba lagi.":    "Too many requests. Please wait 45 seconds and try again.",
		"Minimal penarikan 500 coin.":                                   "Minimum withdrawal is 500 coins.",
		"Batas 5 tip per hari sudah tercapai.":                          "Daily limit of 5 tips reached.",
		"pen_name wajib diisi":                                          "pen_name is required",
		"email harus berupa email yang valid":                           "email must be a valid email address",
		"language_preference harus salah satu dari: en id":              "language_preference must be one of: en id",
		"Akun gratis dibatasi maksimal 3 episode untuk serial AU Modern. Aktifkan Author Pro untuk episode tanpa batas; lihat paket Author Pro untuk upgrade.": "Free accounts are limited to 3 episodes per AU Modern series. Activate Author Pro for unlimited episodes.",
		"Tidak ada slide kelebihan yang bisa dipindahkan.":              "No overflow slides available to move.",
		"skin panel \"foo\" tidak dikenal":                              "Unknown panel skin \"foo\".",
		"Kamu naik ke Level 5!":                                         "You reached Level 5!",
		"Misi \"Login Harian\" selesai!":                                "Mission \"Daily Sign-In\" completed!",
		"Kamu mendapat 10 XP dari menyelesaikan misi \"Login Harian\".": "You earned 10 XP for completing mission \"Daily Sign-In\".",
		"Seseorang membuka episode \"Ep 1\" milikmu":                    "Someone unlocked your episode \"Ep 1\"",
		"Author Pro Lifetime (Selamanya)":                               "Author Pro Lifetime",
		"Pembaca Pertama":                                               "First Read",
		"Menyelesaikan episode pertamanya.":                             "Finished reading your first episode.",
		"Juara 1 Turnamen Musim Global":                                 "#1 Champion of the Global Season Tournament",
		"Kreator AU Terbaik #1 Musim Ini":                               "#1 Top AU Creator of the Season",
		"Top Donatur Utama Musim Ini":                                   "#1 Top Supporter of the Season",
		"Season 1: Era Baru":                                            "Season 1: New Era",
		"Season 4: Era Baru":                                            "Season 4: New Era",
		"Budi mulai mengikuti kamu!":                                    "Budi started following you!",
		"Reader Budi (@budi) kini mengikuti profil authormu.":           "Reader Budi (@budi) is now following your creator profile.",
		"Budi menyukai serial \"Senja\".":                               "Budi liked your series \"Senja\".",
		"Budi berkomentar di episode \"Ep 1\".":                         "Budi commented on episode \"Ep 1\".",
		"Budi membalas komentarmu di episode \"Ep 1\".":                 "Budi replied to your comment on episode \"Ep 1\".",
		"Budi menyukai komentar #42 kamu.":                              "Budi liked your comment #42.",
		"Kim merilis episode baru!":                                     "Kim released a new episode!",
		"Episode baru \"Ep 2\" di serial \"Kucing\" oleh Kim.":          "New episode \"Ep 2\" in series \"Kucing\" by Kim.",
		"Tier Author naik ke Silver!":                                   "Author Tier upgraded to Silver!",
		"Selamat! Profil authormu naik dari Bronze ke Silver dan membuka benefit baru.": "Congratulations! Your creator profile upgraded from Bronze to Silver and unlocked new benefits.",
		"Badge baru: Pembaca Pertama":                                   "New badge: First Read",
		"Kamu membuka badge \"Pembaca Pertama\"! Badge ini sekarang ada di koleksimu.": "You unlocked the \"First Read\" badge! It is now in your collection.",
	}
	for in, want := range cases {
		if got := TranslateMessage("en", in); got != want {
			t.Errorf("TranslateMessage(\"en\", %q) = %q, want %q", in, got, want)
		}
	}
}

func TestTranslateMessageToIndonesian(t *testing.T) {
	cases := map[string]string{
		"Unauthorized":                             "Tidak terautentikasi. Silakan masuk terlebih dahulu.",
		"Resource not found":                       "Data tidak ditemukan.",
		"Invalid or expired token":                 "Token tidak valid atau sudah kedaluwarsa.",
		"Missing or invalid Authorization header":  "Header Authorization tidak ada atau tidak valid.",
		"Profile fetched":                          "Profil berhasil dimuat",
		"Profile updated":                          "Profil berhasil diperbarui",
		"Email atau kata sandi salah.":             "Email atau kata sandi salah.",
		"Season Champion":                          "Juara Musim",
		"Author of the Season":                     "Kreator Terbaik Musim Ini",
		"Emperor Supporter":                        "Supporter Kaisar",
		"Unlock episode":                           "Buka episode",
		"Episode sale royalty":                     "Royalti penjualan episode",
		"Season 2: New Era":                        "Season 2: Era Baru",
	}
	for in, want := range cases {
		if got := TranslateMessage("id", in); got != want {
			t.Errorf("TranslateMessage(\"id\", %q) = %q, want %q", in, got, want)
		}
	}
}

func TestTranslateErrors(t *testing.T) {
	in := map[string][]string{
		"pen_name": {"pen_name wajib diisi"},
	}
	unchanged := TranslateErrors("", in).(map[string][]string)
	if unchanged["pen_name"][0] != "pen_name wajib diisi" {
		t.Fatalf("empty locale modified errors: %v", unchanged)
	}

	translated := TranslateErrors("en", in).(map[string][]string)
	if translated["pen_name"][0] != "pen_name is required" {
		t.Fatalf("en locale did not translate field error: %v", translated)
	}
}

func TestCatalogContainsZeroEmDashes(t *testing.T) {
	for k, v := range idToEn {
		if strings.ContainsRune(k, '\u2014') || strings.ContainsRune(v, '\u2014') {
			t.Errorf("idToEn contains forbidden em-dash: %q -> %q", k, v)
		}
	}
	for k, v := range enToId {
		if strings.ContainsRune(k, '\u2014') || strings.ContainsRune(v, '\u2014') {
			t.Errorf("enToId contains forbidden em-dash: %q -> %q", k, v)
		}
	}
}
