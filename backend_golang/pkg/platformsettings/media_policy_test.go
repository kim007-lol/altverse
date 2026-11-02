package platformsettings

import (
	"encoding/json"
	"strings"
	"testing"

	"aureader/backend/pkg/media"
)

// Baris sys_settings yang dibuat sebelum field media ada tidak punya kunci
// media sama sekali. Kalau itu dianggap "compressed = false", kompresi mati
// untuk seluruh install yang sudah jalan — persis kegagalan yang tidak boleh
// terjadi lagi.
func TestLegacyDocumentKeepsCompressionOn(t *testing.T) {
	var s Settings
	if err := json.Unmarshal([]byte(`{"coin_to_idr_rate":90,"min_withdrawal_idr":50000}`), &s); err != nil {
		t.Fatalf("unmarshal: %v", err)
	}
	s = s.normalized()

	if !s.CompressEnabled() {
		t.Error("media_compress default harus ON untuk dokumen lama")
	}

	d := Defaults()
	p := s.Media()
	if p.MaxImageBytes != int64(d.MaxImageMB)<<20 {
		t.Errorf("MaxImageBytes = %d, want %d", p.MaxImageBytes, int64(d.MaxImageMB)<<20)
	}
	if p.MaxAudioBytes != int64(d.MaxAudioMB)<<20 {
		t.Errorf("MaxAudioBytes = %d, want %d", p.MaxAudioBytes, int64(d.MaxAudioMB)<<20)
	}
	if p.MaxEdge != d.ImageMaxEdge || p.JPEGQuality != d.ImageJPEGQuality {
		t.Errorf("edge/quality = %d/%d, want %d/%d", p.MaxEdge, p.JPEGQuality, d.ImageMaxEdge, d.ImageJPEGQuality)
	}
	if p.MaxAudioSeconds != d.AudioMaxSeconds || p.AudioBitrateKbps != d.AudioBitrateKbps {
		t.Errorf("durasi/bitrate = %d/%d, want %d/%d", p.MaxAudioSeconds, p.AudioBitrateKbps, d.AudioMaxSeconds, d.AudioBitrateKbps)
	}
	if !p.CompressEnabled {
		t.Error("policy CompressEnabled harus ikut ON")
	}
	if p.PassThroughUnderBytes != media.DefaultPolicy().PassThroughUnderBytes {
		t.Errorf("PassThroughUnderBytes = %d, want %d", p.PassThroughUnderBytes, media.DefaultPolicy().PassThroughUnderBytes)
	}
}

// Angka yang admin ubah di dashboard harus benar-benar sampai ke pipeline,
// termasuk plafon ingest yang dipakai MaxBytesReader.
func TestAdminMediaNumbersReachThePolicy(t *testing.T) {
	off := false
	s := Defaults()
	s.MaxImageMB = 3
	s.MaxAudioMB = 20
	s.ImageMaxEdge = 1600
	s.ImageJPEGQuality = 92
	s.AudioMaxSeconds = 120
	s.AudioBitrateKbps = 96
	s.MediaCompress = &off

	if err := s.Validate(); err != nil {
		t.Fatalf("settings valid tapi ditolak: %v", err)
	}

	p := s.Media()
	if p.MaxImageBytes != 3<<20 || p.MaxAudioBytes != 20<<20 {
		t.Errorf("plafon simpan = %d/%d, want %d/%d", p.MaxImageBytes, p.MaxAudioBytes, 3<<20, 20<<20)
	}
	if p.MaxEdge != 1600 || p.JPEGQuality != 92 || p.MaxAudioSeconds != 120 || p.AudioBitrateKbps != 96 {
		t.Errorf("policy tidak mengikuti admin: %+v", p)
	}
	if p.CompressEnabled {
		t.Error("admin mematikan compress, policy masih ON")
	}
	if got, want := p.IngestLimit(media.KindImage), int64(3<<20)*media.IngestFactor; got != want {
		t.Errorf("ingest image = %d, want %d", got, want)
	}
	if got, want := p.IngestLimit(media.KindAudio), int64(20<<20)*media.IngestFactor; got != want {
		t.Errorf("ingest audio = %d, want %d", got, want)
	}
}

// Nilai di luar rentang aman tidak boleh disimpan: quality rendah atau edge
// kecil adalah cara paling cepat membuat halaman komik jadi burik.
func TestValidateRejectsSettingsThatWouldBlurPages(t *testing.T) {
	cases := []struct {
		name   string
		mutate func(s *Settings)
		want   string
	}{
		{"edge terlalu kecil", func(s *Settings) { s.ImageMaxEdge = 400 }, "image_max_edge"},
		{"quality terlalu rendah", func(s *Settings) { s.ImageJPEGQuality = 40 }, "image_jpeg_quality"},
		{"gambar 0 MB", func(s *Settings) { s.MaxImageMB = 0 }, "max_image_mb"},
		{"gambar 60 MB", func(s *Settings) { s.MaxImageMB = 60 }, "max_image_mb"},
		{"musik 0 MB", func(s *Settings) { s.MaxAudioMB = 0 }, "max_audio_mb"},
		{"durasi 5 detik", func(s *Settings) { s.AudioMaxSeconds = 5 }, "audio_max_seconds"},
		{"bitrate 16 kbps", func(s *Settings) { s.AudioBitrateKbps = 16 }, "audio_bitrate_kbps"},
	}

	for _, tc := range cases {
		s := Defaults()
		tc.mutate(&s)
		err := s.Validate()
		if err == nil {
			t.Errorf("%s: Validate() lolos, harusnya ditolak", tc.name)
			continue
		}
		if !strings.Contains(err.Error(), tc.want) {
			t.Errorf("%s: pesan %q tidak menyebut %q", tc.name, err.Error(), tc.want)
		}
	}
}

// Nilai rusak dari dokumen lama diperbaiki, bukan disimpan lalu dipakai.
func TestOutOfRangeMediaValuesAreRepaired(t *testing.T) {
	s := Defaults()
	s.ImageMaxEdge = 100
	s.ImageJPEGQuality = 10
	s.MaxAudioMB = 500
	s = s.normalized()

	d := Defaults()
	if s.ImageMaxEdge != d.ImageMaxEdge || s.ImageJPEGQuality != d.ImageJPEGQuality || s.MaxAudioMB != d.MaxAudioMB {
		t.Errorf("normalized() tidak memperbaiki: %+v", s)
	}
	if err := s.Validate(); err != nil {
		t.Errorf("hasil normalized harus lolos Validate: %v", err)
	}
}

func TestSettingsStringSummarizesMediaWithoutSecrets(t *testing.T) {
	s := Defaults()
	out := s.String()
	for _, want := range []string{"img=8MB", "audio=12MB", "edge=2048", "q=88", "compress=true"} {
		if !strings.Contains(out, want) {
			t.Errorf("log %q tidak memuat %q", out, want)
		}
	}
}
