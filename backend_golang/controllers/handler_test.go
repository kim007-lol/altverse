package controllers

import (
	"net/http/httptest"
	"testing"

	"github.com/gin-gonic/gin"
)

func TestPaginationParamsDefaultsAndBounds(t *testing.T) {
	gin.SetMode(gin.TestMode)
	for _, tc := range []struct {
		query         string
		page, perPage int
	}{
		{"", 1, 20},
		{"?per_page=0", 1, 20},
		{"?per_page=-1", 1, 20},
		{"?per_page=invalid", 1, 20},
		{"?page=0&per_page=100", 1, 50},
		{"?page=2&per_page=15", 2, 15},
	} {
		t.Run(tc.query, func(t *testing.T) {
			c, _ := gin.CreateTestContext(httptest.NewRecorder())
			c.Request = httptest.NewRequest("GET", "/series"+tc.query, nil)
			page, perPage := PaginationParams(c)
			if page != tc.page || perPage != tc.perPage {
				t.Fatalf("got page=%d per_page=%d, want page=%d per_page=%d", page, perPage, tc.page, tc.perPage)
			}
		})
	}
}
