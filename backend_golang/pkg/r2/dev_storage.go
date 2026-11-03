package r2

import (
	"bytes"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"
)

// DevStorage menyediakan server S3 lokal untuk lingkungan development/testing
// ketika kredensial Cloudflare R2 belum diisi di .env.
// Hal ini menjamin bahwa seluruh alur author (upload cover, upload media,
// tambah halaman episode) dan reader (membaca halaman komik) dapat berjalan
// 100% lancar secara end-to-end tanpa memerlukan cloud storage nyata.
type DevStorage struct {
	mu      sync.RWMutex
	dir     string
	objects map[string][]byte
	types   map[string]string
	server  *httptest.Server
}

// StartDevStorage menyalakan dev storage berbasis disk + memori.
func StartDevStorage(storageDir, publicURL string) (*Client, func(), error) {
	if storageDir != "" {
		if err := os.MkdirAll(storageDir, 0755); err != nil {
			return nil, nil, fmt.Errorf("gagal membuat direktori storage lokal: %w", err)
		}
	}

	dev := &DevStorage{
		dir:     storageDir,
		objects: make(map[string][]byte),
		types:   make(map[string]string),
	}
	dev.server = httptest.NewServer(dev.handler())

	client, err := New(Config{
		Endpoint:  dev.server.URL,
		AccessKey: "dev-access-key",
		SecretKey: "dev-secret-key",
		Region:    "auto",
		Bucket:    "aureader",
		PublicURL: publicURL,
	})
	if err != nil {
		dev.server.Close()
		return nil, nil, fmt.Errorf("gagal inisialisasi r2 client ke dev storage: %w", err)
	}

	cleanup := func() {
		dev.server.Close()
	}

	return client, cleanup, nil
}

func (d *DevStorage) handler() http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		// S3 path-style URL format: /<bucket>/<key...>
		path := strings.TrimPrefix(r.URL.Path, "/")
		parts := strings.SplitN(path, "/", 2)
		if len(parts) < 2 {
			w.WriteHeader(http.StatusBadRequest)
			return
		}
		key := parts[1]

		d.mu.Lock()
		defer d.mu.Unlock()

		switch r.Method {
		case http.MethodPut:
			body, err := io.ReadAll(r.Body)
			if err != nil {
				w.WriteHeader(http.StatusInternalServerError)
				return
			}
			d.objects[key] = body
			ct := r.Header.Get("Content-Type")
			if ct == "" {
				ct = "application/octet-stream"
			}
			d.types[key] = ct

			if d.dir != "" {
				targetPath := filepath.Join(d.dir, filepath.FromSlash(key))
				_ = os.MkdirAll(filepath.Dir(targetPath), 0755)
				_ = os.WriteFile(targetPath, body, 0644)
			}

			w.Header().Set("ETag", "\"dev-etag\"")
			w.WriteHeader(http.StatusOK)

		case http.MethodHead:
			data, ct, ok := d.getObject(key)
			if !ok {
				w.WriteHeader(http.StatusNotFound)
				return
			}
			w.Header().Set("Content-Length", fmt.Sprintf("%d", len(data)))
			w.Header().Set("Content-Type", ct)
			w.Header().Set("ETag", "\"dev-etag\"")
			w.WriteHeader(http.StatusOK)

		case http.MethodGet:
			data, ct, ok := d.getObject(key)
			if !ok {
				w.WriteHeader(http.StatusNotFound)
				return
			}
			w.Header().Set("Content-Type", ct)
			w.Header().Set("ETag", "\"dev-etag\"")
			http.ServeContent(w, r, key, time.Time{}, bytes.NewReader(data))

		case http.MethodDelete:
			delete(d.objects, key)
			delete(d.types, key)
			if d.dir != "" {
				targetPath := filepath.Join(d.dir, filepath.FromSlash(key))
				_ = os.Remove(targetPath)
			}
			w.WriteHeader(http.StatusNoContent)

		default:
			w.WriteHeader(http.StatusMethodNotAllowed)
		}
	})
}

func (d *DevStorage) getObject(key string) ([]byte, string, bool) {
	if data, ok := d.objects[key]; ok {
		return data, d.types[key], true
	}
	if d.dir != "" {
		targetPath := filepath.Join(d.dir, filepath.FromSlash(key))
		if data, err := os.ReadFile(targetPath); err == nil {
			ct := "application/octet-stream"
			ext := strings.ToLower(filepath.Ext(key))
			switch ext {
			case ".jpg", ".jpeg":
				ct = "image/jpeg"
			case ".png":
				ct = "image/png"
			case ".webp":
				ct = "image/webp"
			case ".gif":
				ct = "image/gif"
			case ".mp3":
				ct = "audio/mpeg"
			}
			d.objects[key] = data
			d.types[key] = ct
			return data, ct, true
		}
	}
	return nil, "", false
}

