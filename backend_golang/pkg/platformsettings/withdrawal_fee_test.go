package platformsettings

import "testing"

func TestWithdrawalFeeAndRoyalty(t *testing.T) {
	s := Settings{PlatformFeePercent: 20}

	if got := s.WithdrawalFeePercent(false); got != 20 {
		t.Fatalf("free author fee = %v, want 20", got)
	}
	if got := s.WithdrawalFeePercent(true); got != 0 {
		t.Fatalf("author pro fee = %v, want 0", got)
	}
	// Potongan pindah ke penarikan, jadi unlock mengkredit author penuh.
	if got := s.RoyaltyPercent(); got != 100 {
		t.Fatalf("royalty = %d, want 100", got)
	}
}

