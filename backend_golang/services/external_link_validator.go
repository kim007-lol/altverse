package services

import (
	"context"
	"errors"
	"fmt"
	"html"
	"io"
	"mime"
	"net"
	"net/http"
	"net/netip"
	"net/url"
	"os"
	"path"
	"regexp"
	"strings"
	"time"

	"aureader/backend/config"
	"aureader/backend/errorhandler"
	"aureader/backend/pkg/media"
	"aureader/backend/pkg/platformsettings"
)

const ExternalSourceWarning = "Tautan ini berada di luar Altverse. Persetujuan bukan jaminan keamanan atau kepemilikan; konten dapat berubah. Paywall Altverse tidak dapat melindungi URL publik di luar Altverse."

type ExternalLinkResult struct {
	URL           string `json:"external_url,omitempty"`
	NormalizedURL string `json:"normalized_url"`
	Domain        string `json:"domain"`
	Embeddable    bool   `json:"embeddable"`
	TrustTier     string `json:"trust_tier"`
	ReviewStatus  string `json:"review_status"`
	ReviewReason  string `json:"review_reason,omitempty"`
	Warning       string `json:"warning"`
}
type externalDNSResolver interface {
	LookupIPAddr(context.Context, string) ([]net.IPAddr, error)
}
type ExternalLinkChecker interface {
	Check(context.Context, string) (*ExternalLinkResult, error)
}
type ExternalLinkValidator struct {
	resolver     externalDNSResolver
	dial         func(context.Context, string, string) (net.Conn, error)
	roundTripper http.RoundTripper // test seam; production always uses the guarded transport.
	settings     func() platformsettings.Settings
}

func NewExternalLinkValidator() *ExternalLinkValidator {
	return &ExternalLinkValidator{resolver: net.DefaultResolver, dial: (&net.Dialer{Timeout: 3 * time.Second}).DialContext, settings: platformsettings.Current}
}

func NormalizeExternalURL(raw string) (*url.URL, error) {
	raw = strings.TrimSpace(raw)
	if len(raw) == 0 || len(raw) > 1024 || strings.ContainsAny(raw, "\\\r\n\x00\t") {
		return nil, errors.New("tautan tidak valid")
	}
	u, err := url.Parse(raw)
	if err != nil || u.Scheme != "https" || u.Opaque != "" || u.User != nil || u.Hostname() == "" || u.Port() != "" && u.Port() != "443" {
		return nil, errors.New("gunakan tautan HTTPS publik tanpa akun, sandi, atau port khusus")
	}
	host := strings.ToLower(strings.TrimSuffix(u.Hostname(), "."))
	if net.ParseIP(host) != nil || len(platformsettings.NormalizeExternalDomains([]string{host})) != 1 {
		return nil, errors.New("gunakan nama domain publik yang valid")
	}
	if isInternalExternalStoryHost(host) {
		return nil, errors.New("tautan eksternal tidak boleh mengarah ke halaman atau layanan internal Altverse")
	}
	for _, suffix := range []string{".localhost", ".local", ".internal", ".test", ".invalid", ".onion"} {
		if strings.HasSuffix(host, suffix) {
			return nil, errors.New("domain lokal tidak diizinkan")
		}
	}
	if strings.ContainsAny(u.Path, "\\\x00\r\n") {
		return nil, errors.New("path tautan tidak valid")
	}
	switch strings.ToLower(path.Ext(u.Path)) {
	case ".apk", ".exe", ".msi", ".dmg", ".zip", ".rar", ".7z", ".pdf", ".js", ".svg", ".png", ".jpg", ".jpeg", ".gif", ".mp3", ".wav", ".mp4", ".webm":
		return nil, errors.New("tautan harus membuka halaman cerita HTML, bukan berkas unduhan")
	}
	u.Host = host
	u.Fragment = ""
	u.RawFragment = ""
	u.Path = strings.TrimRight(u.Path, "/")
	u.RawPath = ""
	q, err := url.ParseQuery(u.RawQuery)
	if err != nil {
		return nil, errors.New("query tautan tidak valid")
	}
	for key := range q {
		if strings.HasPrefix(strings.ToLower(key), "utm_") || strings.EqualFold(key, "fbclid") || strings.EqualFold(key, "gclid") {
			q.Del(key)
		}
	}
	u.RawQuery = q.Encode()
	if len(u.String()) > 1024 {
		return nil, errors.New("tautan terlalu panjang setelah dinormalisasi")
	}
	return u, nil
}

func isInternalExternalStoryHost(host string) bool {
	domains := []string{"altverse.web.id"}
	origins := []string{os.Getenv("WEB_APP_URL"), os.Getenv("APP_URL")}
	if config.App != nil {
		origins = append(origins, config.App.WebAppURL, config.App.AppURL)
	}
	for _, raw := range origins {
		if origin, err := url.Parse(raw); err == nil && origin.Hostname() != "" {
			domains = append(domains, strings.ToLower(strings.TrimSuffix(origin.Hostname(), ".")))
		}
	}
	// Same-origin scripts in a sandbox can otherwise escape their frame. Keep
	// every internal subdomain out, even if an admin trusts its hosting domain.
	return platformsettings.ExternalDomainMatches(host, domains)
}

var deniedExternalRanges = []string{"0.0.0.0/8", "100.64.0.0/10", "192.0.0.0/24", "192.0.2.0/24", "198.18.0.0/15", "198.51.100.0/24", "203.0.113.0/24", "224.0.0.0/4", "240.0.0.0/4", "64:ff9b::/96", "64:ff9b:1::/48", "2001::/32", "2001:db8::/32", "2002::/16"}

func publicExternalIP(ip net.IP) bool {
	a, ok := netip.AddrFromSlice(ip)
	if !ok {
		return false
	}
	a = a.Unmap()
	if !a.IsGlobalUnicast() || a.IsPrivate() || a.IsLoopback() || a.IsLinkLocalUnicast() || a.IsUnspecified() {
		return false
	}
	for _, raw := range deniedExternalRanges {
		if netip.MustParsePrefix(raw).Contains(a) {
			return false
		}
	}
	return true
}
func (v *ExternalLinkValidator) publicAddresses(ctx context.Context, host string) ([]net.IPAddr, error) {
	ips, err := v.resolver.LookupIPAddr(ctx, host)
	if err != nil || len(ips) == 0 {
		return nil, errors.New("domain belum dapat dijangkau")
	}
	for _, ip := range ips {
		if ip.Zone != "" || !publicExternalIP(ip.IP) {
			return nil, errors.New("alamat jaringan privat atau khusus tidak diizinkan")
		}
	}
	return ips, nil
}
func (v *ExternalLinkValidator) guardedDial(ctx context.Context, network, address string) (net.Conn, error) {
	host, port, err := net.SplitHostPort(address)
	if err != nil || port != "443" {
		return nil, errors.New("alamat koneksi tidak diizinkan")
	}
	ips, err := v.publicAddresses(ctx, host)
	if err != nil {
		return nil, err
	}
	var last error
	for _, ip := range ips { // Pin the exact validated IP; never pass the hostname to a second resolver.
		conn, e := v.dial(ctx, network, net.JoinHostPort(ip.IP.String(), port))
		if e == nil {
			return conn, nil
		}
		last = e
	}
	return nil, last
}
func (v *ExternalLinkValidator) validateTarget(ctx context.Context, raw string) (*url.URL, error) {
	u, err := NormalizeExternalURL(raw)
	if err != nil {
		return nil, err
	}
	p := v.settings()
	host := u.Hostname()
	if platformsettings.ExternalDomainMatches(host, p.ExternalBlockedDomains) || platformsettings.ExternalDomainMatches(host, p.ExternalShortenerDomains) {
		return nil, errors.New("domain ini diblokir atau merupakan pemendek tautan")
	}
	if !platformsettings.ExternalDomainMatches(host, p.ExternalTrustedDomains) && !p.ExternalAllowCustomDomains {
		return nil, errors.New("domain kustom belum diizinkan")
	}
	if _, err = v.publicAddresses(ctx, host); err != nil {
		return nil, err
	}
	// Review identity and navigation are distinct: SPA fragments and trailing
	// slashes can be meaningful to the external reader.
	navigation, _ := url.Parse(strings.TrimSpace(raw))
	navigation.Scheme = "https"
	navigation.Host = u.Host
	if len(navigation.String()) > 1024 {
		return nil, errors.New("tautan terlalu panjang setelah dinormalisasi")
	}
	return navigation, nil
}
func (v *ExternalLinkValidator) Check(ctx context.Context, raw string) (*ExternalLinkResult, error) {
	ctx, cancel := context.WithTimeout(ctx, 5*time.Second)
	defer cancel()
	target, err := v.validateTarget(ctx, raw)
	if err != nil {
		return nil, errorhandler.NewValidation("Tautan cerita tidak dapat digunakan: " + err.Error() + ".")
	}
	transport := v.roundTripper
	if transport == nil {
		transport = &http.Transport{Proxy: nil, DialContext: v.guardedDial, DisableKeepAlives: true, TLSHandshakeTimeout: 3 * time.Second, ResponseHeaderTimeout: 3 * time.Second, MaxResponseHeaderBytes: 32 << 10}
	}
	client := &http.Client{Timeout: 5 * time.Second, Transport: transport, CheckRedirect: func(req *http.Request, via []*http.Request) error {
		if len(via) > 3 {
			return errors.New("terlalu banyak pengalihan tautan")
		}
		_, err := v.validateTarget(ctx, req.URL.String())
		return err
	}}
	req, _ := http.NewRequestWithContext(ctx, http.MethodGet, target.String(), nil)
	req.Header.Set("Accept", "text/html, application/xhtml+xml")
	response, err := client.Do(req)
	if err != nil {
		return nil, errorhandler.NewValidation("Tautan belum berhasil diperiksa. Pastikan cerita dapat diakses publik, lalu coba lagi.")
	}
	defer response.Body.Close()
	if response.StatusCode < 200 || response.StatusCode >= 300 {
		return nil, errorhandler.NewValidation("Halaman cerita tidak dapat dibuka tanpa login atau sedang tidak tersedia.")
	}
	contentType, _, err := mime.ParseMediaType(response.Header.Get("Content-Type"))
	if err != nil || contentType != "text/html" && contentType != "application/xhtml+xml" {
		return nil, errorhandler.NewValidation("Tautan harus membuka halaman cerita HTML, bukan unduhan.")
	}
	body, err := io.ReadAll(io.LimitReader(response.Body, 64<<10))
	if err != nil {
		return nil, errorhandler.NewValidation("Isi halaman belum dapat diperiksa. Coba lagi.")
	}
	if !strings.Contains(strings.ToLower(string(body)), "<html") && !strings.Contains(strings.ToLower(string(body)), "<!doctype html") {
		return nil, errorhandler.NewValidation("Tautan tidak mengembalikan dokumen halaman HTML.")
	}
	final, err := NormalizeExternalURL(response.Request.URL.String())
	if err != nil {
		return nil, errorhandler.NewValidation("Tujuan pengalihan tidak valid.")
	}
	tier := "custom"
	if platformsettings.ExternalDomainMatches(final.Hostname(), v.settings().ExternalTrustedDomains) {
		tier = "trusted"
	}
	reason := "Tautan baru memerlukan pemeriksaan isi dan kepemilikan oleh admin."
	scan := strings.ToLower(final.Hostname() + final.Path)
	if title := regexp.MustCompile("(?is)<title[^>]*>(.*?)</title>").FindSubmatch(body); len(title) > 1 {
		scan += " " + strings.ToLower(html.UnescapeString(string(title[1])))
	}
	for _, word := range []string{"judol", "judi", "casino", "slot", "phishing"} {
		if strings.Contains(scan, word) {
			reason = "Pemeriksaan manual diperlukan karena halaman mengandung kata yang perlu ditinjau. Deteksi kata bukan penetapan pelanggaran."
			break
		}
	}
	origin := strings.TrimRight(os.Getenv("WEB_APP_URL"), "/")
	if origin == "" {
		origin = "https://altverse.web.id"
	}
	return &ExternalLinkResult{URL: response.Request.URL.String(), NormalizedURL: final.String(), Domain: final.Hostname(), Embeddable: externalEmbeddable(response.Header, final, origin), TrustTier: tier, ReviewStatus: "pending_review", ReviewReason: reason, Warning: ExternalSourceWarning}, nil
}
func externalEmbeddable(headers http.Header, target *url.URL, frameOrigin string) bool {
	for _, header := range headers.Values("X-Frame-Options") {
		for _, value := range strings.Split(header, ",") {
			switch strings.ToUpper(strings.TrimSpace(value)) {
			case "SAMEORIGIN":
				if target.Scheme+"://"+target.Host != frameOrigin {
					return false
				}
			default:
				return false
			}
		}
	}
	for _, header := range headers.Values("Content-Security-Policy") {
		for _, policy := range strings.Split(header, ",") {
			found := false
			for _, directive := range strings.Split(policy, ";") {
				parts := strings.Fields(directive)
				if len(parts) == 0 || !strings.EqualFold(parts[0], "frame-ancestors") {
					continue
				}
				if found || len(parts) < 2 {
					return false
				}
				found = true
				allowed := false
				for _, source := range parts[1:] {
					if source == "'none'" {
						return false
					}
					if source == "*" || source == "https:" || source == "'self'" && target.Scheme+"://"+target.Host == frameOrigin || source == frameOrigin || source == frameOrigin+"/" {
						allowed = true
					}
				}
				if !allowed {
					return false
				}
			}
		}
	}
	return true
}

// Music is browser-rendered only; validation performs DNS checks without fetching.
func SanitizeEpisodeMusic(ctx context.Context, raw string) (string, error) {
	return sanitizeEpisodeMusic(ctx, raw, net.DefaultResolver)
}
func sanitizeEpisodeMusic(ctx context.Context, raw string, resolver externalDNSResolver) (string, error) {
	raw = strings.TrimSpace(raw)
	if raw == "" {
		return "", nil
	}
	if len(raw) > 512 {
		return "", errorhandler.NewValidation("Tautan musik terlalu panjang.")
	}
	if !strings.Contains(raw, "://") {
		if media.IsSafeMediaKey(raw) {
			return raw, nil
		}
		return "", errorhandler.NewValidation("Gunakan berkas musik yang diunggah atau URL HTTPS publik.")
	}
	if strings.HasPrefix(raw, "r2://") {
		if media.IsSafeMediaKey(strings.TrimPrefix(raw, "r2://")) {
			return raw, nil
		}
		return "", errorhandler.NewValidation("Path musik tidak valid.")
	}
	u, err := url.Parse(raw)
	if err != nil || u.Scheme != "https" || u.User != nil || u.Hostname() == "" || u.Fragment != "" || u.Port() != "" && u.Port() != "443" || strings.ContainsAny(raw, "\\\r\n\x00") {
		return "", errorhandler.NewValidation("Gunakan URL musik HTTPS publik tanpa sandi atau port khusus.")
	}
	if net.ParseIP(u.Hostname()) != nil {
		return "", errorhandler.NewValidation("Alamat IP langsung tidak diizinkan untuk musik.")
	}
	if err := media.ValidateSafeMediaRef(raw); err != nil {
		return "", errorhandler.NewValidation("Tautan musik tidak valid.")
	}
	checkCtx, cancel := context.WithTimeout(ctx, 3*time.Second)
	defer cancel()
	v := NewExternalLinkValidator()
	v.resolver = resolver
	if _, err = v.publicAddresses(checkCtx, u.Hostname()); err != nil {
		return "", errorhandler.NewValidation(fmt.Sprintf("Domain musik tidak dapat digunakan: %v.", err))
	}
	return raw, nil
}
