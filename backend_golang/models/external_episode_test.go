package models

import (
	"encoding/json"
	"strings"
	"testing"
)

func TestEpisodeModelNeverSerializesExternalURLOrMusic(t *testing.T) {
	secret := "https://private-source.example.org/paid"
	music := "https://audio.example.org/paid.mp3"
	b, err := json.Marshal(Episode{ModernSourceType: "external_link", ExternalURL: &secret, ExternalURLNormalized: &secret, MusicURL: &music, MusicTitle: &secret})
	if err != nil || strings.Contains(string(b), "private-source") || strings.Contains(string(b), "audio.example") {
		t.Fatalf("%s %v", b, err)
	}
}
