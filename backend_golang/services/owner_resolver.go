package services

import (
	"aureader/backend/repositories"
)

// OwnerResolver menjawab satu pertanyaan kecil untuk para produser notifikasi:
// "siapa penerima notifikasi untuk objek ini?" Rantai lookup-nya
// episode → series → author dan comment → user; tidak ada yang mencapainya
// dari SocialService saat ini, jadi controller tidak punya jalan lain untuk
// mengetahui pemilik konten tanpa helper ini.
//
// Sengaja tanpa caching: resolver ini hanya dipanggil di jalur best-effort
// (fire-and-forget) setelah aksi user berhasil, bukan di hot path baca.
type OwnerResolver interface {
	// EpisodeOwner menelusuri episode → seri induk dan mengembalikan author
	// seri tersebut beserta id seri dan judul episode untuk body notifikasi.
	EpisodeOwner(episodeID uint64) (authorID uint64, seriesID uint64, episodeTitle string, err error)
	// SeriesOwner mengembalikan author dan judul sebuah seri.
	SeriesOwner(seriesID uint64) (authorID uint64, title string, err error)
	// CommentOwner mengembalikan pembuat komentar dan episode tempat komentar
	// itu berada (untuk like/balasan, penerimanya pemilik komentar, bukan
	// penulis episode).
	CommentOwner(commentID uint64) (authorID uint64, episodeID uint64, err error)
}

// ownerResolver merangkai ketiga repository gorm yang sudah ada; dia hanya
// membaca, tidak pernah menulis.
type ownerResolver struct {
	episodeRepo repositories.EpisodeRepository
	seriesRepo  repositories.SeriesRepository
	socialRepo  repositories.SocialRepository
}

func NewOwnerResolver(
	episodeRepo repositories.EpisodeRepository,
	seriesRepo repositories.SeriesRepository,
	socialRepo repositories.SocialRepository,
) OwnerResolver {
	return &ownerResolver{episodeRepo: episodeRepo, seriesRepo: seriesRepo, socialRepo: socialRepo}
}

func (r *ownerResolver) EpisodeOwner(episodeID uint64) (uint64, uint64, string, error) {
	ep, err := r.episodeRepo.FindByID(episodeID)
	if err != nil {
		return 0, 0, "", err
	}
	series, err := r.seriesRepo.FindByID(ep.SeriesID)
	if err != nil {
		return 0, 0, "", err
	}
	return series.AuthorID, series.ID, ep.Title, nil
}

func (r *ownerResolver) SeriesOwner(seriesID uint64) (uint64, string, error) {
	series, err := r.seriesRepo.FindByID(seriesID)
	if err != nil {
		return 0, "", err
	}
	return series.AuthorID, series.Title, nil
}

func (r *ownerResolver) CommentOwner(commentID uint64) (uint64, uint64, error) {
	comment, err := r.socialRepo.FindCommentByID(commentID)
	if err != nil || comment == nil {
		return 0, 0, err
	}
	return comment.UserID, comment.EpisodeID, nil
}
