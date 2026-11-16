package mailer

// Test mailer SMTP tanpa jaringan: klien SMTP tiruan mencatat urutan perintah,
// dan pembentukan pesan diuji sebagai fungsi murni. Yang dipastikan: kredensial
// tidak pernah dikirim tanpa TLS (kecuali loopback dev), isi pesan lengkap
// (text + html), dan error server diteruskan tanpa membocorkan secret.

import (
	"bytes"
	"context"
	"errors"
	"io"
	"strings"
	"testing"
)

type fakeSMTPClient struct {
	calls      []string
	startTLSOK bool
	authErr    error
	mailErr    error
	rcptErr    error
	dataErr    error
	data       bytes.Buffer
	tlsSeen    bool
	authSeen   bool
	quitSeen   bool
}

func (c *fakeSMTPClient) Extension(ext string) (bool, string) {
	c.calls = append(c.calls, "EXT:"+ext)
	if ext == "STARTTLS" {
		return c.startTLSOK, ""
	}
	return false, ""
}
func (c *fakeSMTPClient) StartTLS(_ *anyTLSConfig) error {
	c.calls = append(c.calls, "STARTTLS")
	c.tlsSeen = true
	return nil
}
func (c *fakeSMTPClient) Auth(_ anyAuth) error {
	c.calls = append(c.calls, "AUTH")
	c.authSeen = true
	return c.authErr
}
func (c *fakeSMTPClient) Mail(from string) error {
	c.calls = append(c.calls, "MAIL:"+from)
	return c.mailErr
}
func (c *fakeSMTPClient) Rcpt(to string) error {
	c.calls = append(c.calls, "RCPT:"+to)
	return c.rcptErr
}
func (c *fakeSMTPClient) Data() (io.WriteCloser, error) {
	c.calls = append(c.calls, "DATA")
	if c.dataErr != nil {
		return nil, c.dataErr
	}
	return nopWriteCloser{&c.data}, nil
}
func (c *fakeSMTPClient) Quit() error {
	c.calls = append(c.calls, "QUIT")
	c.quitSeen = true
	return nil
}

type nopWriteCloser struct{ io.Writer }

func (nopWriteCloser) Close() error { return nil }

func newTestMailer(fake *fakeSMTPClient, host string, port int) *SMTPMailer {
	m := NewSMTPMailer(SMTPConfig{
		Host: host, Port: port,
		Username: "user-rahasia", Password: "pass-rahasia",
		From: "no-reply@altverse.test", FromName: "Altverse",
	})
	m.dial = func(string) (smtpClient, error) { return fake, nil }
	m.dialTLS = func(string, *anyTLSConfig) (smtpClient, error) { return fake, nil }
	return m
}

func TestSendRequiresSTARTTLSOffLoopback(t *testing.T) {
	fake := &fakeSMTPClient{startTLSOK: false}
	m := newTestMailer(fake, "smtp.provider.test", 587)
	err := m.Send(context.Background(), "pembaca@altverse.test", "Reset password", "teks", "<p>html</p>")
	if err == nil {
		t.Fatal("server tanpa STARTTLS di host publik harus ditolak (fail-closed)")
	}
	if fake.authSeen {
		t.Error("kredensial terkirim tanpa TLS")
	}
	if !fake.quitSeen {
		t.Error("koneksi tidak ditutup lewat QUIT")
	}
}

func TestSendLoopbackAllowedWithoutTLS(t *testing.T) {
	fake := &fakeSMTPClient{startTLSOK: false}
	m := newTestMailer(fake, "127.0.0.1", 2525)
	if err := m.Send(context.Background(), "pembaca@altverse.test", "Reset password", "teks", "<p>html</p>"); err != nil {
		t.Fatalf("loopback dev tanpa TLS seharusnya boleh: %v", err)
	}
	if !fake.authSeen {
		t.Error("AUTH tidak dipakai padahal username terisi")
	}
}

func TestSendStartTLSAndMessageContent(t *testing.T) {
	fake := &fakeSMTPClient{startTLSOK: true}
	m := newTestMailer(fake, "smtp.provider.test", 587)
	err := m.Send(context.Background(), "pembaca@altverse.test", "Reset password Altverse", "Versi teks", "<p>Versi html</p>")
	if err != nil {
		t.Fatalf("Send gagal: %v", err)
	}
	if !fake.tlsSeen {
		t.Error("STARTTLS tidak dipakai padahal server mendukung")
	}
	joined := strings.Join(fake.calls, " ")
	for _, want := range []string{"MAIL:no-reply@altverse.test", "RCPT:pembaca@altverse.test", "DATA", "QUIT"} {
		if !strings.Contains(joined, want) {
			t.Errorf("urutan perintah kehilangan %q: %s", want, joined)
		}
	}
	msg := fake.data.String()
	for _, want := range []string{
		"From: Altverse <no-reply@altverse.test>",
		"To: pembaca@altverse.test",
		"Subject: Reset password Altverse",
		"MIME-Version: 1.0",
		"multipart/alternative",
		"text/plain", "text/html",
		"Versi teks", "<p>Versi html</p>",
	} {
		if !strings.Contains(msg, want) {
			t.Errorf("pesan kehilangan %q", want)
		}
	}
	if strings.Contains(msg, "pass-rahasia") {
		t.Error("password SMTP bocor ke isi pesan")
	}
}

func TestSendImplicitTLSOn465(t *testing.T) {
	fake := &fakeSMTPClient{startTLSOK: false}
	m := newTestMailer(fake, "smtp.provider.test", 465)
	tlsDialed := false
	m.dialTLS = func(string, *anyTLSConfig) (smtpClient, error) { tlsDialed = true; return fake, nil }
	m.dial = func(string) (smtpClient, error) { t.Error("port 465 harus lewat dialTLS"); return fake, nil }
	if err := m.Send(context.Background(), "pembaca@altverse.test", "Reset", "teks", "<p>html</p>"); err != nil {
		t.Fatalf("Send 465 gagal: %v", err)
	}
	if !tlsDialed {
		t.Error("dialTLS tidak dipakai pada port 465")
	}
	if fake.tlsSeen {
		t.Error("STARTTLS ganda pada koneksi yang sudah TLS")
	}
}

func TestSendPropagatesServerErrorsWithoutSecrets(t *testing.T) {
	boom := errors.New("550 mailbox unavailable")
	fake := &fakeSMTPClient{startTLSOK: true, rcptErr: boom}
	m := newTestMailer(fake, "smtp.provider.test", 587)
	err := m.Send(context.Background(), "pembaca@altverse.test", "Reset", "teks", "<p>html</p>")
	if !errors.Is(err, boom) {
		t.Fatalf("err = %v, ingin error server diteruskan", err)
	}
	if strings.Contains(err.Error(), "pass-rahasia") {
		t.Error("error membocorkan password SMTP")
	}
	if !fake.quitSeen {
		t.Error("QUIT tidak dipanggil saat gagal")
	}
}

func TestSendRejectsEmptyFields(t *testing.T) {
	fake := &fakeSMTPClient{startTLSOK: true}
	m := newTestMailer(fake, "smtp.provider.test", 587)
	for name, to := range map[string]string{"kosong": "", "spasi": "   "} {
		if err := m.Send(context.Background(), to, "Reset", "teks", "<p>html</p>"); err == nil {
			t.Errorf("%s: penerima kosong harus ditolak", name)
		}
	}
	if len(fake.calls) != 0 {
		t.Error("validasi gagal seharusnya tidak menyentuh server")
	}
}

// Subjek non-ASCII wajib di-encode Q agar aman di header SMTP; subjek ASCII
// dibiarkan polos. Baris isi yang diawali titik harus di-dot-stuff.
func TestBuildMessageEncodesNonASCIIHeaders(t *testing.T) {
	msg := buildMessage("no-reply@altverse.test", "Altverse", "pembaca@altverse.test", "Réinitialisation du mot de passe", "teks", "<p>html</p>")
	if !strings.Contains(msg, "Subject: =?UTF-8?q?R=C3=A9initialisation_du_mot_de_passe?=") {
		t.Errorf("subjek non-ASCII tidak di-encode Q: %s", msg)
	}
	msg = buildMessage("no-reply@altverse.test", "Altverse", "pembaca@altverse.test", "Konfirmasi reset password Anda", "teks", "<p>html</p>")
	if !strings.Contains(msg, "Subject: Konfirmasi reset password Anda") {
		t.Errorf("subjek ASCII seharusnya tidak di-encode: %s", msg)
	}
	msg = buildMessage("no-reply@altverse.test", "Altverse", "pembaca@altverse.test", "Reset", ".baris titik", "<p>html</p>")
	if !strings.Contains(msg, "\r\n..baris titik") {
		t.Errorf("baris diawali titik tidak di-dot-stuff: %s", msg)
	}
}