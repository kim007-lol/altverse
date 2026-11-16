-- Daftar perangkat push milik tiap user (sebelum FCM aktif).
--
-- Aplikasi mobile/web mendaftar FCM/web-push token-nya ke endpoint
-- POST /api/v1/notifications/device-token. Baris ini nantinya dibaca oleh
-- pengirim push (services.PushSender) untuk mengetahui perangkat mana yang
-- harus disentuh; sebelum Firebase dikonfigurasi, tidak ada konsumen yang
-- membaca tabel ini - jadi ia hanya menampung pendaftaran.
--
-- Bentuk mengikuti ntf_preferences di 000006_create_ntf_tables.up.sql:
-- BIGSERIAL PK, FK ke usr_users dengan ON DELETE CASCADE (hapus akun → hapus
-- token), dan kunci unik (user_id, token) supaya pendaftaran ulang perangkat
-- yang sama memperbarui baris, bukan menduplikasinya.

CREATE TABLE IF NOT EXISTS ntf_device_tokens (
    id           BIGSERIAL    PRIMARY KEY,
    user_id      BIGINT       NOT NULL REFERENCES usr_users(id) ON DELETE CASCADE,
    token        TEXT         NOT NULL,
    platform     VARCHAR(20)  NOT NULL,
    device_name  VARCHAR(120),
    last_seen_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    created_at   TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    updated_at   TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),

    -- Unik per (user, token): satu perangkat yang sama boleh terdaftar di dua
    -- akun (pindah login di HP yang sama), dan satu akun boleh punya banyak
    -- perangkat.
    CONSTRAINT uidx_ntf_device_tokens_user_token UNIQUE (user_id, token),

    -- Sama persis dengan models.DeviceTokenPlatforms.
    CONSTRAINT chk_ntf_device_tokens_platform CHECK (platform IN ('android', 'ios', 'web'))
);

-- Akses path daftar perangkat: repositories.DeviceTokenRepository.ListByUser
-- memakai WHERE user_id = ? ORDER BY created_at DESC, id DESC, jadi indeks
-- komposit ini menutup filter sekaligus urutan tanpa sort penuh. Indeks
-- tunggal (user_id) sengaja TIDAK dibuat - kolom pemimpinnya sudah tercakup
-- di sini dan di uidx_ntf_device_tokens_user_token (lihat alasan yang sama pada
-- migrasi 000018).
CREATE INDEX IF NOT EXISTS idx_ntf_device_tokens_user_created
    ON ntf_device_tokens (user_id, created_at DESC, id DESC);
