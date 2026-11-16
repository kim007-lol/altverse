package helper

import (
	"testing"
	"time"
)

// TestSafeGoRecoversPanic membuktikan panic di goroutine latar tidak
// menjatuhkan proses. Kalau recover tidak bekerja, binary tes mati di tengah
// jalan dan "survived" tidak pernah tertutup.
func TestSafeGoRecoversPanic(t *testing.T) {
	SafeGo("panicking-task", func() {
		panic("boom dari test")
	})

	survived := make(chan struct{})
	// Jeda kecil agar goroutine pertama sempat memanic lebih dulu.
	time.Sleep(20 * time.Millisecond)
	SafeGo("task-after-panic", func() { close(survived) })

	select {
	case <-survived:
	case <-time.After(2 * time.Second):
		t.Fatal("goroutine setelah panic tidak berjalan - recover tidak bekerja")
	}
}

func TestSafeGoRunsTaskToCompletion(t *testing.T) {
	done := make(chan int, 1)
	SafeGo("counting-task", func() { done <- 42 })

	select {
	case got := <-done:
		if got != 42 {
			t.Fatalf("hasil = %d, ingin 42", got)
		}
	case <-time.After(2 * time.Second):
		t.Fatal("task tidak selesai")
	}
}
