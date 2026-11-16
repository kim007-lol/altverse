package modernau

import (
	"strings"
	"testing"
)

// TestPhoneDocSizeStaysReasonable mengunci anggaran ukuran supaya dokumen
// tidak diam-diam membengkak sampai membebani R2 dan respons pembaca.
func TestPhoneDocSizeStaysReasonable(t *testing.T) {
	var sb strings.Builder
	sb.WriteString(`{"format_version":2,"device":{"name":"HP Laras"},"apps":{"instagram":{"posts":[`)
	for i := 0; i < 30; i++ {
		if i > 0 {
			sb.WriteString(",")
		}
		sb.WriteString(`{"caption":"foto kenangan di kota lama","likes":128}`)
	}
	sb.WriteString(`]}}}`)

	if len(sb.String()) > 16*1024 {
		t.Fatalf("sample doc is %d bytes; review the storage budget", len(sb.String()))
	}

	out, err := NormalizeToV2(sb.String(), KindPhone)
	if err != nil {
		t.Fatal(err)
	}
	// Normalizer tidak boleh menggandakan ukuran dokumen.
	if len(out) > len(sb.String())*2 {
		t.Fatalf("normalizer inflated %d bytes to %d", len(sb.String()), len(out))
	}
}
