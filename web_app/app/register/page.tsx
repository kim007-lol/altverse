'use client';

import React, { useEffect, useState } from 'react';
import Link from 'next/link';
import { useRouter } from 'next/navigation';
import {
  UserPlus,
  BookOpen,
  Wand2,
  Eye,
  EyeOff,
  ArrowLeft,
  ShieldCheck,
} from 'lucide-react';
import { toast } from 'sonner';
import { useAuthStore } from '@/lib/auth-store';
import { useThemeStore } from '@/lib/theme-store';
import { apiGet } from '@/lib/api-client';
import GoogleSignInButton, {
  readSafeNextPathFromLocation,
  type GoogleAuthConfig,
} from '@/components/shared/google-sign-in-button';

// Samakan dengan aturan backend (dto RegisterRequest: name 2..100, username omitempty 3..50, password min=8).
const MIN_NAME_LENGTH = 2;
const MAX_NAME_LENGTH = 100;
const MIN_USERNAME_LENGTH = 3;
const MAX_USERNAME_LENGTH = 50;
const MIN_PASSWORD_LENGTH = 8;

const EMAIL_REGEX = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

type FieldErrors = {
  name?: string;
  username?: string;
  email?: string;
  password?: string;
};

function validateFieldValue(
  field: 'name' | 'username' | 'email' | 'password',
  value: string,
): string | undefined {
  if (field === 'name') {
    const trimmed = value.trim();
    if (!trimmed) return 'Nama wajib diisi';
    if (trimmed.length < MIN_NAME_LENGTH) {
      return `Nama minimal ${MIN_NAME_LENGTH} karakter`;
    }
    if (trimmed.length > MAX_NAME_LENGTH) {
      return `Nama maksimal ${MAX_NAME_LENGTH} karakter`;
    }
    return undefined;
  }
  if (field === 'username') {
    const trimmed = value.trim();
    if (!trimmed) return undefined;
    if (trimmed.length < MIN_USERNAME_LENGTH) {
      return `Username minimal ${MIN_USERNAME_LENGTH} karakter`;
    }
    if (trimmed.length > MAX_USERNAME_LENGTH) {
      return `Username maksimal ${MAX_USERNAME_LENGTH} karakter`;
    }
    return undefined;
  }
  if (field === 'email') {
    if (!value.trim()) return 'Email wajib diisi';
    return EMAIL_REGEX.test(value.trim())
      ? undefined
      : 'Format email tidak valid';
  }
  return value.length >= MIN_PASSWORD_LENGTH
    ? undefined
    : `Password minimal ${MIN_PASSWORD_LENGTH} karakter`;
}

function resolveUsername(rawName: string, rawUsername = ''): string {
  const explicit = rawUsername.trim();
  if (explicit) return explicit.slice(0, MAX_USERNAME_LENGTH);
  let candidate = rawName
    .trim()
    .toLowerCase()
    .replace(/\s+/g, '_')
    .replace(/[^a-z0-9_]/g, '')
    .replace(/^_+|_+$/g, '');
  if (!candidate) candidate = 'reader';
  while (candidate.length < MIN_USERNAME_LENGTH) {
    candidate += '1';
  }
  return candidate.slice(0, MAX_USERNAME_LENGTH);
}

// Backend mengirim errors sebagai map field -> daftar pesan (422).
function mapBackendErrors(raw: unknown): FieldErrors {
  const mapped: FieldErrors = {};
  if (!raw || typeof raw !== 'object') return mapped;
  const obj = raw as Record<string, unknown>;
  for (const field of ['name', 'username', 'email', 'password'] as const) {
    const msgs = obj[field];
    if (Array.isArray(msgs) && typeof msgs[0] === 'string') {
      mapped[field] = msgs[0];
    } else if (typeof msgs === 'string' && msgs) {
      mapped[field] = msgs;
    }
  }
  return mapped;
}

export default function RegisterPage() {
  const router = useRouter();
  const { setUser, setActiveMode } = useAuthStore();
  const tokens = useThemeStore((s) => s.tokens);

  const [name, setName] = useState('');
  const [username, setUsername] = useState('');
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [role, setRole] = useState<'reader' | 'author'>('reader');
  const [honeypot, setHoneypot] = useState('');
  const [showPass, setShowPass] = useState(false);
  const [signupConsent, setSignupConsent] = useState(false);
  const [isSubmitting, setIsSubmitting] = useState(false);
  const [errors, setErrors] = useState<FieldErrors>({});
  const [googleConfig, setGoogleConfig] = useState<GoogleAuthConfig | null>(
    null,
  );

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

  const handleBlur = (field: 'name' | 'username' | 'email' | 'password') => {
    const value =
      field === 'name'
        ? name
        : field === 'username'
          ? username
          : field === 'email'
            ? email
            : password;
    setErrors((prev) => ({
      ...prev,
      [field]: validateFieldValue(field, value),
    }));
  };

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!signupConsent || isSubmitting) return;
    const nextErrors: FieldErrors = {
      name: validateFieldValue('name', name),
      username: validateFieldValue('username', username),
      email: validateFieldValue('email', email),
      password: validateFieldValue('password', password),
    };
    setErrors(nextErrors);
    if (
      nextErrors.name ||
      nextErrors.username ||
      nextErrors.email ||
      nextErrors.password
    ) {
      toast.error('Mohon periksa kembali isian formulir');
      return;
    }

    setIsSubmitting(true);
    try {
      const resp = await fetch('/api/auth/register', {
        method: 'POST',
        credentials: 'same-origin',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          name: name.trim(),
          username: resolveUsername(name, username),
          email: email.trim(),
          password,
          role,
          tos_accepted: signupConsent,
          age_confirmed: signupConsent,
          _hp: honeypot,
        }),
      });

      const json = await resp.json().catch(() => ({
        success: false,
        message: 'Gagal memproses registrasi',
      }));

      if (!resp.ok || json?.success === false) {
        const mapped = mapBackendErrors(json?.errors);
        if (mapped.name || mapped.username || mapped.email || mapped.password) {
          setErrors(mapped);
        }
        toast.error(json?.message || 'Registrasi gagal');
        return;
      }

      const user = json?.data?.user ?? json?.data;
      if (user) {
        setUser(user);
        setActiveMode(role);
      }
      toast.success('Akun berhasil dibuat! Selamat datang di Altverse.');
      const nextPath = readSafeNextPathFromLocation();
      router.push(nextPath ?? '/onboarding');
      router.refresh();
    } catch {
      toast.error('Gagal menghubungi server registrasi');
    } finally {
      setIsSubmitting(false);
    }
  };

  return (
    <div className="min-h-dvh flex flex-col justify-center items-center px-4 py-10">
      <div className="w-full max-w-lg space-y-5">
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
            <span>Anti-Bot Protected</span>
          </span>
        </div>

        <div className="pop-card p-6 sm:p-8 space-y-6 shadow-lg">
          <div className="space-y-1.5 text-center">
            <h1 className="font-display text-2xl font-extrabold tracking-tight">
              Buat Akun Altverse
            </h1>
            <p style={{ color: tokens.textSecondary }} className="text-xs">
              Satu akun untuk membaca ribuan cerita & membangun karya AU-mu
              sendiri
            </p>
          </div>

          {/* Pilih Peran Awal */}
          <div className="grid grid-cols-2 gap-3">
            <button
              type="button"
              onClick={() => setRole('reader')}
              style={{
                backgroundColor:
                  role === 'reader' ? tokens.accent : tokens.surfaceAlt,
                color: role === 'reader' ? '#fff' : tokens.textPrimary,
                borderColor: role === 'reader' ? tokens.accent : tokens.border,
              }}
              className="p-3.5 rounded-xl border text-left transition cursor-pointer space-y-1"
            >
              <BookOpen className="w-5 h-5" />
              <div className="text-xs font-extrabold">Mode Reader</div>
              <div className="text-[11px] opacity-80">
                Baca cerita AU Classic & simulasi HP interaktif
              </div>
            </button>

            <button
              type="button"
              onClick={() => setRole('author')}
              style={{
                backgroundColor:
                  role === 'author' ? tokens.accent : tokens.surfaceAlt,
                color: role === 'author' ? '#fff' : tokens.textPrimary,
                borderColor: role === 'author' ? tokens.accent : tokens.border,
              }}
              className="p-3.5 rounded-xl border text-left transition cursor-pointer space-y-1"
            >
              <Wand2 className="w-5 h-5" />
              <div className="text-xs font-extrabold">Mode Author Studio</div>
              <div className="text-[11px] opacity-80">
                Buat cerita AU, upload visual & hasilkan koin
              </div>
            </button>
          </div>

          <form onSubmit={handleSubmit} className="space-y-4">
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

            <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
              <div className="space-y-1.5">
                <label className="block text-xs font-bold">Nama Tampilan</label>
                <input
                  type="text"
                  required
                  placeholder="Nama lengkap / pena"
                  value={name}
                  onChange={(e) => setName(e.target.value)}
                  onBlur={() => handleBlur('name')}
                  aria-invalid={Boolean(errors.name)}
                  className="pop-input w-full text-sm"
                />
                {errors.name && (
                  <p
                    style={{ color: tokens.danger }}
                    className="text-[11px] font-bold"
                  >
                    {errors.name}
                  </p>
                )}
              </div>
              <div className="space-y-1.5">
                <label className="block text-xs font-bold">Username</label>
                <input
                  type="text"
                  placeholder="username_unik"
                  value={username}
                  onChange={(e) => setUsername(e.target.value)}
                  onBlur={() => handleBlur('username')}
                  aria-invalid={Boolean(errors.username)}
                  className="pop-input w-full text-sm"
                />
                {errors.username && (
                  <p
                    style={{ color: tokens.danger }}
                    className="text-[11px] font-bold"
                  >
                    {errors.username}
                  </p>
                )}
              </div>
            </div>

            <div className="space-y-1.5">
              <label className="block text-xs font-bold">Email</label>
              <input
                type="email"
                required
                placeholder="nama@email.com"
                value={email}
                onChange={(e) => setEmail(e.target.value)}
                onBlur={() => handleBlur('email')}
                aria-invalid={Boolean(errors.email)}
                className="pop-input w-full text-sm"
              />
              {errors.email && (
                <p
                  style={{ color: tokens.danger }}
                  className="text-[11px] font-bold"
                >
                  {errors.email}
                </p>
              )}
            </div>

            <div className="space-y-1.5">
              <label className="block text-xs font-bold">
                Password (min. {MIN_PASSWORD_LENGTH} karakter)
              </label>
              <div className="relative">
                <input
                  type={showPass ? 'text' : 'password'}
                  required
                  minLength={MIN_PASSWORD_LENGTH}
                  placeholder={`Minimal ${MIN_PASSWORD_LENGTH} karakter`}
                  value={password}
                  onChange={(e) => setPassword(e.target.value)}
                  onBlur={() => handleBlur('password')}
                  aria-invalid={Boolean(errors.password)}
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
              {errors.password && (
                <p
                  style={{ color: tokens.danger }}
                  className="text-[11px] font-bold"
                >
                  {errors.password}
                </p>
              )}
            </div>

            <div className="flex items-start gap-2 text-xs leading-relaxed">
              <input
                id="signup-consent"
                type="checkbox"
                required
                checked={signupConsent}
                onChange={(event) => setSignupConsent(event.target.checked)}
                className="mt-0.5"
              />
              <div>
                <label htmlFor="signup-consent">
                  Saya berusia minimal 13 tahun dan menyetujui Syarat Layanan serta EULA Altverse.
                </label>
                <div className="mt-1 flex flex-wrap gap-x-3">
                  <Link href="/terms" target="_blank" rel="noopener noreferrer" className="underline">Syarat Layanan</Link>
                  <Link href="/eula" target="_blank" rel="noopener noreferrer" className="underline">EULA</Link>
                </div>
              </div>
            </div>

            <button
              type="submit"
              disabled={isSubmitting || !signupConsent}
              className="pop-btn-primary w-full py-3 text-sm flex items-center justify-center gap-2 cursor-pointer disabled:opacity-60 disabled:cursor-not-allowed"
            >
              <UserPlus className="w-4 h-4" />
              <span>
                {isSubmitting
                  ? 'Mendaftarkan Akun...'
                  : `Daftar sebagai ${role === 'author' ? 'Author' : 'Reader'}`}
              </span>
            </button>
          </form>

          {signupConsent && (
            <GoogleSignInButton
              config={googleConfig}
              variant="signup"
              signupConsent={signupConsent}
              preferredRole={role}
            />
          )}

          <div
            style={{ borderColor: tokens.border, color: tokens.textSecondary }}
            className="pt-4 border-t text-center text-xs space-y-2"
          >
            <div>
              Sudah punya akun?{' '}
              <Link
                href="/login"
                onClick={(e) => {
                  const next = readSafeNextPathFromLocation();
                  if (next) {
                    e.preventDefault();
                    router.push(`/login?next=${encodeURIComponent(next)}`);
                  }
                }}
                style={{ color: tokens.accent }}
                className="font-extrabold hover:underline"
              >
                Masuk di sini
              </Link>
            </div>
            <div className="pt-1 text-[11px] text-[#8E8EA6]">
              Dengan mendaftar, Anda menyetujui{' '}
              <Link href="/privacy" className="underline hover:text-white">
                Kebijakan Privasi
              </Link>{' '}
              AltVerse.
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}
