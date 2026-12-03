package services

import (
	"aureader/backend/models"
	"aureader/backend/pkg/platformsettings"
	"context"
	"errors"
	"io"
	"net"
	"net/http"
	"net/url"
	"strings"
	"testing"
)

type externalResolverFunc func(context.Context, string) ([]net.IPAddr, error)

func (f externalResolverFunc) LookupIPAddr(ctx context.Context, h string) ([]net.IPAddr, error) {
	return f(ctx, h)
}

type externalRoundTripFunc func(*http.Request) (*http.Response, error)

func (f externalRoundTripFunc) RoundTrip(r *http.Request) (*http.Response, error) { return f(r) }
func externalTestValidator() *ExternalLinkValidator {
	v := NewExternalLinkValidator()
	v.resolver = externalResolverFunc(func(context.Context, string) ([]net.IPAddr, error) {
		return []net.IPAddr{{IP: net.ParseIP("93.184.216.34")}}, nil
	})
	v.settings = platformsettings.Defaults
	v.roundTripper = externalRoundTripFunc(func(r *http.Request) (*http.Response, error) {
		return &http.Response{StatusCode: 200, Header: http.Header{"Content-Type": []string{"text/html; charset=utf-8"}}, Body: io.NopCloser(strings.NewReader("<html><title>Cerita</title></html>")), Request: r}, nil
	})
	return v
}
func TestExternalLinkValidatorRejectsUnsafeURLsBeforeNetwork(t *testing.T) {
	for _, raw := range []string{"http://story.pages.dev", "javascript:alert(1)", "data:text/html,hi", "file:///secret", "intent://open", "https://user:pass@story.pages.dev", "https://127.0.0.1", "https://169.254.169.254", "https://[::1]", "https://2130706433", "https://localhost", "https://story.local", "https://bit.ly/open", "https://s.id/open", "https://story.pages.dev:8443", "https://story.pages.dev/file.apk", "https://story.pages.dev/file.exe", "https://story.pages.dev/file.zip", "https://story.pages.dev/file.dmg", "https://story.pages.dev/" + strings.Repeat("a", 1024)} {
		t.Run(raw[:min(len(raw), 80)], func(t *testing.T) {
			v := externalTestValidator()
			called := false
			v.roundTripper = externalRoundTripFunc(func(*http.Request) (*http.Response, error) { called = true; return nil, errors.New("unexpected") })
			if _, err := v.Check(context.Background(), raw); err == nil || called {
				t.Fatalf("unsafe URL reached network=%v err=%v", called, err)
			}
		})
	}
}

func TestExternalStoryRejectsEveryInternalAltverseSubdomain(t *testing.T) {
	t.Setenv("WEB_APP_URL", "https://reader.custom-altverse.org")
	for _, raw := range []string{
		"https://altverse.web.id/story", "https://ALTverse.web.id./story",
		"https://api.altverse.web.id/story", "https://uploads.altverse.web.id/story",
		"https://nested.private.altverse.web.id/story", "https://reader.custom-altverse.org/story",
		"https://nested.reader.custom-altverse.org/story",
	} {
		t.Run(raw, func(t *testing.T) {
			v := externalTestValidator()
			called := false
			v.resolver = externalResolverFunc(func(context.Context, string) ([]net.IPAddr, error) {
				called = true
				return []net.IPAddr{{IP: net.ParseIP("93.184.216.34")}}, nil
			})
			if _, err := v.Check(context.Background(), raw); err == nil || called {
				t.Fatalf("internal story reached network=%v err=%v", called, err)
			}
			ep := &models.Episode{ModernSourceType: "external_link", ExternalURL: &raw, ExternalReviewStatus: "approved"}
			if ExternalEpisodeReadable(ep) {
				t.Fatal("previous approval bypassed current internal-origin guard")
			}
		})
	}
	if _, err := NormalizeExternalURL("https://altverse.web.id.evil.example.org/story"); err != nil {
		t.Fatalf("domain boundary guard matched unrelated suffix: %v", err)
	}
}

func TestExternalNormalizedURLFitsPersistedLimit(t *testing.T) {
	if _, err := NormalizeExternalURL("https://story.pages.dev/?q=" + strings.Repeat("é", 200)); err == nil {
		t.Fatal("percent-encoded normalized URL exceeds the persisted 1024-character limit")
	}
}
func TestExternalLinkValidatorNormalizesAndRequiresContentReviewEvenOnHosting(t *testing.T) {
	for _, raw := range []string{"https://STORY.pages.dev/path/?utm_source=x&x=1#intro", "https://custom.example.org/story"} {
		result, err := externalTestValidator().Check(context.Background(), raw)
		if err != nil {
			t.Fatal(err)
		}
		if result.ReviewStatus != "pending_review" || !strings.Contains(result.Warning, "URL publik") {
			t.Fatalf("%+v", result)
		}
		if strings.Contains(raw, "pages.dev") {
			if !strings.Contains(result.URL, "/path/") || !strings.HasSuffix(result.URL, "#intro") {
				t.Fatal("navigation lost SPA fragment or meaningful trailing slash")
			}
			if result.NormalizedURL != "https://story.pages.dev/path?x=1" || result.TrustTier != "trusted" {
				t.Fatalf("%+v", result)
			}
		} else if result.TrustTier != "custom" {
			t.Fatal(result)
		}
	}
}
func TestExternalLinkValidatorRejectsPrivateAndMixedDNS(t *testing.T) {
	for _, ip := range []string{"10.0.0.1", "127.0.0.1", "169.254.169.254", "172.16.0.1", "192.168.2.1", "100.64.0.1", "192.0.2.1", "198.18.0.1", "::1", "::ffff:127.0.0.1", "fc00::1", "fe80::1", "2001:db8::1"} {
		t.Run(ip, func(t *testing.T) {
			v := externalTestValidator()
			v.resolver = externalResolverFunc(func(context.Context, string) ([]net.IPAddr, error) {
				return []net.IPAddr{{IP: net.ParseIP("1.1.1.1")}, {IP: net.ParseIP(ip)}}, nil
			})
			if _, err := v.Check(context.Background(), "https://story.pages.dev"); err == nil {
				t.Fatal("accepted private/mixed DNS")
			}
		})
	}
}
func TestExternalLinkValidatorPinsDialAndRechecksReboundDNS(t *testing.T) {
	v := externalTestValidator()
	dialed := ""
	v.dial = func(_ context.Context, _ string, address string) (net.Conn, error) {
		dialed = address
		return nil, errors.New("test dial")
	}
	_, _ = v.guardedDial(context.Background(), "tcp", "story.pages.dev:443")
	if dialed != "93.184.216.34:443" {
		t.Fatalf("dialed hostname/unvalidated IP: %q", dialed)
	}
	queries := 0
	dialed = ""
	v.resolver = externalResolverFunc(func(context.Context, string) ([]net.IPAddr, error) {
		queries++
		ip := "93.184.216.34"
		if queries > 1 {
			ip = "10.0.0.1"
		}
		return []net.IPAddr{{IP: net.ParseIP(ip)}}, nil
	})
	if _, err := v.validateTarget(context.Background(), "https://story.pages.dev"); err != nil {
		t.Fatal(err)
	}
	if _, err := v.guardedDial(context.Background(), "tcp", "story.pages.dev:443"); err == nil || dialed != "" {
		t.Fatal("DNS rebinding reached dial")
	}
}
func TestExternalLinkValidatorRedirectsAreRevalidatedAndLimited(t *testing.T) {
	for _, mode := range []string{"private", "shortener", "loop"} {
		t.Run(mode, func(t *testing.T) {
			v := externalTestValidator()
			calls := 0
			v.resolver = externalResolverFunc(func(_ context.Context, host string) ([]net.IPAddr, error) {
				ip := "93.184.216.34"
				if host == "private.example.org" {
					ip = "10.0.0.1"
				}
				return []net.IPAddr{{IP: net.ParseIP(ip)}}, nil
			})
			v.roundTripper = externalRoundTripFunc(func(r *http.Request) (*http.Response, error) {
				calls++
				location := "https://private.example.org/path"
				if mode == "shortener" {
					location = "https://bit.ly/path"
				}
				if mode == "loop" {
					location = "https://story.pages.dev/path?hop=" + strings.Repeat("a", calls)
				}
				return &http.Response{StatusCode: 302, Header: http.Header{"Location": []string{location}}, Body: io.NopCloser(strings.NewReader("")), Request: r}, nil
			})
			if _, err := v.Check(context.Background(), "https://story.pages.dev"); err == nil {
				t.Fatal("unsafe redirect accepted")
			}
			want := 1
			if mode == "loop" {
				want = 4
			}
			if calls != want {
				t.Fatalf("requests=%d want=%d", calls, want)
			}
		})
	}
}
func TestExternalLinkValidatorHTMLOnlyAndKeywordIsManualFlag(t *testing.T) {
	for _, ctype := range []string{"image/png", "application/octet-stream", "audio/mpeg", ""} {
		v := externalTestValidator()
		v.roundTripper = externalRoundTripFunc(func(r *http.Request) (*http.Response, error) {
			return &http.Response{StatusCode: 200, Header: http.Header{"Content-Type": []string{ctype}}, Body: io.NopCloser(strings.NewReader("bytes")), Request: r}, nil
		})
		if _, err := v.Check(context.Background(), "https://story.pages.dev"); err == nil {
			t.Fatal(ctype)
		}
	}
	v := externalTestValidator()
	v.roundTripper = externalRoundTripFunc(func(r *http.Request) (*http.Response, error) {
		return &http.Response{StatusCode: 200, Header: http.Header{"Content-Type": []string{"text/html"}}, Body: io.NopCloser(strings.NewReader("<html><title>Slot cerita</title>" + strings.Repeat("x", 100000))), Request: r}, nil
	})
	result, err := v.Check(context.Background(), "https://story.pages.dev")
	if err != nil || result.ReviewStatus != "pending_review" || !strings.Contains(result.ReviewReason, "kata") {
		t.Fatalf("%+v %v", result, err)
	}
}
func TestExternalEmbedHeaderPoliciesAreConservative(t *testing.T) {
	target, _ := url.Parse("https://story.pages.dev")
	for _, tc := range []struct {
		xfo, csp string
		want     bool
	}{
		{"", "", true}, {"DENY", "", false}, {"SAMEORIGIN", "", false}, {"ALLOW-FROM https://altverse.web.id", "", false},
		{"", "frame-ancestors *", true}, {"", "frame-ancestors 'none'", false}, {"", "frame-ancestors 'self' https://lamund.my.id", false},
		{"", "frame-ancestors https://altverse.web.id", true}, {"", "frame-ancestors https://altverse.web.id.evil.example", false},
		{"", "frame-ancestors *; frame-ancestors *", false}, {"", "frame-ancestors", false}, {"", "script-src 'none'", true},
	} {
		t.Run(tc.xfo+tc.csp, func(t *testing.T) {
			h := http.Header{}
			if tc.xfo != "" {
				h.Set("X-Frame-Options", tc.xfo)
			}
			if tc.csp != "" {
				h.Set("Content-Security-Policy", tc.csp)
			}
			if got := externalEmbeddable(h, target, "https://altverse.web.id"); got != tc.want {
				t.Fatalf("got%v want%v", got, tc.want)
			}
		})
	}
	h := http.Header{"Content-Security-Policy": []string{"frame-ancestors *", "frame-ancestors 'self'"}}
	if externalEmbeddable(h, target, "https://altverse.web.id") {
		t.Fatal("multiple CSP policies must intersect")
	}
}
func TestEpisodeMusicUsesPublicHTTPSOrSafeR2WithoutFetching(t *testing.T) {
	resolver := externalResolverFunc(func(context.Context, string) ([]net.IPAddr, error) {
		return []net.IPAddr{{IP: net.ParseIP("93.184.216.34")}}, nil
	})
	for _, raw := range []string{"", "music/song.mp3", "episodes/song.m4a", "r2://music/song.mp3", "https://audio.example.org/song.mp3"} {
		if _, err := sanitizeEpisodeMusic(context.Background(), raw, resolver); err != nil {
			t.Fatalf("%q %v", raw, err)
		}
	}
	for _, raw := range []string{"http://audio.example.org/song.mp3", "https://127.0.0.1/song.mp3", "https://user:pass@audio.example.org/song.mp3", "javascript:alert(1)", "proofs/secret.webp", "r2://proofs/secret.webp", "https://cdn.example.org/proofs/secret.webp", "r2://music/" + strings.Repeat("a", 503)} {
		if _, err := sanitizeEpisodeMusic(context.Background(), raw, resolver); err == nil {
			t.Fatalf("accepted%q", raw)
		}
	}
	private := externalResolverFunc(func(context.Context, string) ([]net.IPAddr, error) {
		return []net.IPAddr{{IP: net.ParseIP("192.168.1.1")}}, nil
	})
	if _, err := sanitizeEpisodeMusic(context.Background(), "https://audio.example.org/song.mp3", private); err == nil {
		t.Fatal("accepted private music DNS")
	}
}
