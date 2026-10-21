package dto

import (
	"encoding/json"
	"fmt"
)

type UpdateProfileRequest struct {
	Name            *string `json:"name"             binding:"omitempty,min=2,max=100"`
	PenName         *string `json:"pen_name"         binding:"omitempty,max=100"`
	Bio             *string `json:"bio"              binding:"omitempty,max=500"`
	ThemePreference *string `json:"theme_preference" binding:"omitempty,oneof=dark light"`
	// Klien Flutter juga mengirim nama field ini; alias dari layar author.
	Username          *string `json:"username"            binding:"omitempty,max=255"`
	ThemeColor        *string `json:"theme_color"         binding:"omitempty,max=20"`
	AuthorSocialLinks *string `json:"author_social_links" binding:"omitempty"`
}

// Validate menangkap bentuk yang tidak bisa dijangkau tag `binding` (JSON blob).
func (r UpdateProfileRequest) Validate() error {
	if r.AuthorSocialLinks != nil && !json.Valid([]byte(*r.AuthorSocialLinks)) {
		return fmt.Errorf("author_social_links bukan JSON yang valid")
	}
	return nil
}
