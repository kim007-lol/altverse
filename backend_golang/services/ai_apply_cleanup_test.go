package services

import (
	"aureader/backend/models"
	"aureader/backend/repositories"
	"errors"
	"fmt"
	"testing"
)

func TestAIUnusedModernApplyCleanupRequiresProvenNonUse(t *testing.T) {
	ref, empty := "r2://unique-new-document", ""
	for _, tc := range []struct {
		name    string
		ref     *string
		record  *models.AIApply
		err     error
		cleanup bool
	}{
		{"known rollback", &ref, nil, repositories.ErrAIConflict, true},
		{"wrapped known rollback", &ref, nil, fmt.Errorf("precondition: %w", repositories.ErrAIConflict), true},
		{"duplicate winner", &ref, &models.AIApply{ID: "winner"}, nil, true},
		{"same committed apply", &ref, &models.AIApply{ID: "new"}, nil, false},
		{"ambiguous database error", &ref, &models.AIApply{ID: "new"}, errors.New("connection lost during COMMIT"), false},
		{"error with other record", &ref, &models.AIApply{ID: "winner"}, errors.New("connection lost"), false},
		{"no modern document", nil, nil, repositories.ErrAIConflict, false},
		{"empty modern document", &empty, nil, repositories.ErrAIConflict, false},
		{"missing outcome", &ref, nil, nil, false},
	} {
		t.Run(tc.name, func(t *testing.T) {
			change := repositories.AIApplyChange{Record: models.AIApply{ID: "new"}, ModernRef: tc.ref}
			if got := aiUnusedModernApply(change, tc.record, tc.err); got != tc.cleanup {
				t.Fatalf("cleanup=%v want=%v", got, tc.cleanup)
			}
		})
	}
}
