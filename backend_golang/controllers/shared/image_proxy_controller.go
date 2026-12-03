package shared

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"io"
	"log"
	"net/http"
	pkgpath "path"
	"strconv"
	"strings"
	"time"

	"aureader/backend/middleware"
	"aureader/backend/pkg/cache"
	"aureader/backend/pkg/media"
	"aureader/backend/pkg/r2"

	"github.com/gin-gonic/gin"
)

// ImageProxyController menyajikan objek R2 lewat domain API dengan LRU cache.
//
// Controller ini memakai *r2.Client yang sama dengan jalur upload, bukan klien
// S3 kedua: satu tempat untuk konfigurasi bucket, satu tempat untuk
// Head/Get/GetRange. Responnya menghormati ETag, If-Modified-Since dan Range -
// tanpa itu reader mengunduh ulang seluruh halaman setiap kali bergeser, dan
// seek pada musik episode tidak bisa dilayani sama sekali.
type ImageProxyController struct {
	store             *r2.Client
	lru               *cache.LRUCache
	episodeMediaGuard episodeMediaGuard
}

// NewImageProxyController mengembalikan nil bila storage tidak dikonfigurasi,
// supaya routes bisa menolak rute /images alih-alih mendaftarkan handler yang
// panic saat request pertama.
func NewImageProxyController(store *r2.Client, cacheSizeMB int) *ImageProxyController {
	if store == nil {
		return nil
	}
	return &ImageProxyController{store: store, lru: cache.NewLRUCache(cacheSizeMB)}
}

// maxProxyImageBytes membatasi objek yang dibaca ke memori. Di atas ini file
// di-stream, bukan di-buffer, supaya satu objek raksasa tidak menghabiskan RAM.
const maxProxyImageBytes = 15 << 20

// maxCacheableBytes: halaman komik hasil pipeline pkg/media selalu di bawah ini
// (plafon admin default 8 MB). Objek yang lebih besar tidak masuk LRU karena
// akan menggeser halaman yang benar-benar dibaca orang.
const maxCacheableBytes = 12 << 20

// imageKeyPrefixes adalah prefix bucket yang boleh disajikan proxy. Tanpa
// allowlist, path apa pun di bucket (termasuk file privat/export) bisa dibaca.
var imageKeyPrefixes = media.SafePublicMediaPrefixes

// safeImageTypes hanya memuat format raster; SVG dan HTML tidak boleh disajikan
// dengan content type aslinya agar tidak menjadi stored XSS di origin API.
var safeImageTypes = map[string]bool{
	"image/jpeg": true,
	"image/png":  true,
	"image/webp": true,
	"image/gif":  true,
	"image/avif": true,
}

// safeAudioTypes dipakai musik episode yang disajikan lewat proxy yang sama.
// Audio tidak bisa dieksekusi browser, jadi aman memakai content type aslinya.
var safeAudioTypes = map[string]bool{
	"audio/mpeg":  true,
	"audio/mp4":   true,
	"audio/aac":   true,
	"audio/ogg":   true,
	"audio/wav":   true,
	"audio/x-wav": true,
}

func isSafeInlineType(ct string) bool {
	return safeImageTypes[ct] || safeAudioTypes[ct]
}

func validImageKey(p string) bool {
	return media.IsSafeMediaKey(p)
}

// proxyImageContentType memilih content type yang aman. Ketika sample byte
// tersedia, isi objek wajib lolos inspeksi anti-HTML/SVG dan image harus cocok
// dengan magic-bytes asli dari pkg/media agar payload berisiko tidak pernah
// disajikan inline meski Content-Type R2 disamarkan.
func proxyImageContentType(declared string, sample []byte) (contentType string, inline bool) {
	ct := strings.ToLower(strings.TrimSpace(strings.Split(declared, ";")[0]))
	if len(sample) > 0 {
		if media.LooksLikeMarkupOrScript(sample) {
			return "application/octet-stream", false
		}
		if detected, err := media.Detect("", declared, sample); err == nil {
			if (detected.Kind == media.KindImage || detected.Kind == media.KindAudio) && isSafeInlineType(detected.MIME) {
				return detected.MIME, true
			}
			return "application/octet-stream", false
		}
		if safeAudioTypes[ct] {
			return ct, true
		}
		return "application/octet-stream", false
	}
	if isSafeInlineType(ct) {
		return ct, true
	}
	return "application/octet-stream", false
}

// Serve handles GET /images/*filepath
func (h *ImageProxyController) Serve(c *gin.Context) {
	key := strings.TrimPrefix(c.Param("filepath"), "/")
	if !validImageKey(key) {
		c.JSON(http.StatusNotFound, gin.H{"error": "image not found"})
		return
	}

	ctx := c.Request.Context()
	guarded := h.episodeMediaGuard != nil && needsEpisodeMediaGuard(key)
	if guarded {
		c.Header("Cache-Control", "private, no-store")
		allowed, err := h.episodeMediaGuard(ctx, key, uint64(middleware.GetUserID(c)), middleware.GetUserRole(c) == "admin")
		if err != nil {
			c.JSON(http.StatusServiceUnavailable, gin.H{"error": "image unavailable"})
			return
		}
		if !allowed {
			c.JSON(http.StatusNotFound, gin.H{"error": "image not found"})
			return
		}
	}

	// Metadata dulu: ETag + Last-Modified memungkinkan 304 tanpa membaca body,
	// dan ukuran menentukan jalur (buffer vs stream).
	head, err := h.store.Head(ctx, key)
	if err != nil {
		if r2.IsObjectMissing(err) {
			c.JSON(http.StatusNotFound, gin.H{"error": "image not found"})
		} else {
			log.Printf("[IMAGE] R2 head error for %s: %v", key, err)
			c.JSON(http.StatusBadGateway, gin.H{"error": "failed to read image"})
		}
		return
	}

	etag := `"` + head.ETag + `"`
	c.Header("ETag", etag)
	c.Header("Vary", "Accept-Encoding")
	c.Header("Accept-Ranges", "bytes")
	if !guarded {
		c.Header("Cache-Control", "public, max-age=86400, immutable")
	}
	if !head.LastModified.IsZero() {
		c.Header("Last-Modified", head.LastModified.UTC().Format(http.TimeFormat))
	}

	if etagMatches(c.GetHeader("If-None-Match"), etag) {
		c.Status(http.StatusNotModified)
		return
	}

	if cached := h.lru.Get(key); cached != nil {
		h.serveBytes(c, cached.Data, cached.ContentType, head.LastModified, "HIT")
		return
	}

	// Objek besar (musik, halaman raksasa) tidak pernah di-buffer.
	if head.Size > maxProxyImageBytes {
		h.serveStreamed(c, key, head, etag)
		return
	}

	output, err := h.store.Open(ctx, key, 0, 0)
	if err != nil {
		if r2.IsObjectMissing(err) {
			c.JSON(http.StatusNotFound, gin.H{"error": "image not found"})
		} else {
			log.Printf("[IMAGE] R2 fetch error for %s: %v", key, err)
			c.JSON(http.StatusInternalServerError, gin.H{"error": "failed to fetch image"})
		}
		return
	}
	defer output.Body.Close()

	data, err := io.ReadAll(io.LimitReader(output.Body, maxProxyImageBytes+1))
	if err != nil {
		// Klien menutup koneksi (batal preload) - bukan error server.
		if errors.Is(err, io.ErrClosedPipe) || ctx.Err() != nil {
			return
		}
		if errors.Is(err, context.DeadlineExceeded) {
			c.JSON(http.StatusGatewayTimeout, gin.H{"error": "image read timed out"})
			return
		}
		c.JSON(http.StatusInternalServerError, gin.H{"error": "failed to read image"})
		return
	}
	if len(data) > maxProxyImageBytes {
		c.JSON(http.StatusRequestEntityTooLarge, gin.H{"error": "image too large"})
		return
	}

	declared := head.ContentType
	if output.ContentType != "" {
		declared = output.ContentType
	}
	contentType, _ := proxyImageContentType(declared, data)

	// Musik tidak masuk LRU: cache gambar harus tetap penuh oleh gambar yang
	// benar-benar dibaca reader.
	if safeImageTypes[contentType] && len(data) <= maxCacheableBytes {
		h.lru.Put(key, &cache.CachedImage{Data: data, ContentType: contentType})
	}

	h.serveBytes(c, data, contentType, head.LastModified, "MISS")
}

// serveBytes melayani objek yang sudah di memori lewat http.ServeContent, yang
// menghitung Range, If-Range dan If-Modified-Since beserta status code-nya
// dengan benar.
func (h *ImageProxyController) serveBytes(c *gin.Context, data []byte, contentType string,
	lastModified time.Time, cacheStatus string) {
	inline := isSafeInlineType(contentType)
	if !inline {
		contentType = "application/octet-stream"
	}

	c.Header("Content-Type", contentType)
	c.Header("X-Content-Type-Options", "nosniff")
	c.Header("Content-Security-Policy", "default-src 'none'; sandbox")
	c.Header("X-Cache", cacheStatus)
	disposition := "attachment"
	if inline {
		disposition = "inline"
	}
	c.Header("Content-Disposition", disposition+`; filename="`+r2.SafeFilename(pkgpath.Base(c.Param("filepath")))+`"`)

	// Nama sengaja dikosongkan: http.ServeContent akan memakai ekstensi file
	// ("…png") untuk menyunat content type bila header belum terisi. Kita sudah
	// memutuskan tipe dari isi objek, bukan dari namanya, dan tidak boleh
	// dibatalkan di sini.
	http.ServeContent(c.Writer, c.Request, "", lastModified, bytes.NewReader(data))
}

// serveStreamed menyalurkan objek yang terlalu besar untuk di-buffer. Range
// dihitung manual karena io.Copy dari S3 tidak punya posisi acak; tanpa 206
// pemutar musik tidak bisa seek dan akan mengunduh seluruh file tiap perpindahan
// posisi.
func (h *ImageProxyController) serveStreamed(c *gin.Context, key string, head r2.HeadResult, etag string) {
	ctx := c.Request.Context()
	contentType, inline := proxyImageContentType(head.ContentType, nil)

	c.Header("Content-Type", contentType)
	c.Header("X-Content-Type-Options", "nosniff")
	c.Header("Content-Security-Policy", "default-src 'none'; sandbox")
	c.Header("X-Cache", "MISS")
	disposition := "attachment"
	if inline {
		disposition = "inline"
	}
	c.Header("Content-Disposition", disposition+`; filename="`+r2.SafeFilename(pkgpath.Base(key))+`"`)

	start := int64(0)
	var length int64 // 0 = objek utuh, tanpa header Range ke R2
	status := http.StatusOK

	if wantRange := c.GetHeader("Range"); wantRange != "" && ifRangeMatches(c.GetHeader("If-Range"), etag, head.LastModified) {
		s, l, verdict := parseByteRange(wantRange, head.Size)
		switch verdict {
		case rangePartial:
			start, length = s, l
			status = http.StatusPartialContent
			c.Header("Content-Range", fmt.Sprintf("bytes %d-%d/%d", start, start+length-1, head.Size))
		case rangeUnsatisfiable:
			// Rentangnya sah tetapi tidak bisa dipenuhi (mulai di luar objek) →
			// 416 dengan total ukuran, sesuai RFC 7233.
			c.Header("Content-Range", "bytes */"+strconv.FormatInt(head.Size, 10))
			c.Status(http.StatusRequestedRangeNotSatisfiable)
			return
		default:
			// Range rusak atau multirange: diabaikan, objek utuh dikirim 200 -
			// sama seperti yang dilakukan http.ServeContent.
		}
	}

	out, err := h.store.Open(ctx, key, start, length)
	if err != nil {
		if r2.IsObjectMissing(err) {
			c.JSON(http.StatusNotFound, gin.H{"error": "image not found"})
			return
		}
		log.Printf("[IMAGE] R2 read error for %s: %v", key, err)
		c.JSON(http.StatusBadGateway, gin.H{"error": "failed to stream image"})
		return
	}
	defer out.Body.Close()

	if out.Size > 0 {
		c.Header("Content-Length", strconv.FormatInt(out.Size, 10))
	}
	c.Status(status)

	written, err := io.Copy(c.Writer, out.Body)
	if err != nil && ctx.Err() == nil {
		log.Printf("[IMAGE] stream aborted for %s after %d bytes: %v", key, written, err)
	}
}

// Verdict parseByteRange. net/http punya parser range tetapi tidak
// mengekspornya, jadi format bytes= yang umum diimplementasikan di sini.
const (
	rangeIgnored = iota
	rangePartial
	rangeUnsatisfiable
)

// parseByteRange mendukung tiga bentuk yang dipakai pemutar musik dan loader
// gambar: "bytes=a-b", "bytes=a-", "bytes=-n". Multirange diabaikan (kirim 200)
// karena multipart/byteranges tidak dibutuhkan di sini.
func parseByteRange(spec string, size int64) (start, length int64, verdict int) {
	spec = strings.TrimSpace(spec)
	if len(spec) < len("bytes=") || !strings.EqualFold(spec[:len("bytes=")], "bytes=") {
		return 0, 0, rangeIgnored
	}
	fields := strings.Split(spec[len("bytes="):], ",")
	if len(fields) != 1 {
		return 0, 0, rangeIgnored
	}
	from, to, found := strings.Cut(strings.TrimSpace(fields[0]), "-")
	if !found || (from == "" && to == "") {
		return 0, 0, rangeIgnored
	}

	// bytes=-N → N byte terakhir.
	if from == "" {
		n, err := strconv.ParseInt(to, 10, 64)
		if err != nil || n <= 0 {
			return 0, 0, rangeIgnored
		}
		if size == 0 {
			return 0, 0, rangeUnsatisfiable
		}
		if n > size {
			n = size
		}
		return size - n, n, rangePartial
	}

	s, err := strconv.ParseInt(from, 10, 64)
	if err != nil || s < 0 {
		return 0, 0, rangeIgnored
	}
	if s >= size {
		return 0, 0, rangeUnsatisfiable
	}

	// bytes=a- → sampai akhir objek.
	if to == "" {
		return s, size - s, rangePartial
	}

	e, err := strconv.ParseInt(to, 10, 64)
	if err != nil || e < s {
		return 0, 0, rangeIgnored
	}
	if e >= size {
		e = size - 1
	}
	return s, e - s + 1, rangePartial
}

// ifRangeMatches menolak If-Range yang tidak cocok; kalau begitu server harus
// mengirim 200 utuh, bukan 206 dari versi objek yang lain.
func ifRangeMatches(ifRange, etag string, lastModified time.Time) bool {
	if ifRange == "" {
		return true
	}
	if etagMatches(ifRange, etag) {
		return true
	}
	if !lastModified.IsZero() {
		if t, err := http.ParseTime(ifRange); err == nil {
			return lastModified.Truncate(time.Second).Equal(t.UTC().Truncate(time.Second))
		}
	}
	return false
}

// etagMatches mendukung If-None-Match: "*", daftar ETag, dan ETag weak (W/).
func etagMatches(match, etag string) bool {
	match = strings.TrimSpace(match)
	if match == "" {
		return false
	}
	if match == "*" {
		return true
	}
	for _, cand := range strings.Split(match, ",") {
		cand = strings.TrimSpace(cand)
		cand = strings.TrimPrefix(cand, "W/")
		etagCmp := strings.TrimPrefix(etag, "W/")
		if cand == etagCmp {
			return true
		}
	}
	return false
}

// CacheStats returns LRU cache statistics.
func (h *ImageProxyController) CacheStats(c *gin.Context) {
	items, sizeBytes, maxBytes := h.lru.Stats()
	usage := 0.0
	if maxBytes > 0 {
		usage = float64(sizeBytes) / float64(maxBytes) * 100
	}
	c.JSON(http.StatusOK, gin.H{
		"items":     items,
		"size_mb":   fmt.Sprintf("%.1f", float64(sizeBytes)/1024/1024),
		"max_mb":    fmt.Sprintf("%.1f", float64(maxBytes)/1024/1024),
		"usage_pct": fmt.Sprintf("%.1f%%", usage),
	})
}
