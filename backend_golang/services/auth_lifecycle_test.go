package services

import (
	"testing"
	"time"

	"aureader/backend/models"
)

func TestConfirmAccountDeletionAcceptsDeleteAndHapus(t *testing.T) {
	passwordAuth := false
	user := &models.User{
		ID:           10,
		Name:         "Google User",
		Email:        "googleuser@example.test",
		PasswordAuth: &passwordAuth,
	}
	recentGoogleAt := time.Now().Add(-1 * time.Minute).Unix()

	for _, validWord := range []string{"DELETE", "delete", "  DELETE  ", "HAPUS", "hapus", "  hapus  "} {
		if err := confirmAccountDeletion(user, true, recentGoogleAt, "", validWord); err != nil {
			t.Fatalf("confirmAccountDeletion(%q) returned unexpected error: %v", validWord, err)
		}
	}

	for _, invalidWord := range []string{"", "   ", "CONFIRM", "BATAL", "REMOVE"} {
		if err := confirmAccountDeletion(user, true, recentGoogleAt, "", invalidWord); err == nil {
			t.Fatalf("confirmAccountDeletion(%q) succeeded, expected error", invalidWord)
		}
	}
}
