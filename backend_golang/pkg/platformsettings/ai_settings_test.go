package platformsettings

import "testing"

func TestAISettingsDefaultsAndExplicitZeroQuota(t *testing.T) {
	s := Defaults()
	if !s.AIStudioEnabled || s.AIFreeDailyChatLimit != 25 || s.AIProDailyChatLimit != 250 || s.AIFreeDailyApplyLimit != 3 || s.AIProDailyApplyLimit != 35 || s.AIFreeDailyDigestLimit != 5 || s.AIProDailyDigestLimit != 50 || s.AIMaxPromptChars != 1500 || s.AIVisionDigestMaxImagesPerEpisode != 15 {
		t.Fatal("AI defaults do not match the author contract")
	}
	s.AIFreeDailyChatLimit = 0
	if err := s.Validate(); err != nil {
		t.Fatalf("zero quota must be a deliberate disable: %v", err)
	}
	s.AIFreeDailyApplyLimit = -1
	if s.Validate() == nil {
		t.Fatal("negative paid generation allowance accepted")
	}
}

func TestAISettingsRejectUnsafeResourceLimits(t *testing.T) {
	for _, change := range []func(*Settings){func(s *Settings) { s.AIMaxPromptChars = 1000000 }, func(s *Settings) { s.AIVisionDigestMaxImagesPerEpisode = 16 }, func(s *Settings) { s.AIMaxOutputTokens = 16001 }} {
		s := Defaults()
		change(&s)
		if s.Validate() == nil {
			t.Fatal("unbounded AI resource setting accepted")
		}
	}
}
