package aiauthor

import (
	"context"
	"fmt"
	"net"
	"net/http"
	"net/netip"
	"net/url"
	"strconv"
	"strings"
	"time"
)

func NormalizeRoutingEndpoint(kind, endpoint, model string) (string, error) {
	endpoint = strings.TrimSpace(endpoint)
	if endpoint == "" {
		switch kind {
		case "openai_compatible", "openai_compatible_system":
			endpoint = "https://api.openai.com/v1/chat/completions"
		case "openai_responses":
			endpoint = "https://api.openai.com/v1/responses"
		case "anthropic":
			endpoint = "https://api.anthropic.com/v1/messages"
		case "gemini":
			endpoint = "https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"
		default:
			return "", fmt.Errorf("Jenis protokol AI tidak didukung.")
		}
	}
	if kind == "gemini" {
		if model == "" || len(model) > 128 || strings.Contains(model, "..") || strings.ContainsAny(model, "/\\?#:{} \t\r\n") {
			return "", fmt.Errorf("Nama model Gemini tidak valid.")
		}
		// Persist a template, not the currently selected model. A later model
		// edit must not silently keep calling the former model in a fixed URL.
		if index := strings.LastIndex(endpoint, "/models/"); index >= 0 && strings.HasSuffix(endpoint, ":generateContent") {
			name := endpoint[index+len("/models/") : len(endpoint)-len(":generateContent")]
			if name != "" && !strings.Contains(name, "/") {
				endpoint = endpoint[:index+len("/models/")] + "{model}:generateContent"
			}
		}
	}
	return endpoint, nil
}

// Configuration validation does not contact an operator-supplied host. DNS is
// checked again inside DialContext, then the connection uses that exact IP.
func ValidateRoutingEndpoint(kind, endpoint string, allowLocal bool) error {
	if kind != "openai_compatible" && kind != "openai_compatible_system" && kind != "openai_responses" && kind != "anthropic" && kind != "gemini" {
		return fmt.Errorf("Jenis protokol AI tidak didukung.")
	}
	if len(endpoint) > 2048 || strings.ContainsAny(endpoint, "\r\n\t\\") {
		return fmt.Errorf("URL endpoint AI tidak valid.")
	}
	if kind == "gemini" {
		if _, err := url.Parse(endpoint); err != nil || strings.Count(endpoint, "{model}") > 1 {
			return fmt.Errorf("Placeholder endpoint AI tidak valid.")
		}
		endpoint = strings.ReplaceAll(endpoint, "{model}", "model")
	}
	if strings.ContainsAny(endpoint, "{}") {
		return fmt.Errorf("Placeholder endpoint AI tidak valid.")
	}
	u, err := url.Parse(endpoint)
	if err != nil || u.Hostname() == "" || u.User != nil || u.RawQuery != "" || u.ForceQuery || u.Fragment != "" || u.Opaque != "" {
		return fmt.Errorf("Endpoint harus berupa URL HTTPS tanpa kredensial, query, atau fragment.")
	}
	host := strings.ToLower(strings.TrimSuffix(u.Hostname(), "."))
	loop := host == "localhost"
	if ip, e := netip.ParseAddr(host); e == nil {
		loop = ip.Unmap().IsLoopback()
		if !routingPublicIP(ip) && !(allowLocal && loop) {
			return fmt.Errorf("Endpoint jaringan privat tidak diizinkan.")
		}
	}
	if host == "localhost" || strings.HasSuffix(host, ".localhost") || strings.HasSuffix(host, ".local") || strings.HasSuffix(host, ".internal") || host == "metadata.google.internal" {
		if !(allowLocal && host == "localhost") {
			return fmt.Errorf("Endpoint jaringan privat tidak diizinkan.")
		}
	}
	if u.Scheme != "https" && !(allowLocal && loop && u.Scheme == "http") {
		return fmt.Errorf("Endpoint AI wajib memakai HTTPS.")
	}
	if port := u.Port(); port != "" {
		n, e := strconv.Atoi(port)
		if e != nil || n < 1 || n > 65535 {
			return fmt.Errorf("Port endpoint AI tidak valid.")
		}
	}
	return nil
}

var routingDeniedRanges = []netip.Prefix{
	netip.MustParsePrefix("0.0.0.0/8"), netip.MustParsePrefix("100.64.0.0/10"),
	netip.MustParsePrefix("192.0.0.0/24"), netip.MustParsePrefix("192.0.2.0/24"),
	netip.MustParsePrefix("198.18.0.0/15"), netip.MustParsePrefix("198.51.100.0/24"),
	netip.MustParsePrefix("203.0.113.0/24"), netip.MustParsePrefix("240.0.0.0/4"),
	netip.MustParsePrefix("2001:db8::/32"), netip.MustParsePrefix("2001::/32"),
	netip.MustParsePrefix("64:ff9b::/96"), netip.MustParsePrefix("64:ff9b:1::/48"),
	netip.MustParsePrefix("2002::/16"),
	netip.MustParsePrefix("::/96"), netip.MustParsePrefix("100::/64"),
	netip.MustParsePrefix("fec0::/10"), netip.MustParsePrefix("192.88.99.0/24"),
}

func routingPublicIP(ip netip.Addr) bool {
	ip = ip.Unmap()
	if !ip.IsValid() || !ip.IsGlobalUnicast() || ip.IsPrivate() || ip.IsLoopback() || ip.IsLinkLocalUnicast() {
		return false
	}
	for _, prefix := range routingDeniedRanges {
		if prefix.Contains(ip) {
			return false
		}
	}
	return true
}

func routingHTTPClient(timeout time.Duration, allowLocal bool) *http.Client {
	transport := http.DefaultTransport.(*http.Transport).Clone()
	transport.Proxy = nil
	dialer := net.Dialer{Timeout: 10 * time.Second, KeepAlive: 30 * time.Second}
	transport.DialContext = func(ctx context.Context, network, address string) (net.Conn, error) {
		host, port, err := net.SplitHostPort(address)
		if err != nil {
			return nil, ErrProvider
		}
		ips, err := net.DefaultResolver.LookupNetIP(ctx, "ip", host)
		if err != nil || len(ips) == 0 {
			return nil, ErrProvider
		}
		for _, ip := range ips {
			if !routingPublicIP(ip) && !(allowLocal && ip.Unmap().IsLoopback()) {
				return nil, ErrProvider
			}
		}
		for _, ip := range ips {
			conn, e := dialer.DialContext(ctx, network, net.JoinHostPort(ip.String(), port))
			if e == nil {
				return conn, nil
			}
			err = e
		}
		return nil, err
	}
	return &http.Client{Timeout: timeout, Transport: transport, CheckRedirect: func(_ *http.Request, _ []*http.Request) error { return http.ErrUseLastResponse }}
}
