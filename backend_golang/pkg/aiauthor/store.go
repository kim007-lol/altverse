package aiauthor

import (
	"context"
	"crypto/aes"
	"crypto/cipher"
	"crypto/rand"
	"crypto/sha256"
	"errors"
	"fmt"
	"io"
	"path"
	"strings"
	"time"

	"aureader/backend/pkg/r2"
	"github.com/google/uuid"
)

const MaxPrivateBytes = 8 << 20

var ErrPrivateObject = errors.New("Catatan AI privat belum dapat dibaca. Muat ulang dan coba lagi.")

type Scope struct{ AuthorID, SeriesID, EpisodeID uint64 }

func (s Scope) Prefix() string {
	return fmt.Sprintf("ai-private/u%d/s%d/e%d/", s.AuthorID, s.SeriesID, s.EpisodeID)
}

type BlobStore interface {
	Put(context.Context, string, []byte, string) error
	Open(context.Context, string, int64, int64) (*r2.Stream, error)
	Head(context.Context, string) (r2.HeadResult, error)
	Delete(context.Context, string) error
}
type PrivateStore struct {
	blobs BlobStore
	box   cipher.AEAD
}

func NewPrivateStore(blobs BlobStore, secret string) (*PrivateStore, error) {
	if blobs == nil || len(secret) < 16 {
		return nil, ErrUnavailable
	}
	key := sha256.Sum256([]byte("altverse-ai-private-v1\x00" + secret))
	block, err := aes.NewCipher(key[:])
	if err != nil {
		return nil, ErrPrivateObject
	}
	box, err := cipher.NewGCM(block)
	if err != nil {
		return nil, ErrPrivateObject
	}
	return &PrivateStore{blobs: blobs, box: box}, nil
}
func validPrivateScope(s Scope) bool { return s.AuthorID > 0 && s.SeriesID > 0 }
func validPrivateRef(s Scope, key string) bool {
	return validPrivateScope(s) && strings.HasPrefix(key, s.Prefix()) && strings.HasSuffix(key, ".bin") && !strings.ContainsAny(key, "%\\?#:\x00\r\n") && !strings.Contains(key, "..") && path.Clean(key) == key && len(key) < 256
}
func (s *PrivateStore) Put(ctx context.Context, scope Scope, plain []byte) (string, error) {
	return s.PutTracked(ctx, scope, plain, nil)
}

// PutTracked registers the immutable key before upload, allowing a durable GC
// registry to discover an object even if the process exits during its write.
func (s *PrivateStore) PutTracked(ctx context.Context, scope Scope, plain []byte, register func(string) error) (string, error) {
	if s == nil || !validPrivateScope(scope) || len(plain) == 0 || len(plain) > MaxPrivateBytes {
		return "", ErrPrivateObject
	}
	key := scope.Prefix() + time.Now().UTC().Format("20060102") + "/" + uuid.NewString() + ".bin"
	nonce := make([]byte, s.box.NonceSize())
	if _, err := rand.Read(nonce); err != nil {
		return "", ErrPrivateObject
	}
	encrypted := append([]byte("AVA1"), nonce...)
	encrypted = s.box.Seal(encrypted, nonce, plain, []byte(key))
	if register != nil {
		if err := register(key); err != nil {
			return key, err
		}
	}
	if err := s.blobs.Put(ctx, key, encrypted, "application/octet-stream"); err != nil {
		s.cleanup(key)
		return key, ErrPrivateObject
	}
	head, err := s.blobs.Head(ctx, key)
	if err != nil || head.Size != int64(len(encrypted)) {
		s.cleanup(key)
		return key, ErrPrivateObject
	}
	return key, nil
}
func (s *PrivateStore) Get(ctx context.Context, scope Scope, key string) ([]byte, error) {
	if s == nil || !validPrivateRef(scope, key) {
		return nil, ErrPrivateObject
	}
	object, err := s.blobs.Open(ctx, key, 0, 0)
	if err != nil {
		return nil, ErrPrivateObject
	}
	if object == nil || object.Body == nil {
		return nil, ErrPrivateObject
	}
	defer object.Body.Close()
	if object.Size > MaxPrivateBytes+128 {
		return nil, ErrPrivateObject
	}
	data, err := io.ReadAll(io.LimitReader(object.Body, MaxPrivateBytes+129))
	size := 4 + s.box.NonceSize()
	if err != nil || len(data) > MaxPrivateBytes+128 || len(data) < size+s.box.Overhead() || string(data[:4]) != "AVA1" {
		return nil, ErrPrivateObject
	}
	plain, err := s.box.Open(nil, data[4:size], data[size:], []byte(key))
	if err != nil {
		return nil, ErrPrivateObject
	}
	return plain, nil
}
func (s *PrivateStore) Delete(ctx context.Context, scope Scope, key string) error {
	if s == nil || !validPrivateRef(scope, key) {
		return ErrPrivateObject
	}
	return s.blobs.Delete(ctx, key)
}
func (s *PrivateStore) cleanup(key string) {
	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
	defer cancel()
	_ = s.blobs.Delete(ctx, key)
}
