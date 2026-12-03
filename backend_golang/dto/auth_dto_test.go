package dto

import (
	"encoding/json"
	"testing"

	"github.com/gin-gonic/gin/binding"
)

func TestRegisterRequestRequiresBothExplicitConsents(t *testing.T) {
	for _, consents := range []map[string]any{{}, {"tos_accepted": false, "age_confirmed": false},
		{"tos_accepted": true}, {"age_confirmed": true}, {"tos_accepted": true, "age_confirmed": true}} {
		body := map[string]any{"name": "Pembaca", "email": "reader@example.test", "password": "fixture-password"}
		for key, value := range consents {
			body[key] = value
		}
		raw, _ := json.Marshal(body)
		var request RegisterRequest
		if err := json.Unmarshal(raw, &request); err != nil {
			t.Fatal(err)
		}
		err := binding.Validator.ValidateStruct(request)
		if (err == nil) != (request.TosAccepted && request.AgeConfirmed) {
			t.Fatalf("consent validation accepted omitted/false consent: %#v, %v", consents, err)
		}
	}
}
