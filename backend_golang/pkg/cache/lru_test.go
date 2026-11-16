package cache

import (
	"fmt"
	"sync"
	"testing"
)

func TestLRUCacheGuardsZeroMaxBytesAndNil(t *testing.T) {
	c := NewLRUCache(0)
	c.Put("k1", &CachedImage{Data: []byte("abc"), ContentType: "image/png"})
	if got := c.Get("k1"); got != nil {
		t.Fatalf("expected nil when maxBytes <= 0, got %+v", got)
	}

	c2 := NewLRUCacheBytes(1024)
	c2.Put("nil", nil)
	if got := c2.Get("nil"); got != nil {
		t.Fatalf("expected nil image ignored, got %+v", got)
	}
	items, size, _ := c2.Stats()
	if items != 0 || size != 0 {
		t.Fatalf("expected empty stats, got items=%d size=%d", items, size)
	}
}

func TestLRUCacheEvictionRespectsCapacity(t *testing.T) {
	c := NewLRUCacheBytes(100)
	// Per-item cap is maxBytes/4 = 25 bytes.
	for i := 0; i < 6; i++ {
		c.Put(fmt.Sprintf("k%d", i), &CachedImage{
			Data:        make([]byte, 25),
			ContentType: "image/png",
		})
	}
	items, size, _ := c.Stats()
	if size > 100 || items > 4 {
		t.Fatalf("cache exceeded cap: items=%d size=%d", items, size)
	}
	if c.Get("k0") != nil || c.Get("k1") != nil {
		t.Fatalf("oldest keys k0/k1 should have been evicted")
	}
	if c.Get("k5") == nil {
		t.Fatalf("newest key k5 should still be present")
	}
}

func TestLRUCacheConcurrentReadWriteEvictRaceFree(t *testing.T) {
	c := NewLRUCacheBytes(128)
	var wg sync.WaitGroup
	for g := 0; g < 8; g++ {
		wg.Add(1)
		go func(id int) {
			defer wg.Done()
			for i := 0; i < 200; i++ {
				key := fmt.Sprintf("k-%d", (id*7+i)%16)
				c.Put(key, &CachedImage{Data: make([]byte, 20), ContentType: "image/webp"})
				_ = c.Get(key)
				_, _, _ = c.Stats()
			}
		}(g)
	}
	wg.Wait()
	_, size, maxB := c.Stats()
	if size > maxB {
		t.Fatalf("cache exceeded maxBytes after concurrency: %d > %d", size, maxB)
	}
}

func TestStringLRUConcurrentAndEviction(t *testing.T) {
	sc := NewStringLRU(60)
	sc.Put("a", "12345678901234567890") // 20B (<= 60/2? allow up to maxBytes)
	sc.Put("b", "12345678901234567890")
	sc.Put("c", "12345678901234567890")
	// Access "a" so "b" becomes LRU, then insert "d".
	if v, ok := sc.Get("a"); !ok || len(v) != 20 {
		t.Fatalf("expected hit for a, got ok=%v", ok)
	}
	sc.Put("d", "12345678901234567890")
	if _, ok := sc.Get("b"); ok {
		t.Fatalf("expected b to be evicted")
	}
	if _, ok := sc.Get("a"); !ok {
		t.Fatalf("expected recently touched a to stay cached")
	}
	sc.Delete("a")
	if _, ok := sc.Get("a"); ok {
		t.Fatalf("expected deleted a to be gone")
	}
}

