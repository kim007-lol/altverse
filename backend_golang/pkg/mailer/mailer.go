package mailer

// Pengirim email SMTP generik (net/smtp) untuk kebutuhan transaksional seperti
// link reset password. Bisa dipakai dengan Brevo, Resend, SendGrid, atau SMTP
// hosting apa pun lewat konfigurasi. Keamanan utama: kredensial tidak pernah
// dikirim tanpa TLS kecuali server loopback untuk development, dan error
// server diteruskan tanpa membocorkan secret.

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"mime"
	"net"
	"net/smtp"
	"strconv"
	"strings"
	"time"

	"crypto/tls"
)

// Alias supaya interface smtpClient di bawah bisa dipenuhi *smtp.Client asli
// sekaligus klien tiruan di test tanpa mengimpor tipe konkret di test.
type anyTLSConfig = tls.Config
type anyAuth = smtp.Auth

// smtpClient adalah subset *smtp.Client yang dipakai mailer.
type smtpClient interface {
	Extension(ext string) (bool, string)
	StartTLS(config *anyTLSConfig) error
	Auth(auth anyAuth) error
	Mail(from string) error
	Rcpt(to string) error
	Data() (io.WriteCloser, error)
	Quit() error
}

var _ smtpClient = (*smtp.Client)(nil)

// SMTPConfig seluruh field diisi dari environment (lihat config.Config).
type SMTPConfig struct {
	Host     string
	Port     int
	Username string
	Password string
	From     string
	FromName string
}

// SMTPMailer mengirim satu pesan per panggilan Send. dial dan dialTLS bisa
// diganti di test; bila nil, dipakai dialer jaringan dengan timeout.
type SMTPMailer struct {
	cfg     SMTPConfig
	dial    func(addr string) (smtpClient, error)
	dialTLS func(addr string, config *anyTLSConfig) (smtpClient, error)
}

func NewSMTPMailer(cfg SMTPConfig) *SMTPMailer {
	return &SMTPMailer{cfg: cfg}
}

const dialTimeout = 15 * time.Second

// Send mengirim pesan multipart/alternative (teks polos + HTML). Validasi
// dilakukan sebelum menyentuh jaringan. Port 465 memakai implicit TLS;
// port lain wajib STARTTLS kecuali host loopback (dev).
func (m *SMTPMailer) Send(ctx context.Context, to, subject, textBody, htmlBody string) error {
	to = strings.TrimSpace(to)
	if to == "" {
		return errors.New("mailer: alamat penerima kosong")
	}
	if strings.TrimSpace(subject) == "" {
		return errors.New("mailer: subjek kosong")
	}
	host := strings.TrimSpace(m.cfg.Host)
	if host == "" {
		return errors.New("mailer: host SMTP belum dikonfigurasi")
	}
	from := strings.TrimSpace(m.cfg.From)
	if from == "" {
		return errors.New("mailer: alamat pengirim belum dikonfigurasi")
	}

	port := m.cfg.Port
	if port <= 0 {
		port = 587
	}
	addr := net.JoinHostPort(host, strconv.Itoa(port))
	implicitTLS := port == 465

	client, err := m.dialClient(ctx, addr, implicitTLS)
	if err != nil {
		return fmt.Errorf("mailer: gagal terhubung ke server SMTP: %w", err)
	}
	defer client.Quit()

	if !implicitTLS {
		supported, _ := client.Extension("STARTTLS")
		if supported {
			if err := client.StartTLS(&tls.Config{ServerName: host}); err != nil {
				return fmt.Errorf("mailer: STARTTLS gagal: %w", err)
			}
		} else if !isLoopback(host) {
			// Fail-closed: tanpa TLS kredensial dan isi email bisa disadap.
			return errors.New("mailer: server SMTP tidak mendukung STARTTLS, koneksi tidak aman ditolak")
		}
	}

	if strings.TrimSpace(m.cfg.Username) != "" {
		auth := smtp.PlainAuth("", m.cfg.Username, m.cfg.Password, host)
		if err := client.Auth(auth); err != nil {
			return fmt.Errorf("mailer: autentikasi SMTP gagal: %w", err)
		}
	}

	if err := client.Mail(from); err != nil {
		return fmt.Errorf("mailer: perintah MAIL ditolak: %w", err)
	}
	if err := client.Rcpt(to); err != nil {
		return fmt.Errorf("mailer: perintah RCPT ditolak: %w", err)
	}
	writer, err := client.Data()
	if err != nil {
		return fmt.Errorf("mailer: perintah DATA ditolak: %w", err)
	}
	message := buildMessage(from, m.cfg.FromName, to, subject, textBody, htmlBody)
	if _, err := io.WriteString(writer, message); err != nil {
		writer.Close()
		return fmt.Errorf("mailer: gagal menulis isi pesan: %w", err)
	}
	if err := writer.Close(); err != nil {
		return fmt.Errorf("mailer: server menolak isi pesan: %w", err)
	}
	return nil
}

func (m *SMTPMailer) dialClient(ctx context.Context, addr string, implicitTLS bool) (smtpClient, error) {
	host := strings.TrimSpace(m.cfg.Host)
	if implicitTLS {
		tlsCfg := &tls.Config{ServerName: host}
		if m.dialTLS != nil {
			return m.dialTLS(addr, tlsCfg)
		}
		dialer := &tls.Dialer{NetDialer: &net.Dialer{Timeout: dialTimeout}, Config: tlsCfg}
		conn, err := dialer.DialContext(ctx, "tcp", addr)
		if err != nil {
			return nil, err
		}
		applyContextDeadline(conn, ctx)
		return smtp.NewClient(conn, host)
	}
	if m.dial != nil {
		return m.dial(addr)
	}
	conn, err := (&net.Dialer{Timeout: dialTimeout}).DialContext(ctx, "tcp", addr)
	if err != nil {
		return nil, err
	}
	applyContextDeadline(conn, ctx)
	return smtp.NewClient(conn, host)
}

func applyContextDeadline(conn net.Conn, ctx context.Context) {
	if deadline, ok := ctx.Deadline(); ok {
		_ = conn.SetDeadline(deadline)
	}
}

func isLoopback(host string) bool {
	if ip := net.ParseIP(host); ip != nil {
		return ip.IsLoopback()
	}
	return strings.EqualFold(host, "localhost")
}

// buildMessage menyusun pesan RFC 5322 multipart/alternative. Subjek dan nama
// pengirim di-encode Q bila perlu; isi bagian memakai 8bit agar teks UTF-8
// (Bahasa Indonesia) terkirim utuh. Baris diawali titik di-dot-stuff sesuai
// aturan DATA SMTP.
func buildMessage(from, fromName, to, subject, textBody, htmlBody string) string {
	var boundaryBytes [16]byte
	if _, err := rand.Read(boundaryBytes[:]); err != nil {
		// crypto/rand praktis tidak gagal; fallback tetap unik per proses.
		return buildMessageWithBoundary(from, fromName, to, subject, textBody, htmlBody, "altverse-boundary-fallback")
	}
	boundary := "altverse-" + hex.EncodeToString(boundaryBytes[:])
	return buildMessageWithBoundary(from, fromName, to, subject, textBody, htmlBody, boundary)
}

func buildMessageWithBoundary(from, fromName, to, subject, textBody, htmlBody, boundary string) string {
	var b strings.Builder
	fromHeader := from
	if name := strings.TrimSpace(fromName); name != "" {
		fromHeader = mime.QEncoding.Encode("UTF-8", name) + " <" + from + ">"
	}
	b.WriteString("From: " + fromHeader + "\r\n")
	b.WriteString("To: " + to + "\r\n")
	b.WriteString("Subject: " + mime.QEncoding.Encode("UTF-8", subject) + "\r\n")
	b.WriteString("MIME-Version: 1.0\r\n")
	b.WriteString("Content-Type: multipart/alternative; boundary=\"" + boundary + "\"\r\n")
	b.WriteString("\r\n")

	writePart := func(contentType, body string) {
		b.WriteString("--" + boundary + "\r\n")
		b.WriteString("Content-Type: " + contentType + "; charset=UTF-8\r\n")
		b.WriteString("Content-Transfer-Encoding: 8bit\r\n")
		b.WriteString("\r\n")
		b.WriteString(dotStuff(body))
		b.WriteString("\r\n")
	}
	writePart("text/plain", textBody)
	writePart("text/html", htmlBody)
	b.WriteString("--" + boundary + "--\r\n")
	return b.String()
}

func dotStuff(body string) string {
	normalized := strings.ReplaceAll(body, "\r\n", "\n")
	lines := strings.Split(normalized, "\n")
	for i, line := range lines {
		if strings.HasPrefix(line, ".") {
			lines[i] = "." + line
		}
	}
	return strings.Join(lines, "\r\n")
}