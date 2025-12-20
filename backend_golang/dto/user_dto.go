package dto

import (
	"encoding/json"
	"fmt"
)

type UpdateProfileRequest struct {
	ProfileRole        *string `json:"profile_role"        binding:"omitempty,oneof=reader author"`
	Name               *string `json:"name"                binding:"omitempty,min=2,max=100"`
	PenName            *string `json:"pen_name"            binding:"omitempty,max=100"`
	Bio                *string `json:"bio"                 binding:"omitempty,max=500"`
	ThemePreference    *string `json:"theme_preference"    binding:"omitempty,oneof=dark light"`
	LanguagePreference *string `json:"language_preference" binding:"omitempty,oneof=en id"`
	// Klien Flutter dan Web mengirim nama field ini dari layar profil reader/author.
	Username          *string `json:"username"            binding:"omitempty,max=255"`
	ThemeColor        *string `json:"theme_color"         binding:"omitempty,max=20"`
	SocialLinks       *string `json:"social_links"        binding:"omitempty"`
	AuthorSocialLinks *string `json:"author_social_links" binding:"omitempty"`
}

func (r UpdateProfileRequest) EffectiveSocialLinks() *string {
	if r.SocialLinks != nil {
		return r.SocialLinks
	}
	return r.AuthorSocialLinks
}

// Validate menangkap bentuk yang tidak bisa dijangkau tag `binding` (JSON blob).
func (r UpdateProfileRequest) Validate() error {
	if r.SocialLinks != nil && !json.Valid([]byte(*r.SocialLinks)) {
		return fmt.Errorf("social_links bukan JSON yang valid")
	}
	if r.AuthorSocialLinks != nil && !json.Valid([]byte(*r.AuthorSocialLinks)) {
		return fmt.Errorf("author_social_links bukan JSON yang valid")
	}
	return nil
}
