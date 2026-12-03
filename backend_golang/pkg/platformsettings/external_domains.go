package platformsettings

import (
	"net"
	"strings"
)

// Domain matching always uses a DNS label boundary, never a substring.
func ExternalDomainMatches(host string, list []string) bool {
	host = strings.ToLower(strings.TrimSuffix(host, "."))
	for _, domain := range NormalizeExternalDomains(list) {
		if host == domain || strings.HasSuffix(host, "."+domain) {
			return true
		}
	}
	return false
}
func NormalizeExternalDomains(list []string) []string {
	out := make([]string, 0, len(list))
	seen := map[string]bool{}
	for _, raw := range list {
		domain := strings.ToLower(strings.TrimSuffix(strings.TrimSpace(raw), "."))
		if len(domain) > 253 || !strings.Contains(domain, ".") || net.ParseIP(domain) != nil || strings.ContainsAny(domain, "/:@*?#\\ \t\r\n") {
			continue
		}
		valid := true
		for _, label := range strings.Split(domain, ".") {
			if label == "" || len(label) > 63 || label[0] == '-' || label[len(label)-1] == '-' {
				valid = false
				break
			}
			for _, r := range label {
				if !(r >= 'a' && r <= 'z' || r >= '0' && r <= '9' || r == '-') {
					valid = false
				}
			}
		}
		if valid && !seen[domain] {
			seen[domain] = true
			out = append(out, domain)
		}
	}
	return out
}
