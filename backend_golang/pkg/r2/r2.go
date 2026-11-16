// Package r2 membungkus klien Cloudflare R2 (S3-compatible). Semua penulisan
// objek lewat StoreProcessed, sehingga tidak ada file yang masuk ke bucket tanpa
// lebih dulu dilewatkan pkg/media: sniff tipe asli, batas ukuran dari admin,
// kompresi gambar, dan transcode audio.
package r2

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"strings"
	"time"

	"aureader/backend/pkg/media"

	"github.com/aws/aws-sdk-go-v2/aws"
	awsconfig "github.com/aws/aws-sdk-go-v2/config"
	"github.com/aws/aws-sdk-go-v2/credentials"
	"github.com/aws/aws-sdk-go-v2/service/s3"
	"github.com/aws/aws-sdk-go-v2/service/s3/types"
	"github.com/aws/smithy-go"
	"github.com/google/uuid"
)

type Config struct {
	Endpoint  string
	AccessKey string
	SecretKey string
	Region    string
	Bucket    string
	PublicURL string
}

// Enabled true bila kredensial minimum terisi.
func (c Config) Enabled() bool {
	return c.Endpoint != "" && c.AccessKey != "" && c.SecretKey != "" && c.Bucket != ""
}

type Client struct {
	s3        *s3.Client
	presign   *s3.PresignClient
	bucket    string
	publicURL string
}

func New(cfg Config) (*Client, error) {
	region := cfg.Region
	if region == "" {
		region = "auto"
	}

	resolver := aws.EndpointResolverWithOptionsFunc(
		func(service, r string, options ...interface{}) (aws.Endpoint, error) {
			return aws.Endpoint{URL: cfg.Endpoint}, nil
		},
	)
	awsCfg, err := awsconfig.LoadDefaultConfig(context.Background(),
		awsconfig.WithEndpointResolverWithOptions(resolver),
		awsconfig.WithCredentialsProvider(
			credentials.NewStaticCredentialsProvider(cfg.AccessKey, cfg.SecretKey, ""),
		),
		awsconfig.WithRegion(region),
	)
	if err != nil {
		return nil, err
	}

	client := s3.NewFromConfig(awsCfg, func(o *s3.Options) { o.UsePathStyle = true })
	return &Client{
		s3:        client,
		presign:   s3.NewPresignClient(client),
		bucket:    cfg.Bucket,
		publicURL: strings.TrimSuffix(cfg.PublicURL, "/"),
	}, nil
}

// PresignPut membuat URL PUT berumur pendek. Alur unggah langsung dari klien
// sudah dipensiunkan: file yang lewat presign tidak pernah dikompresi server,
// jadi tak ada endpoint produksi yang memanggilnya lagi. Method ini dibiarkan
// untuk tooling/migrasi manual.
func (c *Client) PresignPut(ctx context.Context, key, contentType string, expires time.Duration) (string, error) {
	out, err := c.presign.PresignPutObject(ctx, &s3.PutObjectInput{
		Bucket:      aws.String(c.bucket),
		Key:         aws.String(key),
		ContentType: aws.String(contentType),
	}, s3.WithPresignExpires(expires))
	if err != nil {
		return "", err
	}
	return out.URL, nil
}

// Stream adalah handle baca objek tanpa tipe SDK, supaya controller yang
// menyajikan file tidak perlu mengimpor aws-sdk.
type Stream struct {
	Body        io.ReadCloser
	ContentType string
	Size        int64
}

// Open membaca objek utuh (length <= 0) atau satu rentang byte [start,
// start+length). Dipakai image proxy: halaman kecil dibaca penuh lalu di-cache,
// musik dan objek besar di-stream per rentang supaya seek tidak mengharuskan
// klien mengunduh seluruh file.
func (c *Client) Open(ctx context.Context, key string, start, length int64) (*Stream, error) {
	in := &s3.GetObjectInput{
		Bucket: aws.String(c.bucket),
		Key:    aws.String(key),
	}
	switch {
	case length > 0 && start > 0:
		in.Range = aws.String(fmt.Sprintf("bytes=%d-%d", start, start+length-1))
	case length > 0:
		in.Range = aws.String(fmt.Sprintf("bytes=0-%d", length-1))
	case start > 0:
		in.Range = aws.String(fmt.Sprintf("bytes=%d-", start))
	}
	out, err := c.s3.GetObject(ctx, in)
	if err != nil {
		return nil, err
	}
	st := &Stream{Body: out.Body}
	if out.ContentType != nil {
		st.ContentType = *out.ContentType
	}
	if out.ContentLength != nil {
		st.Size = *out.ContentLength
	}
	return st, nil
}

// Put mengunggah body yang sudah siap disimpan. Hampir semua alur harus lewat
// StoreProcessed lebih dulu; Put diekspos untuk penulisan objek internal.
func (c *Client) Put(ctx context.Context, key string, body []byte, contentType string) error {
	_, err := c.s3.PutObject(ctx, &s3.PutObjectInput{
		Bucket:      aws.String(c.bucket),
		Key:         aws.String(key),
		Body:        bytes.NewReader(body),
		ContentType: aws.String(contentType),
	})
	return err
}

// StoreProcessed adalah satu-satunya jalur upload yang boleh dipakai controller:
// sniff byte asli, terapkan policy media (downscale / re-encode / transcode),
// tulis dengan key unik, lalu verifikasi objek yang benar-benar tersimpan.
//
// want membatasi jenis file yang diterima endpoint (mis. cover hanya gambar);
// penolakan terjadi sebelum menulis, jadi tidak ada objek nyasar di bucket.
//
// Key yang dikembalikan relatif terhadap bucket (aman disimpan di kolom *_url)
// dan url adalah bentuk publiknya.
func (c *Client) StoreProcessed(ctx context.Context, prefix, filename, declared string, data []byte, p media.Policy, want ...media.Kind) (url string, key string, rep media.Report, err error) {
	processed, mime, rep, err := media.Process(ctx, filename, declared, data, p)
	if err != nil {
		return "", "", rep, err
	}
	if len(want) > 0 && !kindAllowed(rep.Kind, want) {
		return "", "", rep, media.ErrUnsupported
	}
	key = c.NewKey(prefix, filename, mime)
	if err := c.Put(ctx, key, processed, mime); err != nil {
		return "", "", rep, err
	}
	// Verifikasi: objek harus benar-benar ada dengan ukuran seperti yang kita
	// klaim. Tanpa ini metadata halaman bisa menunjuk ke key yang gagal tulis dan
	// pembaca mendapat 404 di tengah episode.
	head, headErr := c.Head(ctx, key)
	if headErr != nil {
		_ = c.Delete(ctx, key)
		return "", "", rep, fmt.Errorf("verifikasi objek gagal: %w", headErr)
	}
	if head.Size != int64(len(processed)) {
		_ = c.Delete(ctx, key)
		return "", "", rep, fmt.Errorf("objek tersimpan tidak cocok (%d != %d byte)", head.Size, len(processed))
	}
	rep.StoredByte = head.Size
	return c.PublicURL(key), key, rep, nil
}

// MediaRecord mirrors sys_media_objects without introducing a package cycle.
type MediaRecord struct {
	R2Key    string
	SHA256   string
	MIME     string
	ByteSize int64
	Width    int
	Height   int
	RefCount int
	Status   string
}

// MediaDedupRegistry looks up and reference-counts uploaded media by SHA-256.
type MediaDedupRegistry interface {
	FindActiveBySHA256(ctx context.Context, sha256Hex string) (*MediaRecord, error)
	RegisterOrIncrement(ctx context.Context, rec MediaRecord) (*MediaRecord, error)
}

// StoreProcessedDedup processes uploaded media, checks reg by SHA-256 to reuse
// existing active R2 objects, and verifies freshly written bytes before recording
// a new ref. Passing reg == nil safely falls back to StoreProcessed.
func (c *Client) StoreProcessedDedup(
	ctx context.Context,
	prefix, filename, declared string,
	data []byte,
	p media.Policy,
	reg MediaDedupRegistry,
	want ...media.Kind,
) (url string, key string, rep media.Report, deduplicated bool, err error) {
	if reg == nil {
		url, key, rep, err = c.StoreProcessed(ctx, prefix, filename, declared, data, p, want...)
		return url, key, rep, false, err
	}

	processed, mime, rep, err := media.Process(ctx, filename, declared, data, p)
	if err != nil {
		return "", "", rep, false, err
	}
	if len(want) > 0 && !kindAllowed(rep.Kind, want) {
		return "", "", rep, false, media.ErrUnsupported
	}

	sum := sha256.Sum256(processed)
	shaHex := hex.EncodeToString(sum[:])

	if existing, lookupErr := reg.FindActiveBySHA256(ctx, shaHex); lookupErr == nil && existing != nil && existing.R2Key != "" {
		if _, headErr := c.Head(ctx, existing.R2Key); headErr == nil {
			inc, incErr := reg.RegisterOrIncrement(ctx, *existing)
			if incErr == nil && inc != nil {
				rep.StoredByte = existing.ByteSize
				return c.PublicURL(inc.R2Key), inc.R2Key, rep, true, nil
			}
		}
	}

	key = c.NewKey(prefix, filename, mime)
	if err := c.Put(ctx, key, processed, mime); err != nil {
		return "", "", rep, false, err
	}
	head, headErr := c.Head(ctx, key)
	if headErr != nil {
		_ = c.Delete(ctx, key)
		return "", "", rep, false, fmt.Errorf("verifikasi objek gagal: %w", headErr)
	}
	if head.Size != int64(len(processed)) {
		_ = c.Delete(ctx, key)
		return "", "", rep, false, fmt.Errorf("objek tersimpan tidak cocok (%d != %d byte)", head.Size, len(processed))
	}
	rep.StoredByte = head.Size

	saved, regErr := reg.RegisterOrIncrement(ctx, MediaRecord{
		R2Key:    key,
		SHA256:   shaHex,
		MIME:     mime,
		ByteSize: head.Size,
		Width:    rep.Width,
		Height:   rep.Height,
		RefCount: 1,
		Status:   "active",
	})
	if regErr != nil {
		_ = c.Delete(ctx, key)
		return "", "", rep, false, fmt.Errorf("registrasi metadata media gagal: %w", regErr)
	}
	if saved != nil && saved.R2Key != "" && saved.R2Key != key {
		// Concurrent request won the race for the exact same SHA-256: delete our duplicate upload.
		_ = c.Delete(ctx, key)
		rep.StoredByte = saved.ByteSize
		return c.PublicURL(saved.R2Key), saved.R2Key, rep, true, nil
	}
	return c.PublicURL(key), key, rep, false, nil
}

// NewKey menyusun key objek yang unik dan bebas tabrakan. Nama file dari klien
// disanitasi: tanpa itu "../../evil.html" atau nama berisi "?" bisa keluar dari
// prefix bucket dan mendarat di path lain.
func (c *Client) NewKey(prefix, filename, mime string) string {
	safe := SafeFilename(filename)
	stem := keySafe(strings.TrimSuffix(safe, extOf(safe)))
	if len(stem) > 48 {
		stem = stem[:48]
	}
	id := uuid.NewString()
	name := id
	if stem != "" {
		name = id[:18] + "-" + stem
	}
	return prefix + "/" + name + media.ExtensionFor(mime)
}

// keySafe menyimpan huruf, angka, dan underscore saja, sehingga nama file tidak
// pernah bisa menyuntik pemisah path atau query string ke dalam key.
func keySafe(s string) string {
	var b strings.Builder
	for _, r := range strings.ToLower(s) {
		switch {
		case r >= 'a' && r <= 'z', r >= '0' && r <= '9':
			b.WriteRune(r)
		case r == ' ', r == '-', r == '_':
			b.WriteRune('_')
		}
	}
	return b.String()
}

func kindAllowed(k media.Kind, want []media.Kind) bool {
	for _, w := range want {
		if w == k {
			return true
		}
	}
	return false
}

func extOf(name string) string {
	if i := strings.LastIndexByte(name, '.'); i > 0 {
		return name[i:]
	}
	return ""
}

// Delete menghapus objek. Dipanggil saat halaman/aset dihapus author dan saat
// verifikasi pasca-upload gagal.
func (c *Client) Delete(ctx context.Context, key string) error {
	_, err := c.s3.DeleteObject(ctx, &s3.DeleteObjectInput{
		Bucket: aws.String(c.bucket),
		Key:    aws.String(key),
	})
	return err
}

// HeadResult membawa metadata objek di R2. Jalur upload memakainya untuk
// verifikasi, image proxy untuk header ETag / Last-Modified / Content-Length.
type HeadResult struct {
	Size         int64
	ContentType  string
	ETag         string
	LastModified time.Time
}

// Head membaca metadata objek tanpa mengunduh body-nya.
func (c *Client) Head(ctx context.Context, key string) (HeadResult, error) {
	out, err := c.s3.HeadObject(ctx, &s3.HeadObjectInput{
		Bucket: aws.String(c.bucket),
		Key:    aws.String(key),
	})
	if err != nil {
		return HeadResult{}, err
	}
	res := HeadResult{}
	if out.ContentLength != nil {
		res.Size = *out.ContentLength
	}
	if out.ContentType != nil {
		res.ContentType = *out.ContentType
	}
	if out.ETag != nil {
		res.ETag = strings.Trim(*out.ETag, "\"")
	}
	if out.LastModified != nil {
		res.LastModified = *out.LastModified
	}
	return res, nil
}

// IsObjectMissing benar bila error berarti "objek tidak ada", bukan kegagalan
// jaringan atau kredensial. Proxy memetakannya ke 404 (bukan 500) supaya klien
// tidak menganggapnya error sementara dan mencoba ulang halaman yang hilang.
func IsObjectMissing(err error) bool {
	if err == nil {
		return false
	}
	var notFound *types.NotFound
	if errors.As(err, &notFound) {
		return true
	}
	var apiErr smithy.APIError
	if errors.As(err, &apiErr) {
		switch apiErr.ErrorCode() {
		case "NoSuchKey", "NotFound", "404":
			return true
		}
	}
	// Endpoint S3-compatible kadang membungkus 404 menjadi error generik; cek
	// pesannya sebagai jaring pengaman terakhir.
	msg := err.Error()
	return strings.Contains(msg, "NoSuchKey") || strings.Contains(msg, "404")
}

// ListObjects mendaftar key objek dengan prefix tertentu di bucket.
func (c *Client) ListObjects(ctx context.Context, prefix string) ([]string, error) {
	var keys []string
	paginator := s3.NewListObjectsV2Paginator(c.s3, &s3.ListObjectsV2Input{
		Bucket: aws.String(c.bucket),
		Prefix: aws.String(prefix),
	})
	for paginator.HasMorePages() {
		page, err := paginator.NextPage(ctx)
		if err != nil {
			return keys, err
		}
		for _, obj := range page.Contents {
			if obj.Key != nil {
				keys = append(keys, *obj.Key)
			}
		}
	}
	return keys, nil
}

// PublicURL menyusun URL publik objek; jatuh ke key mentah bila PublicURL kosong.
func (c *Client) PublicURL(key string) string {
	if c.publicURL == "" {
		return key
	}
	return c.publicURL + "/" + key
}

// SafeFilename membuang komponen path supaya klien tidak bisa menulis ke luar
// prefix bucket lewat nama file.
func SafeFilename(name string) string {
	base := name
	if i := strings.LastIndexAny(base, `/\`); i >= 0 {
		base = base[i+1:]
	}
	base = strings.ReplaceAll(base, " ", "_")
	if base == "." || base == "/" || base == "" {
		return "upload"
	}
	return base
}
