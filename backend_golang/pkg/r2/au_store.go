package r2

import (
	"context"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"io"
	"os"
	"strconv"
	"strings"
	"sync"

	"aureader/backend/pkg/cache"
	"aureader/backend/pkg/media"

	"github.com/google/uuid"
)

const (
	R2RefPrefix            = "r2://"
	defaultAuDocCacheBytes = 64 << 20 // 64 MiB L1 cache for AU docs
	maxAuDocBytes          = 8 << 20  // 8 MiB hard read cap per AU JSON doc
)

var (
	auDocCacheMu sync.RWMutex
	auDocCache   = cache.NewStringLRU(initAuDocCacheBytes())
	auFlightMu   sync.Mutex
	auInFlight   = make(map[string]*auFlightCall)
)

func initAuDocCacheBytes() int {
	if raw := strings.TrimSpace(os.Getenv("AU_DOC_CACHE_MB")); raw != "" {
		if mb, err := strconv.Atoi(raw); err == nil && mb >= 0 {
			return mb << 20
		}
	}
	return defaultAuDocCacheBytes
}

func auDocCacheGet(key string) (string, bool) {
	auDocCacheMu.RLock()
	c := auDocCache
	auDocCacheMu.RUnlock()
	return c.Get(key)
}

func auDocCachePut(key, val string) {
	auDocCacheMu.RLock()
	c := auDocCache
	auDocCacheMu.RUnlock()
	c.Put(key, val)
}

func auDocCacheDelete(key string) {
	auDocCacheMu.RLock()
	c := auDocCache
	auDocCacheMu.RUnlock()
	c.Delete(key)
}

func auDocCacheStats() (int, int, int) {
	auDocCacheMu.RLock()
	c := auDocCache
	auDocCacheMu.RUnlock()
	return c.Stats()
}

// NewAuDocCacheForTest constructs a bounded AU cache for unit tests.
func NewAuDocCacheForTest(maxBytes int) *cache.StringLRU {
	return cache.NewStringLRU(maxBytes)
}

func swapAuDocCacheForTest(next *cache.StringLRU) *cache.StringLRU {
	auDocCacheMu.Lock()
	defer auDocCacheMu.Unlock()
	prev := auDocCache
	auDocCache = next
	return prev
}

type auFlightCall struct {
	wg  sync.WaitGroup
	val string
	err error
}

// ExtractR2Key mengekstrak key objek R2 dari "r2://<key>" atau JSON pointer
// {"r2_key":"<key>"} tanpa memerlukan instance Client.
func ExtractR2Key(val string) (string, bool) {
	trimmed := strings.TrimSpace(val)
	if strings.HasPrefix(trimmed, R2RefPrefix) {
		key := strings.TrimPrefix(trimmed, R2RefPrefix)
		key = strings.TrimLeft(key, "/")
		return key, key != ""
	}
	if strings.HasPrefix(trimmed, "{") && strings.Contains(trimmed, `"r2_key"`) {
		var ptr struct {
			R2Key string `json:"r2_key"`
		}
		if json.Unmarshal([]byte(trimmed), &ptr) == nil {
			key := strings.TrimLeft(strings.TrimSpace(ptr.R2Key), "/")
			if key != "" {
				return key, true
			}
		}
	}
	return "", false
}

// IsR2Ref memeriksa apakah nilai kolom database adalah pointer R2 ("r2://..."
// atau JSON pointer {"r2_key":"..."}).
func IsR2Ref(val string) bool {
	_, ok := ExtractR2Key(val)
	return ok
}

// KeyFromRef mengekstrak key objek R2 dari "r2://<key>", JSON pointer
// {"r2_key":"<key>"}, atau URL publik R2 untuk prefix au-modern/.
func (c *Client) KeyFromRef(val string) (string, bool) {
	if key, ok := ExtractR2Key(val); ok {
		return key, true
	}
	trimmed := strings.TrimSpace(val)
	if c != nil && c.publicURL != "" {
		prefix := c.publicURL + "/au-modern/"
		if strings.HasPrefix(trimmed, prefix) {
			return strings.TrimPrefix(trimmed, c.publicURL+"/"), true
		}
	}
	return "", false
}

func formatR2Pointer(key, pubURL string) string {
	b, _ := json.Marshal(map[string]string{
		"r2_key":     key,
		"public_url": pubURL,
	})
	return string(b)
}

// OffloadInlineMedia memindai JSON secara rekursif dan memindahkan setiap data
// URI base64 ("data:image/...;base64,...", "data:audio/...;base64,...") menjadi
// objek nyata di Cloudflare R2, lalu mengganti nilainya dengan URL publik R2.
// Dengan ini tidak ada file biner/base64 yang tersimpan di dalam JSON maupun DB.
func (c *Client) OffloadInlineMedia(ctx context.Context, rawJSON string, policy media.Policy) (string, error) {
	trimmed := strings.TrimSpace(rawJSON)
	if trimmed == "" || !strings.Contains(trimmed, "data:") {
		return rawJSON, nil
	}

	var root any
	if err := json.Unmarshal([]byte(trimmed), &root); err != nil {
		return "", fmt.Errorf("JSON tidak valid: %w", err)
	}

	transformed, changed, err := c.walkAndOffload(ctx, root, policy)
	if err != nil {
		return "", err
	}
	if !changed {
		return rawJSON, nil
	}
	encoded, err := json.Marshal(transformed)
	if err != nil {
		return "", err
	}
	return string(encoded), nil
}

func (c *Client) walkAndOffload(ctx context.Context, node any, policy media.Policy) (any, bool, error) {
	switch v := node.(type) {
	case map[string]any:
		changed := false
		for k, child := range v {
			next, ch, err := c.walkAndOffload(ctx, child, policy)
			if err != nil {
				return nil, false, err
			}
			if ch {
				v[k] = next
				changed = true
			}
		}
		return v, changed, nil
	case []any:
		changed := false
		for i, child := range v {
			next, ch, err := c.walkAndOffload(ctx, child, policy)
			if err != nil {
				return nil, false, err
			}
			if ch {
				v[i] = next
				changed = true
			}
		}
		return v, changed, nil
	case string:
		s := strings.TrimSpace(v)
		if !strings.HasPrefix(s, "data:") {
			return v, false, nil
		}
		commaIdx := strings.IndexByte(s, ',')
		if commaIdx <= 5 {
			return nil, false, fmt.Errorf("data URI tidak valid")
		}
		meta := s[5:commaIdx]
		if !strings.Contains(meta, ";base64") {
			return nil, false, fmt.Errorf("data URI wajib base64 atau unggah lewat endpoint media")
		}
		mime := strings.Split(meta, ";")[0]
		rawBytes, err := base64.StdEncoding.DecodeString(strings.TrimSpace(s[commaIdx+1:]))
		if err != nil {
			return nil, false, fmt.Errorf("gagal decode base64 media: %w", err)
		}
		ext := media.ExtensionFor(mime)
		url, _, _, err := c.StoreProcessed(ctx, "episodes", "inline"+ext, mime, rawBytes, policy, media.KindImage, media.KindAudio)
		if err != nil {
			return nil, false, err
		}
		return url, true, nil
	default:
		return node, false, nil
	}
}

// StoreAuDocument menyimpan dokumen JSON hasil AU Modern / AU Classic
// (au_script, phone_config, character_bank) ke Cloudflare R2 dan mengembalikan
// pointer ringan "r2://au-modern/..." untuk disimpan di kolom database.
func (c *Client) StoreAuDocument(ctx context.Context, prefix, name, rawJSON string, policy media.Policy) (ref string, publicURL string, err error) {
	trimmed := strings.TrimSpace(rawJSON)
	if trimmed == "" {
		return "", "", nil
	}
	if key, ok := c.KeyFromRef(trimmed); ok {
		pub := c.PublicURL(key)
		return formatR2Pointer(key, pub), pub, nil
	}

	cleaned, err := c.OffloadInlineMedia(ctx, trimmed, policy)
	if err != nil {
		return "", "", err
	}

	cleanPrefix := strings.Trim(prefix, "/")
	if cleanPrefix == "" {
		cleanPrefix = "au-modern/docs"
	}
	safeName := keySafe(name)
	if safeName == "" {
		safeName = "payload"
	}
	key := fmt.Sprintf("%s/%s-%s.json", cleanPrefix, safeName, uuid.NewString()[:12])
	body := []byte(cleaned)
	if len(body) > maxAuDocBytes {
		return "", "", fmt.Errorf("ukuran dokumen AU melebihi batas maksimum (%d byte)", maxAuDocBytes)
	}

	if err := c.Put(ctx, key, body, "application/json; charset=utf-8"); err != nil {
		return "", "", err
	}
	head, headErr := c.Head(ctx, key)
	if headErr != nil {
		_ = c.Delete(ctx, key)
		return "", "", fmt.Errorf("verifikasi dokumen AU di R2 gagal: %w", headErr)
	}
	if head.Size != int64(len(body)) {
		_ = c.Delete(ctx, key)
		return "", "", fmt.Errorf("ukuran dokumen AU di R2 tidak cocok (%d != %d)", head.Size, len(body))
	}

	auDocCachePut(key, cleaned)
	pub := c.PublicURL(key)
	return formatR2Pointer(key, pub), pub, nil
}

// ResolveAuDocument mengambil isi JSON dari Cloudflare R2 bila nilai yang
// tersimpan di database berupa pointer "r2://...", lengkap dengan L1 memory
// cache dan singleflight agar ratusan ribu pembaca paralel tidak memicu
// request berulang ke R2 untuk objek yang sama.
func (c *Client) ResolveAuDocument(ctx context.Context, refOrJSON string) (string, error) {
	trimmed := strings.TrimSpace(refOrJSON)
	if trimmed == "" || c == nil {
		return trimmed, nil
	}
	key, ok := c.KeyFromRef(trimmed)
	if !ok {
		return trimmed, nil
	}

	if cached, found := auDocCacheGet(key); found {
		return cached, nil
	}

	auFlightMu.Lock()
	if call, busy := auInFlight[key]; busy {
		auFlightMu.Unlock()
		call.wg.Wait()
		return call.val, call.err
	}
	call := &auFlightCall{}
	call.wg.Add(1)
	auInFlight[key] = call
	auFlightMu.Unlock()

	defer func() {
		auFlightMu.Lock()
		delete(auInFlight, key)
		auFlightMu.Unlock()
		call.wg.Done()
	}()

	st, err := c.Open(ctx, key, 0, 0)
	if err != nil {
		call.err = err
		return "", err
	}
	defer st.Body.Close()

	data, err := io.ReadAll(io.LimitReader(st.Body, maxAuDocBytes+1))
	if err != nil {
		call.err = err
		return "", err
	}
	if len(data) > maxAuDocBytes {
		err = fmt.Errorf("dokumen AU di R2 melebihi batas %d byte", maxAuDocBytes)
		call.err = err
		return "", err
	}
	call.val = string(data)
	auDocCachePut(key, call.val)
	return call.val, nil
}

// DeleteAuDocument menghapus dokumen AU lama dari R2 ketika diperbarui/dihapus.
func (c *Client) DeleteAuDocument(ctx context.Context, refOrJSON string) {
	if c == nil {
		return
	}
	key, ok := c.KeyFromRef(refOrJSON)
	if !ok {
		return
	}
	auDocCacheDelete(key)
	_ = c.Delete(ctx, key)
}

