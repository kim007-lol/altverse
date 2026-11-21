'use client';

import React, { useEffect, useRef, useState } from 'react';
import Link from 'next/link';
import { useRouter } from 'next/navigation';
import {
  Eye,
  EyeOff,
  LogIn,
  ShieldCheck,
  ArrowLeft,
  KeyRound,
  MailCheck,
  Send,
} from 'lucide-react';
import { toast } from 'sonner';
import { useAuthStore } from '@/lib/auth-store';
import { useThemeStore } from '@/lib/theme-store';
import { apiGet } from '@/lib/api-client';
import GoogleSignInButton, {
  readSafeNextPathFromLocation,
  type GoogleAuthConfig,
} from '@/components/shared/google-sign-in-button';

// Pesan seragam dari backend: sama persis baik email terdaftar maupun tidak
// (anti-enumeration). Jangan pernah menyimpulkan status registrasi di client.
const FORGOT_SUCCESS_MESSAGE =
  'Jika email ini terdaftar, link reset password sudah dikirim. Cek inbox atau folder spam kamu.';

type ForgotStatus = 'idle' | 'loading' | 'sent' | 'error';

/**
 * Pesan gagal kirim link reset. Proxy meneruskan status + message backend apa
 * adanya, jadi pesan backend diprioritaskan agar tetap actionable (mis. 503
 * SMTP belum dikonfigurasi atau 429 rate limit).
 */
function forgotFailureMessage(status: number, json: any): string {
  const backendMessage =
    typeof json?.message === 'string' ? json.message.trim() : '';
  if (
    backendMessage &&
    backendMessage !== 'Validation failed' &&
    backendMessage !== 'Bad Request'
  ) {
    return backendMessage;
  }
  // 422 dapat membawa rincian error per field; ambil pesan pertama yang ada.
  const fieldErrors = json?.errors ?? json?.data;
  if (
    fieldErrors &&
    typeof fieldErrors === 'object' &&
    !Array.isArray(fieldErrors)
  ) {
    for (const value of Object.values(fieldErrors)) {
      if (typeof value === 'string' && value.trim()) return value.trim();
      if (Array.isArray(value)) {
        const first = value.find(
          (item) => typeof item === 'string' && item.trim(),
        );
        if (typeof first === 'string') return first.trim();
      }
    }
  }
  if (status === 429) {
    return 'Terlalu banyak permintaan. Tunggu beberapa saat, lalu coba lagi.';
  }
  if (status === 422) {
    return 'Format email tidak valid. Periksa kembali alamat email kamu.';
  }
  if (status >= 500)
    return 'Server sedang bermasalah. Coba lagi beberapa saat.';
  return 'Gagal mengirim link reset. Coba lagi.';
}

export default function LoginPage() {
  const router = useRouter();
  const { setUser, setActiveMode } = useAuthStore();
  const tokens = useThemeStore((s) => s.tokens);

  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [honeypot, setHoneypot] = useState('');
  const [showPass, setShowPass] = useState(false);
  const [showForgotModal, setShowForgotModal] = useState(false);
  const [isSubmitting, setIsSubmitting] = useState(false);
  const [googleConfig, setGoogleConfig] = useState<GoogleAuthConfig | null>(
    null,
  );

  const [forgotEmail, setForgotEmail] = useState('');
  const [forgotStatus, setForgotStatus] = useState<ForgotStatus>('idle');
  const [forgotMessage, setForgotMessage] = useState('');
  const forgotSubmittingRef = useRef(false);

  useEffect(() => {
    let cancelled = false;
    let retryTimer: ReturnType<typeof setTimeout> | undefined;
    const loadConfig = async (allowRetry: boolean) => {
      const res = await apiGet<GoogleAuthConfig>(
        'auth/google/config',
        undefined,
        { forceRefresh: true },
      );
      if (cancelled) return;
      if (res.success && res.data) {
        setGoogleConfig(res.data);
      } else if (allowRetry) {
        retryTimer = setTimeout(() => {
          void loadConfig(false);
        }, 1500);
      }
    };
    void loadConfig(true);
    return () => {
      cancelled = true;
      if (retryTimer) clearTimeout(retryTimer);
    };
  }, []);

  const openForgotModal = () => {
    setForgotEmail(email);
    setForgotStatus('idle');
    setForgotMessage('');
    setShowForgotModal(true);
  };

  const closeForgotModal = () => {
    setShowForgotModal(false);
    setForgotStatus('idle');
    setForgotMessage('');
  };

  const handleForgotSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (forgotSubmittingRef.current) return;
    const trimmedEmail = forgotEmail.trim();
    if (!trimmedEmail) {
      setForgotStatus('error');
      setForgotMessage('Email wajib diisi.');
      return;
    }

    forgotSubmittingRef.current = true;
    setForgotStatus('loading');
    setForgotMessage('');
    try {
      const resp = await fetch('/api/proxy/auth/forgot-password', {
        method: 'POST',
        credentials: 'same-origin',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ email: trimmedEmail }),
      });
      const json = await resp.json().catch(() => ({
        success: false,
        message: '',
      }));

      if (!resp.ok || json?.success === false) {
        setForgotStatus('error');
        setForgotMessage(forgotFailureMessage(resp.status, json));
        return;
      }

      // Respons backend seragam untuk email terdaftar maupun tidak; tampilkan
      // apa adanya supaya tidak membocorkan status registrasi email.
      const message =
        typeof json?.message === 'string' && json.message.trim()
          ? json.message.trim()
          : FORGOT_SUCCESS_MESSAGE;
      setForgotMessage(message);
      setForgotStatus('sent');
    } catch {
      setForgotStatus('error');
      setForgotMessage(
        'Gagal menghubungi server. Periksa koneksi internet kamu, lalu coba lagi.',
      );
    } finally {
      forgotSubmittingRef.current = false;
    }
  };

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!email.trim() || !password) {
      toast.error('Email dan password wajib diisi');
      return;
    }

    setIsSubmitting(true);
    try {
      const resp = await fetch('/api/auth/login', {
        method: 'POST',
        credentials: 'same-origin',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          email: email.trim(),
          password,
          _hp: honeypot,
        }),
      });
      const json = await resp.json().catch(() => ({
        success: false,
        message: 'Gagal membaca respons login',
      }));

      if (!resp.ok || json?.success === false) {
        toast.error(json?.message || 'Email atau password salah');
        return;
      }

      const user = json?.data?.user ?? json?.data;
      setUser(user);
      const targetMode = user?.role === 'author' ? 'author' : 'reader';
      setActiveMode(targetMode);
      toast.success(
        `Selamat datang kembali, ${user?.display_name || user?.name || user?.username || 'Sobat Altverse'}!`,
      );
      const nextPath = readSafeNextPathFromLocation();
      router.push(
        nextPath ?? (targetMode === 'author' ? '/author/dashboard' : '/'),
      );
      router.refresh();
    } catch {
      toast.error('Gagal menghubungi server autentikasi');
    } finally {
      setIsSubmitting(false);
    }
  };

  return (
    <div className="min-h-dvh flex flex-col justify-center items-center px-4 py-10">
      <div className="w-full max-w-md space-y-6">
        <div className="flex items-center justify-between">
          <Link
            href="/"
            style={{ color: tokens.textSecondary }}
            className="inline-flex items-center gap-2 text-xs font-bold hover:underline"
          >
            <ArrowLeft className="w-4 h-4" />
            <span>Kembali ke Beranda</span>
          </Link>
          <span
            style={{
              backgroundColor: tokens.surfaceAlt,
              borderColor: tokens.border,
              color: tokens.accent,
            }}
            className="px-2.5 py-1 rounded-full border text-[11px] font-bold inline-flex items-center gap-1"
          >
            <ShieldCheck className="w-3.5 h-3.5" />
            <span>007 HttpOnly Protected</span>
          </span>
        </div>

        <div className="pop-card p-6 sm:p-8 space-y-6 shadow-lg">
          <div className="space-y-2 text-center">
            <div
              style={{ backgroundColor: tokens.accent }}
              className="w-12 h-12 rounded-2xl mx-auto flex items-center justify-center text-white font-black text-2xl shadow-md"
            >
              A
            </div>
            <h1 className="font-display text-2xl font-extrabold tracking-tight">
              Masuk ke Altverse
            </h1>
            <p style={{ color: tokens.textSecondary }} className="text-xs">
              Nikmati pengalaman penuh sebagai Reader maupun Kreator AU Studio
            </p>
          </div>

          <form onSubmit={handleSubmit} className="space-y-4">
            {/* Hidden Honeypot Input for Anti-Bot Protection */}
            <input
              type="text"
              name="_hp"
              tabIndex={-1}
              autoComplete="off"
              value={honeypot}
              onChange={(e) => setHoneypot(e.target.value)}
              className="hidden"
              aria-hidden="true"
            />

            <div className="space-y-1.5">
              <label className="block text-xs font-bold">Email</label>
              <input
                type="email"
                required
                placeholder="nama@email.com"
                value={email}
                onChange={(e) => setEmail(e.target.value)}
                className="pop-input w-full text-sm"
              />
            </div>

            <div className="space-y-1.5">
              <div className="flex items-center justify-between">
                <label className="block text-xs font-bold">Password</label>
                <button
                  type="button"
                  onClick={openForgotModal}
                  style={{ color: tokens.accent }}
                  className="text-xs hover:underline cursor-pointer"
                >
                  Lupa Password?
                </button>
              </div>
              <div className="relative">
                <input
                  type={showPass ? 'text' : 'password'}
                  required
                  placeholder="Masukkan password"
                  value={password}
                  onChange={(e) => setPassword(e.target.value)}
                  className="pop-input w-full text-sm pr-10"
                />
                <button
                  type="button"
                  onClick={() => setShowPass((v) => !v)}
                  style={{ color: tokens.textSecondary }}
                  className="absolute right-3 top-1/2 -translate-y-1/2 cursor-pointer"
                >
                  {showPass ? (
                    <EyeOff className="w-4 h-4" />
                  ) : (
                    <Eye className="w-4 h-4" />
                  )}
                </button>
              </div>
            </div>

            <button
              type="submit"
              disabled={isSubmitting}
              className="pop-btn-primary w-full py-3 text-sm flex items-center justify-center gap-2 cursor-pointer"
            >
              <LogIn className="w-4 h-4" />
              <span>{isSubmitting ? 'Memproses...' : 'Masuk Sekarang'}</span>
            </button>
          </form>

          <GoogleSignInButton config={googleConfig} />

          <div
            style={{ borderColor: tokens.border, color: tokens.textSecondary }}
            className="pt-4 border-t text-center text-xs space-y-2"
          >
            <div>
              Belum punya akun?{' '}
              <Link
                href="/register"
                onClick={(e) => {
                  const next = readSafeNextPathFromLocation();
                  if (next) {
                    e.preventDefault();
                    router.push(`/register?next=${encodeURIComponent(next)}`);
                  }
                }}
                style={{ color: tokens.accent }}
                className="font-extrabold hover:underline"
              >
                Daftar Gratis
              </Link>
            </div>
            <div className="pt-2 text-[11px] text-[#8E8EA6]">
              Dengan masuk, Anda menyetujui{' '}
              <Link href="/privacy" className="underline hover:text-white">
                Kebijakan Privasi
              </Link>{' '}
              AltVerse. Lihat juga <Link href="/terms" className="underline">Syarat Layanan</Link> dan <Link href="/eula" className="underline">EULA</Link>.
            </div>
          </div>
        </div>
      </div>

      {showForgotModal && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-sm animate-fade-in">
          <div
            role="dialog"
            aria-modal="true"
            aria-label="Reset password"
            style={{
              backgroundColor: tokens.surface,
              borderColor: tokens.border,
            }}
            className="pop-card w-full max-w-sm p-6 space-y-4 text-center relative"
          >
            <div
              style={{ backgroundColor: tokens.accent }}
              className="w-10 h-10 rounded-2xl mx-auto flex items-center justify-center text-white shadow-md"
            >
              {forgotStatus === 'sent' ? (
                <MailCheck className="w-5 h-5" />
              ) : (
                <KeyRound className="w-5 h-5" />
              )}
            </div>
            <h3 className="font-display font-extrabold text-base">
              {forgotStatus === 'sent' ? 'Cek Email Kamu' : 'Reset Password'}
            </h3>

            {forgotStatus === 'sent' ? (
              <div className="space-y-4">
                <p
                  style={{ color: tokens.textSecondary }}
                  className="text-xs leading-relaxed"
                  aria-live="polite"
                >
                  {forgotMessage}
                </p>
                <p
                  style={{ color: tokens.textSecondary }}
                  className="text-[11px] leading-relaxed"
                >
                  Tidak menemukannya? Cek folder spam atau promosi, dan tunggu
                  beberapa menit sebelum meminta link baru.
                </p>
                <button
                  type="button"
                  onClick={closeForgotModal}
                  className="pop-btn-primary w-full py-2 text-xs cursor-pointer"
                >
                  Tutup
                </button>
              </div>
            ) : (
              <form onSubmit={handleForgotSubmit} className="space-y-4">
                <p
                  style={{ color: tokens.textSecondary }}
                  className="text-xs leading-relaxed"
                >
                  Masukkan email akunmu. Kami akan mengirim link untuk membuat
                  password baru.
                </p>
                <div className="space-y-1.5 text-left">
                  <label className="block text-xs font-bold">Email</label>
                  <input
                    type="email"
                    required
                    placeholder="nama@email.com"
                    value={forgotEmail}
                    onChange={(e) => setForgotEmail(e.target.value)}
                    disabled={forgotStatus === 'loading'}
                    className="pop-input w-full text-sm"
                  />
                </div>
                {forgotStatus === 'error' && forgotMessage && (
                  <p
                    className="text-xs leading-relaxed text-left"
                    style={{ color: tokens.danger }}
                    role="alert"
                  >
                    {forgotMessage}
                  </p>
                )}
                <button
                  type="submit"
                  disabled={forgotStatus === 'loading'}
                  className="pop-btn-primary w-full py-2 text-xs flex items-center justify-center gap-2 cursor-pointer"
                >
                  <Send className="w-3.5 h-3.5" />
                  <span>
                    {forgotStatus === 'loading'
                      ? 'Mengirim...'
                      : 'Kirim Link Reset'}
                  </span>
                </button>
                <button
                  type="button"
                  onClick={closeForgotModal}
                  style={{ color: tokens.textSecondary }}
                  className="text-xs hover:underline cursor-pointer"
                >
                  Tutup
                </button>
              </form>
            )}
          </div>
        </div>
      )}
    </div>
  );
}
