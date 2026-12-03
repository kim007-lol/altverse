package moderation

import (
	"errors"
	"strings"
	"unicode"

	"golang.org/x/text/unicode/norm"
)

var ErrSevereContent = errors.New("Teks ini memuat unsur yang melanggar aturan komunitas. Periksa dan ubah teks sebelum mengirim.")

var severePhrases = []string{
	"jual konten seksual anak", "jual video seksual anak",
	"kamu harus bunuh diri", "you should kill yourself",
	"aku akan membunuhmu", "i will kill you",
	"masukkan otp akunmu di link ini", "kirim kode otp akunmu ke saya",
	"deposit judi online sekarang", "gabung situs judi online",
	"bunuh semua pemeluk agama", "musnahkan semua orang dari ras",
}

var lookalikes = strings.NewReplacer("0", "o", "1", "i", "3", "e", "4", "a", "5", "s", "7", "t")

// CheckUGC is a narrow text filter. Reports and human review handle context.
func CheckUGC(text string) error {
	clean := lookalikes.Replace(strings.ToLower(norm.NFKC.String(text)))
	clean = strings.Map(func(r rune) rune {
		switch {
		case unicode.IsLetter(r) || unicode.IsNumber(r):
			return r
		case unicode.Is(unicode.Cf, r):
			return -1
		default:
			return ' '
		}
	}, clean)
	clean = " " + strings.Join(strings.Fields(clean), " ") + " "
	for _, phrase := range severePhrases {
		if strings.Contains(clean, " "+phrase+" ") {
			return ErrSevereContent
		}
	}
	return nil
}

// CheckFields validates separate author fields without matching across them.
func CheckFields(fields ...*string) error {
	for _, field := range fields {
		if field != nil {
			if err := CheckUGC(*field); err != nil {
				return err
			}
		}
	}
	return nil
}
