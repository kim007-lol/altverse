package moderation

import "testing"

func TestTextPolicyUsesPhrasesAndAllowsDiscussion(t *testing.T) {
	for _, text := range []string{"jual konten seksual anak", "k4mU harus bunuh diri", "aku akan membunuhmu!", "masukkan OTP akunmu di link ini"} {
		if CheckUGC(text) == nil {
			t.Errorf("expected high-confidence policy signal: %q", text)
		}
	}
	for _, text := range []string{"Cerita tentang pemulihan dari pikiran bunuh diri", "Pembunuhan di kereta", "Jangan berikan OTP ke orang lain", "Kasus penipuan di sekolah"} {
		if err := CheckUGC(text); err != nil {
			t.Errorf("should allow narrative or safety discussion %q: %v", text, err)
		}
	}
}
