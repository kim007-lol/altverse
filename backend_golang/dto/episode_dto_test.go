package dto

import (
	"encoding/json"
	"reflect"
	"testing"

	"github.com/go-playground/validator/v10"
)

func TestUpdateEpisodeNumberBounds(t *testing.T) {
	v := validator.New()
	v.SetTagName("binding")
	for _, tc := range []struct {
		number float64
		valid  bool
	}{
		{-1, false},
		{0, true},
		{999999.99, true},
		{1000000, false},
	} {
		number := tc.number
		req := UpdateEpisodeRequest{EpisodeNumber: &number}
		err := v.Struct(req)
		if (err == nil) != tc.valid {
			t.Fatalf("episode_number=%v valid=%v, want %v (err=%v)", tc.number, err == nil, tc.valid, err)
		}
	}
}

func TestCreateEpisodeNumberPresence(t *testing.T) {
	for _, tc := range []struct {
		raw     string
		present bool
		number  float64
	}{
		{`{"title":"First"}`, false, 0},
		{`{"title":"First","episode_number":null}`, false, 0},
		{`{"title":"Prologue","episode_number":0}`, true, 0},
		{`{"title":"Bonus","episode_number":1.5}`, true, 1.5},
	} {
		t.Run(tc.raw, func(t *testing.T) {
			var req CreateEpisodeRequest
			if err := json.Unmarshal([]byte(tc.raw), &req); err != nil {
				t.Fatal(err)
			}
			value := reflect.ValueOf(req.EpisodeNumber)
			if value.Kind() != reflect.Ptr {
				t.Fatal("episode_number must preserve omission separately from explicit zero")
			}
			if value.IsNil() == tc.present {
				t.Fatalf("presence mismatch for %s", tc.raw)
			}
			if tc.present && value.Elem().Float() != tc.number {
				t.Fatal("number changed")
			}
		})
	}
}
