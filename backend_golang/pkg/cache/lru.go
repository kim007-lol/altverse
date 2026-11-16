package cache

import (
	"container/list"
	"sync"
)

// CachedImage stores a fetched image's bytes and metadata.
type CachedImage struct {
	Data        []byte
	ContentType string
}

type byteEntry[T any] struct {
	key   string
	value T
	size  int
}

// byteLRU is a thread-safe, byte-bounded generic LRU cache.
type byteLRU[T any] struct {
	mu           sync.Mutex
	maxBytes     int
	curBytes     int
	maxItemRatio int // divisor of maxBytes; 4 = 25%, 2 = 50%
	ll           *list.List
	items        map[string]*list.Element
}

func newByteLRU[T any](maxBytes, maxItemRatio int) *byteLRU[T] {
	if maxBytes < 0 {
		maxBytes = 0
	}
	if maxItemRatio <= 0 {
		maxItemRatio = 4
	}
	return &byteLRU[T]{
		maxBytes:     maxBytes,
		maxItemRatio: maxItemRatio,
		ll:           list.New(),
		items:        make(map[string]*list.Element),
	}
}

func (c *byteLRU[T]) Get(key string) (T, bool) {
	c.mu.Lock()
	defer c.mu.Unlock()

	var zero T
	elem, ok := c.items[key]
	if !ok {
		return zero, false
	}
	c.ll.MoveToFront(elem)
	return elem.Value.(*byteEntry[T]).value, true
}

func (c *byteLRU[T]) Put(key string, val T, size int) {
	if c.maxBytes <= 0 || size < 0 {
		return
	}
	if maxItem := c.maxBytes / c.maxItemRatio; maxItem <= 0 || size > maxItem {
		return
	}
	c.mu.Lock()
	defer c.mu.Unlock()

	if elem, ok := c.items[key]; ok {
		c.ll.MoveToFront(elem)
		old := elem.Value.(*byteEntry[T])
		c.curBytes -= old.size
		old.value = val
		old.size = size
		c.curBytes += size
		c.evictLocked()
		return
	}
	e := &byteEntry[T]{key: key, value: val, size: size}
	elem := c.ll.PushFront(e)
	c.items[key] = elem
	c.curBytes += size
	c.evictLocked()
}

func (c *byteLRU[T]) Delete(key string) {
	c.mu.Lock()
	defer c.mu.Unlock()
	if elem, ok := c.items[key]; ok {
		e := elem.Value.(*byteEntry[T])
		c.ll.Remove(elem)
		delete(c.items, key)
		c.curBytes -= e.size
	}
}

func (c *byteLRU[T]) evictLocked() {
	for c.curBytes > c.maxBytes && c.ll.Len() > 0 {
		oldest := c.ll.Back()
		if oldest == nil {
			break
		}
		e := oldest.Value.(*byteEntry[T])
		c.ll.Remove(oldest)
		delete(c.items, e.key)
		c.curBytes -= e.size
	}
}

func (c *byteLRU[T]) Stats() (items int, sizeBytes int, maxBytes int) {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.ll.Len(), c.curBytes, c.maxBytes
}

// LRUCache is a thread-safe, size-bounded LRU cache for image data.
type LRUCache struct {
	core *byteLRU[*CachedImage]
}

func NewLRUCache(maxSizeMB int) *LRUCache {
	if maxSizeMB <= 0 {
		return NewLRUCacheBytes(0)
	}
	return NewLRUCacheBytes(maxSizeMB * 1024 * 1024)
}

func NewLRUCacheBytes(maxBytes int) *LRUCache {
	return &LRUCache{core: newByteLRU[*CachedImage](maxBytes, 4)}
}

func (c *LRUCache) Get(key string) *CachedImage {
	if c == nil || c.core == nil {
		return nil
	}
	v, ok := c.core.Get(key)
	if !ok {
		return nil
	}
	return v
}

func (c *LRUCache) Put(key string, img *CachedImage) {
	if c == nil || c.core == nil || img == nil {
		return
	}
	c.core.Put(key, img, len(img.Data))
}

func (c *LRUCache) Stats() (items int, sizeBytes int, maxBytes int) {
	if c == nil || c.core == nil {
		return 0, 0, 0
	}
	return c.core.Stats()
}

// StringLRU is a thread-safe, byte-bounded LRU cache for AU JSON payloads.
type StringLRU struct {
	core *byteLRU[string]
}

func NewStringLRU(maxBytes int) *StringLRU {
	return &StringLRU{core: newByteLRU[string](maxBytes, 2)}
}

func (c *StringLRU) Get(key string) (string, bool) {
	if c == nil || c.core == nil {
		return "", false
	}
	return c.core.Get(key)
}

func (c *StringLRU) Put(key, val string) {
	if c == nil || c.core == nil {
		return
	}
	c.core.Put(key, val, len(val))
}

func (c *StringLRU) Delete(key string) {
	if c == nil || c.core == nil {
		return
	}
	c.core.Delete(key)
}

func (c *StringLRU) Stats() (items int, sizeBytes int, maxBytes int) {
	if c == nil || c.core == nil {
		return 0, 0, 0
	}
	return c.core.Stats()
}
