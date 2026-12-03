package services

import (
	"fmt"
	"testing"
	"time"

	"aureader/backend/models"
	"aureader/backend/pkg/googleauth"
)

func TestPasswordRegistrationRequiresBothConsentsBeforeCreatingAccount(t *testing.T) {
	pasangConfig(t, configGoogle())
	for _, consent := range [][2]bool{{false, false}, {true, false}, {false, true}, {true, true}} {
		t.Run(fmt.Sprint(consent), func(t *testing.T) {
			repo := newGAUserRepo()
			hashes := 0
			svc := NewAuthService(repo, WithPasswordHasher(func(string) (string, error) { hashes++; return "fixture-hash", nil }))
			user, pair, err := svc.Register(RegisterInput{Name: "Pembaca", Email: gaEmail, Password: "fixture-password", TosAccepted: consent[0], AgeConfirmed: consent[1]})
			if consent[0] && consent[1] {
				if err != nil || user == nil || pair == nil || user.TosAcceptedAt == nil || !user.AgeConfirmed {
					t.Fatalf("valid consent was not persisted: %v", err)
				}
				return
			}
			if codeAppError(t, err).ErrorCode != "registration_consent_required" || user != nil || pair != nil || hashes != 0 || len(repo.allCreated()) != 0 {
				t.Fatal("missing consent reached password hashing or account creation")
			}
		})
	}
}

func TestGoogleNewAccountRequiresConsentEvenWhenSignupOmitted(t *testing.T) {
	pasangConfig(t, configGoogle())
	for _, signup := range []*bool{nil, new(bool), ptrTrue()} {
		for _, consent := range [][2]bool{{false, false}, {true, false}, {false, true}, {true, true}} {
			repo, store := newGAUserRepo(), newGASocialStore()
			svc := perakitAuthService(repo, store)
			result, err := svc.LoginWithGoogle(GoogleLoginInput{ProviderUserID: gaSub, Email: gaEmail, EmailVerified: true, Signup: signup, TosAccepted: consent[0], AgeConfirmed: consent[1]})
			if signup != nil && !*signup {
				if err == nil || codeAppError(t, err).Code != 403 || len(repo.allCreated()) != 0 {
					t.Fatal("explicit login created a new Google account")
				}
			} else if consent[0] && consent[1] {
				if err != nil || result == nil || !result.LinkedNewAccount || result.User.TosAcceptedAt == nil || !result.User.AgeConfirmed {
					t.Fatalf("valid Google signup failed: %v", err)
				}
			} else if err == nil || codeAppError(t, err).ErrorCode != "registration_consent_required" || result != nil || len(repo.allCreated()) != 0 || len(store.allCreated()) != 0 {
				t.Fatal("omitted or false Google registration consent created an account/link")
			}
		}
	}
}

func TestExistingGoogleAccountStillLogsInWithoutNewRegistrationConsent(t *testing.T) {
	pasangConfig(t, configGoogle())
	for _, signup := range []*bool{nil, new(bool), ptrTrue()} {
		repo, store := newGAUserRepo(), newGASocialStore()
		owner := repo.seed(&models.User{Name: "Pembaca", Email: gaEmail, Role: "reader"})
		store.seed(googleauth.ProviderGoogle, gaSub, owner.ID)
		result, err := perakitAuthService(repo, store).LoginWithGoogle(GoogleLoginInput{ProviderUserID: gaSub, Email: gaEmail, EmailVerified: true, Signup: signup})
		if err != nil || result == nil || result.LinkedNewAccount || result.User.ID != owner.ID || len(repo.allCreated()) != 0 {
			t.Fatalf("existing Google account incorrectly requires registration consent: %v", err)
		}
	}
}

func TestTokenIssuanceRejectsTemporaryBanAndErasedAccounts(t *testing.T) {
	pasangConfig(t, configGoogle())
	future, past := time.Now().Add(time.Hour), time.Now().Add(-time.Hour)
	for _, user := range []*models.User{
		{ID: 1, Role: "reader", BannedUntil: &future}, {ID: 2, Role: "reader", AccountErasedAt: &past}, nil,
	} {
		stored := false
		_, err := createTokenPair(user, 0, func(*models.RefreshToken) error { stored = true; return nil })
		if err == nil || stored {
			t.Fatal("restricted account was issued a new session")
		}
	}
}

func ptrTrue() *bool { value := true; return &value }
