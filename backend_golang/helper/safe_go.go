package helper

import (
	"log"
	"runtime/debug"
)

// SafeGo menjalankan fn di goroutine terpisah dengan pemulihan panic.
//
// Goroutine di luar request (broadcast, notifikasi tip, penghitung view,
// subscriber Redis) tidak dilindungi middleware recovery Gin. Satu panic di
// dalamnya akan menghentikan seluruh proses API, padahal pekerjaan tersebut
// bersifat opsional. Dengan SafeGo, panic dicatat dan hanya pekerjaan itu yang
// gugur.
func SafeGo(name string, fn func()) {
	go func() {
		defer func() {
			if r := recover(); r != nil {
				log.Printf("[SAFE-GO:%s] recovered from panic: %v\n%s", name, r, debug.Stack())
			}
		}()
		fn()
	}()
}
