package services

import (
	"log"
	"runtime/debug"
	"sync"
	"sync/atomic"
)

// Antrean gamifikasi.
//
// Record() dipanggil di jalur respons (login, baca episode, like, komentar,
// follow, bookmark, tip). Dulu seluruh efek gamifikasi dijalankan inline: satu
// like episode berarti belasan query dan menunda respons ke reader, padahal
// tidak ada satu pun angka itu yang dibutuhkan klien untuk menampilkan "like
// berhasil". Sekarang aksi cukup masuk antrean dan worker yang menuntaskannya.
//
// Pembagian shard memakai userID % N. Satu user selalu jatuh ke worker yang
// sama, jadi read-modify-write progres misi/XP miliknya tidak pernah balapan
// dengan dirinya sendiri. Dua user berbeda boleh berbagi worker; itu hanya
// memangkas paralelisme, tidak mengubah kebenaran.
const (
	activityShardCount  = 8
	activityShardBuffer = 256
)

type activityKind int

const (
	activityKindRecord activityKind = iota
	activityKindRefreshBadges
	activityKindSupport
)

func (k activityKind) String() string {
	switch k {
	case activityKindRecord:
		return "record"
	case activityKindRefreshBadges:
		return "refresh_badges"
	case activityKindSupport:
		return "support"
	}
	return "unknown"
}

// activityJob adalah satu pekerjaan gamifikasi yang sudah diantriakan.
type activityJob struct {
	kind     activityKind
	userID   uint64 // subjek utama (reader / user yang dapat XP)
	secondID uint64 // dipakai support: authorID
	activity string
	coins    int // support: coinsSpent
	coins2   int // support: authorCoins
}

type activityQueue struct {
	handler func(activityJob)

	shards []chan activityJob
	wg     sync.WaitGroup

	// mu menutup celah antara submit dan close: tanpa lock, submit bisa
	// mengirim ke channel yang baru saja ditutup dan membuat panic.
	mu      sync.RWMutex
	closed  bool
	dropped atomic.Int64
	ran     atomic.Int64
}

func newActivityQueue(handler func(activityJob)) *activityQueue {
	q := &activityQueue{handler: handler, shards: make([]chan activityJob, activityShardCount)}
	for i := range q.shards {
		q.shards[i] = make(chan activityJob, activityShardBuffer)
		q.wg.Add(1)
		go q.drain(q.shards[i])
	}
	return q
}

// submit tidak pernah memblokir. Bila shard penuh, pekerjaan dibuang dan
// dicatat: konsekuensinya satu aksi tidak menaikkan progres/badge, bukan
// request reader yang menggantung.
func (q *activityQueue) submit(job activityJob) {
	q.mu.RLock()
	defer q.mu.RUnlock()
	if q.closed {
		return
	}
	ch := q.shards[job.userID%activityShardCount]
	select {
	case ch <- job:
	default:
		n := q.dropped.Add(1)
		// Log pertama + tiap 100 buang supaya penuh tidak menjadi banjir log.
		if n == 1 || n%100 == 0 {
			log.Printf("[ACTIVITY-Q] antrean penuh: %d pekerjaan gamifikasi dibuang (user %d, jenis %s)",
				n, job.userID, job.kind)
		}
	}
}

func (q *activityQueue) drain(ch chan activityJob) {
	defer q.wg.Done()
	for job := range ch {
		q.run(job)
	}
}

// run memulihkan panic per pekerjaan. Worker yang mati karena satu badge
// rusak akan berhenti memproses seluruh user di shard itu; dengan recover di
// sini hanya pekerjaan itu yang gugur.
func (q *activityQueue) run(job activityJob) {
	defer func() {
		if r := recover(); r != nil {
			log.Printf("[ACTIVITY-Q] panic pada pekerjaan %s user %d: %v\n%s",
				job.kind, job.userID, r, debug.Stack())
		}
	}()
	q.handler(job)
	q.ran.Add(1)
}

// close berhenti menerima pekerjaan baru, membiarkan yang sudah masuk selesai,
// lalu menunggu seluruh worker keluar. Dipakai saat proses dimatikan supaya
// XP/badge dari permintaan terakhir tidak hilang.
func (q *activityQueue) close() {
	q.mu.Lock()
	if !q.closed {
		q.closed = true
		for _, ch := range q.shards {
			close(ch)
		}
	}
	q.mu.Unlock()
	q.wg.Wait()
}

// stats memberi gambaran operasional: seberapa banyak yang sudah dikerjakan,
// seberapa banyak yang dibuang, dan seberapa penuh antrean sekarang.
func (q *activityQueue) stats() (ran int64, dropped int64, pending int) {
	for _, ch := range q.shards {
		pending += len(ch)
	}
	return q.ran.Load(), q.dropped.Load(), pending
}
