package classic

import (
	"archive/zip"
	"fmt"
	"io"
	"path"
	"strings"
)

// ZipSlide describes one already-rendered carousel slide to stream into a ZIP archive.
type ZipSlide struct {
	Position int
	Ext      string
	Open     func() (io.ReadCloser, error)
}

// WriteEpisodeZipStream streams rendered slides sequentially into w with zip.Store
// so zero intermediate temporary files or R2 writes are created.
func WriteEpisodeZipStream(w io.Writer, slides []ZipSlide) error {
	zw := zip.NewWriter(w)
	for i, slide := range slides {
		pos := slide.Position
		if pos <= 0 {
			pos = i + 1
		}
		ext := normalizeSlideExt(slide.Ext)
		entryName := fmt.Sprintf("%02d%s", pos, ext)

		hdr := &zip.FileHeader{
			Name:   entryName,
			Method: zip.Store,
		}
		entryWriter, err := zw.CreateHeader(hdr)
		if err != nil {
			_ = zw.Close()
			return err
		}
		rc, err := slide.Open()
		if err != nil {
			_ = zw.Close()
			return err
		}
		_, copyErr := io.Copy(entryWriter, rc)
		closeErr := rc.Close()
		if copyErr != nil {
			_ = zw.Close()
			return copyErr
		}
		if closeErr != nil {
			_ = zw.Close()
			return closeErr
		}
	}
	return zw.Close()
}

func normalizeSlideExt(ext string) string {
	clean := strings.ToLower(strings.TrimSpace(path.Ext("x" + ext)))
	switch clean {
	case ".webp", ".png", ".jpg", ".jpeg":
		if clean == ".jpeg" {
			return ".jpg"
		}
		return clean
	default:
		return ".webp"
	}
}

