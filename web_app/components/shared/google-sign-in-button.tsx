'use client';

import { useEffect, useRef, useState } from 'react';
import { useRouter } from 'next/navigation';
import { toast } from 'sonner';
import { useAuthStore } from '@/lib/auth-store';
import { useThemeStore } from '@/lib/theme-store';

/**
 * Tombol login/daftar Google untuk web reader/author.
 *
 * Alur: Google Identity Services (GIS) memunculkan popup, callback menerima
 * ID token (JWT), lalu token dikirim ke BFF same-origin /api/auth/login.
 * BFF meneruskan ke backend /auth/google, menyimpan token di cookie HttpOnly,
 * dan menolak akun admin. Tidak ada client secret maupun token di browser.
 *
 * Config diambil sekali oleh halaman login/register (apiGet "auth/google/config")
 * dan diteruskan sebagai prop supaya tidak ada panggilan jaringan kedua.
 */

export interface GoogleAuthConfig {
  enabled?: boolean;
  /** True bila alur ID-token web hidup dan WEB OAuth client id terpasang. */
  web_enabled?: boolean;
  /** Alur kode lama (legacy). Tidak pernah dipakai sebagai gate tombol ini. */
  oauth_enabled?: boolean;
  client_id?: string;
  android_client_id?: string;
  ios_client_id?: string;
}

export type GoogleSignInVariant = 'signin' | 'signup' | 'continue';

export interface GoogleSignInButtonProps {
  config: GoogleAuthConfig | null;
  variant?: GoogleSignInVariant;
  signupConsent?: boolean;
  preferredRole?: 'reader' | 'author';
  nextPath?: string | null;
  mode?: 'auth' | 'link';
  onLinked?: (email?: string) => void;
}

interface GisCredentialResponse {
  credential?: string;
  select_by?: string;
}

interface GisIdConfiguration {
  client_id: string;
  callback: (response: GisCredentialResponse) => void;
  ux_mode?: 'popup' | 'redirect';
  auto_select?: boolean;
  itp_support?: boolean;
}

interface GisButtonOptions {
  theme?: 'outline' | 'filled_blue' | 'filled_black';
  size?: 'small' | 'medium' | 'large';
  shape?: 'rectangular' | 'pill' | 'circle' | 'square';
  text?: 'signin_with' | 'signup_with' | 'continue_with' | 'signin';
  logo_alignment?: 'left' | 'center';
  width?: number;
}

const VARIANT_TEXT_MAP: Record<
  GoogleSignInVariant,
  NonNullable<GisButtonOptions['text']>
> = {
  signin: 'signin_with',
  signup: 'signup_with',
  continue: 'continue_with',
};

interface GisAccountsId {
  initialize: (configuration: GisIdConfiguration) => void;
  renderButton: (parent: HTMLElement, options: GisButtonOptions) => void;
}

interface GoogleGlobal {
  accounts?: { id?: GisAccountsId };
}

declare global {
  interface Window {
    google?: GoogleGlobal;
  }
}

const GIS_SCRIPT_ID = 'altverse-gis-client';
const GIS_SCRIPT_SRC = 'https://accounts.google.com/gsi/client';

// Promise dan state GIS tingkat modul: skrip disuntik sekali dan id.initialize
// hanya dipanggil sekali per instance GIS + client_id agar popup callback tetap stabil
// walau tema berubah, StrictMode mount dua kali, atau navigasi antara /login dan /register.
let gisScriptPromise: Promise<GisAccountsId> | null = null;
let initializedAccountsId: GisAccountsId | null = null;
let initializedClientId: string | null = null;
let activeCredentialHandler:
  | ((response: GisCredentialResponse) => void)
  | null = null;

/**
 * Validasi path tujuan internal (?next=...) untuk mencegah open redirect.
 */
export function resolveSafeNextPath(
  rawNext: string | null | undefined,
): string | null {
  const trimmed = typeof rawNext === 'string' ? rawNext.trim() : '';
  if (!trimmed || !trimmed.startsWith('/')) return null;
  if (
    trimmed.startsWith('//') ||
    trimmed.startsWith('/\\') ||
    trimmed.includes('\\') ||
    /[\u0000-\u001F\u007F]/.test(trimmed)
  ) {
    return null;
  }
  try {
    const parsed = new URL(trimmed, 'https://altverse.local');
    if (parsed.origin !== 'https://altverse.local') return null;
    const path = parsed.pathname.replace(/\/+$/, '') || '/';
    if (
      path.startsWith('//') ||
      /%2f|%5c/i.test(path) ||
      path === '/login' ||
      path === '/register' ||
      path === '/api' ||
      path.startsWith('/api/')
    ) {
      return null;
    }
    return `${parsed.pathname}${parsed.search}${parsed.hash}`;
  } catch {
    return null;
  }
}

export function readSafeNextPathFromLocation(): string | null {
  if (typeof window === 'undefined') return null;
  return resolveSafeNextPath(
    new URLSearchParams(window.location?.search ?? '').get('next'),
  );
}

/**
 * Menentukan client id web yang boleh dipakai. Gate utama: web_enabled true.
 * Fallback bentuk backend lama (belum ada web_enabled): enabled true dan
 * client_id tidak kosong. oauth_enabled sengaja tidak diperiksa.
 */
function resolveWebClientId(
  config: GoogleAuthConfig | null | undefined,
): string {
  const clientId =
    typeof config?.client_id === 'string' ? config.client_id.trim() : '';
  if (!clientId) return '';
  if (config?.web_enabled === true) return clientId;
  if (config?.web_enabled === false) return '';
  if (config?.enabled === true) return clientId;
  return '';
}

function loadGisScript(): Promise<GisAccountsId> {
  if (typeof window === 'undefined') {
    return Promise.reject(new Error('GIS hanya tersedia di browser'));
  }
  const alreadyLoaded = window.google?.accounts?.id;
  if (alreadyLoaded) return Promise.resolve(alreadyLoaded);
  if (!gisScriptPromise) {
    gisScriptPromise = new Promise<GisAccountsId>((resolve, reject) => {
      const existing = document.getElementById(
        GIS_SCRIPT_ID,
      ) as HTMLScriptElement | null;
      const script = existing ?? document.createElement('script');
      const fail = () => {
        // Reset supaya tombol "Coba lagi" bisa menyuntik skrip baru.
        gisScriptPromise = null;
        script.remove();
        reject(new Error('Gagal memuat skrip Google'));
      };
      script.onload = () => {
        const id = window.google?.accounts?.id;
        if (id) resolve(id);
        else fail();
      };
      script.onerror = fail;
      if (!existing) {
        script.src = GIS_SCRIPT_SRC;
        script.id = GIS_SCRIPT_ID;
        script.async = true;
        document.head.appendChild(script);
      }
    });
  }
  return gisScriptPromise;
}

/**
 * Pesan gagal login yang terlihat user. BFF meneruskan status + message backend
 * apa adanya, jadi pesan backend (mis. kasus email_requires_password: email
 * sudah dipakai akun berkata sandi) diprioritaskan agar tetap actionable.
 */
function loginFailureMessage(
  status: number,
  json: Record<string, unknown> | null | undefined,
): string {
  const backendMessage =
    typeof json?.message === 'string' ? json.message.trim() : '';
  const sentinel =
    json?.code === 'email_requires_password' ||
    json?.error === 'email_requires_password';
  if (status === 403 || sentinel) {
    return (
      backendMessage ||
      'Email Google ini sudah dipakai akun dengan kata sandi. Silakan masuk dengan email dan kata sandi terlebih dahulu, lalu tautkan Google dari menu Profil.'
    );
  }
  if (backendMessage) return backendMessage;
  if (status >= 500)
    return 'Server sedang bermasalah. Coba lagi beberapa saat.';
  return 'Login Google gagal. Coba lagi.';
}

type GisStatus = 'loading' | 'ready' | 'error';

type GoogleUserRecord = Record<string, unknown> & {
  role?: string;
  display_name?: string;
  name?: string;
  username?: string;
};

async function promoteNewGoogleAccountToAuthor(
  user: GoogleUserRecord,
): Promise<GoogleUserRecord> {
  try {
    const resp = await fetch('/api/auth/switch-role', {
      method: 'POST',
      credentials: 'same-origin',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ role: 'author' }),
    });
    const json = await resp.json().catch(() => null);
    if (resp.ok && json?.success !== false) {
      return (
        json?.data?.user ?? {
          ...user,
          role: 'author',
        }
      );
    }
  } catch {
    // Tetap lanjutkan onboarding bila switch-role sementara gagal.
  }
  return user;
}

export default function GoogleSignInButton({
  config,
  variant = 'signin',
  preferredRole = 'reader',
  nextPath,
  mode = 'auth',
  signupConsent = false,
  onLinked,
}: GoogleSignInButtonProps) {
  const router = useRouter();
  const { setUser, setActiveMode } = useAuthStore();
  const tokens = useThemeStore((s) => s.tokens);

  const clientId = resolveWebClientId(config);
  const buttonText = VARIANT_TEXT_MAP[variant] ?? 'signin_with';

  const [status, setStatus] = useState<GisStatus>('loading');
  const [isExchanging, setIsExchanging] = useState(false);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  const slotRef = useRef<HTMLDivElement>(null);
  const buttonRef = useRef<HTMLDivElement>(null);
  const exchangingRef = useRef(false);
  const attemptRef = useRef(0);
  const credentialHandlerRef = useRef<
    (response: GisCredentialResponse) => void
  >(() => {});

  async function exchangeCredential(credential: string | undefined) {
    // Popup ditutup atau dibatalkan user: GIS tidak mengirim credential.
    // Kembali ke idle dengan tenang, tanpa pesan error.
    if (!credential) {
      exchangingRef.current = false;
      setIsExchanging(false);
      return;
    }
    if (exchangingRef.current) return;
    const signup = mode === 'auth' && variant === 'signup';
    if (signup && !signupConsent) return;
    exchangingRef.current = true;
    setIsExchanging(true);
    setErrorMessage(null);
    try {
      const isLinkMode = mode === 'link';
      const endpoint = isLinkMode
        ? '/api/proxy/auth/google/link'
        : '/api/auth/login';
      const resp = await fetch(endpoint, {
        method: 'POST',
        credentials: 'same-origin',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          id_token: credential,
          ...(!isLinkMode && { signup }),
          ...(signup && { tos_accepted: true, age_confirmed: true }),
        }),
      });
      const json = await resp.json().catch(() => ({
        success: false,
        message: '',
      }));

      if (!resp.ok || json?.success === false) {
        const message = loginFailureMessage(resp.status, json);
        setErrorMessage(message);
        toast.error(message);
        return;
      }

      const payload = json?.data ?? json;
      if (isLinkMode) {
        const linkedEmail =
          typeof payload?.email === 'string' && payload.email.trim()
            ? payload.email.trim()
            : undefined;
        toast.success(
          linkedEmail
            ? `Akun Google (${linkedEmail}) berhasil ditautkan!`
            : 'Akun Google berhasil ditautkan!',
        );
        onLinked?.(linkedEmail);
        return;
      }

      let resolvedUser = payload?.user ?? payload;
      const isNewAccount = Boolean(payload?.new_account);

      // Bila akun Google baru dibuat dari halaman Daftar dengan peran Author,
      // sinkronkan peran ke server sebelum masuk onboarding.
      if (
        isNewAccount &&
        preferredRole === 'author' &&
        resolvedUser?.role !== 'author'
      ) {
        resolvedUser = await promoteNewGoogleAccountToAuthor(resolvedUser);
      }

      setUser(resolvedUser);
      const targetMode: 'reader' | 'author' =
        resolvedUser?.role === 'author' ? 'author' : 'reader';
      setActiveMode(targetMode);

      const safeNext =
        nextPath !== undefined
          ? resolveSafeNextPath(nextPath)
          : readSafeNextPathFromLocation();
      if (isNewAccount) {
        toast.success(
          'Akun Google berhasil dibuat! Selamat datang di Altverse.',
        );
        router.push(safeNext ?? '/onboarding');
        router.refresh?.();
        return;
      }

      toast.success(
        `Selamat datang kembali, ${resolvedUser?.display_name || resolvedUser?.name || resolvedUser?.username || 'Sobat Altverse'}!`,
      );
      router.push(
        safeNext ?? (targetMode === 'author' ? '/author/dashboard' : '/'),
      );
      router.refresh?.();
    } catch {
      const message =
        'Gagal menghubungi server autentikasi. Periksa koneksi internet Anda, lalu coba lagi.';
      setErrorMessage(message);
      toast.error(message);
    } finally {
      exchangingRef.current = false;
      setIsExchanging(false);
    }
  }

  // Ref selalu menunjuk handler terbaru supaya callback stabil meski
  // user mengganti role pilihan di halaman Daftar atau mengubah tema.
  credentialHandlerRef.current = (response) => {
    void exchangeCredential(response?.credential);
  };

  function activateGis() {
    const attempt = ++attemptRef.current;
    setStatus('loading');
    setErrorMessage(null);
    loadGisScript()
      .then((id) => {
        if (attempt !== attemptRef.current) return;
        if (initializedAccountsId !== id || initializedClientId !== clientId) {
          id.initialize({
            client_id: clientId,
            callback: (response) => {
              activeCredentialHandler?.(response);
            },
            ux_mode: 'popup',
            auto_select: false,
            itp_support: true,
          });
          initializedAccountsId = id;
          initializedClientId = clientId;
        }
        const container = buttonRef.current;
        if (container) {
          // Lebar mengikuti slot tombol form (GIS membatasi 200..400 px).
          const slotWidth = slotRef.current?.clientWidth ?? 0;
          const width = Math.min(400, Math.max(200, slotWidth || 320));
          container.innerHTML = '';
          id.renderButton(container, {
            theme: tokens.isDark ? 'filled_black' : 'outline',
            size: 'large',
            shape: 'pill',
            text: buttonText,
            logo_alignment: 'left',
            width,
          });
        }
        setStatus('ready');
      })
      .catch(() => {
        if (attempt !== attemptRef.current) return;
        setStatus('error');
      });
  }

  useEffect(() => {
    if (!clientId) return;
    const forwardCredential = (response: GisCredentialResponse) => {
      credentialHandlerRef.current(response);
    };
    activeCredentialHandler = forwardCredential;
    return () => {
      if (activeCredentialHandler === forwardCredential) {
        activeCredentialHandler = null;
      }
    };
  }, [clientId]);

  useEffect(() => {
    if (!clientId) return;
    activateGis();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [clientId, tokens.isDark, buttonText]);

  if (!clientId) return null;

  const showButton = status === 'ready' && !isExchanging;
  const actionLabel =
    mode === 'link'
      ? 'tautan'
      : variant === 'signup'
        ? 'daftar'
        : 'login';
  const placeholderText = isExchanging
    ? `Memproses ${actionLabel} Google...`
    : `Memuat ${actionLabel} Google...`;

  return (
    <div
      ref={slotRef}
      className="pt-2 border-t"
      style={{ borderColor: tokens.border }}
    >
      <div className="space-y-2">
        <div
          className={status === 'error' ? 'hidden' : 'relative min-h-[44px]'}
        >
          {/* Kontainer GIS dirender penuh (tanpa display: none) agar iframe
              Google tetap terukur dan callback popup/FedCM berjalan stabil. */}
          <div
            ref={buttonRef}
            className={
              showButton
                ? 'flex justify-center'
                : 'flex justify-center opacity-0 pointer-events-none select-none'
            }
            aria-hidden={!showButton}
          />
          {!showButton && (
            <div
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
              }}
              className="absolute inset-0 w-full py-2.5 px-4 rounded-xl border text-xs font-bold flex items-center justify-center gap-2"
              aria-live="polite"
            >
              <span>{placeholderText}</span>
            </div>
          )}
        </div>
        {status === 'error' && (
          <div className="space-y-2" role="alert">
            <p
              className="text-xs leading-relaxed"
              style={{ color: tokens.danger }}
            >
              Gagal memuat login Google. Periksa koneksi internet Anda, lalu
              coba lagi. Login dengan email dan password tetap bisa dipakai.
            </p>
            <button
              type="button"
              onClick={activateGis}
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
              }}
              className="w-full py-2.5 px-4 rounded-xl border text-xs font-bold flex items-center justify-center gap-2 hover:opacity-90 transition cursor-pointer"
            >
              <span>Coba lagi</span>
            </button>
          </div>
        )}
        {errorMessage && status !== 'error' && (
          <p
            className="text-xs leading-relaxed"
            style={{ color: tokens.danger }}
            role="alert"
          >
            {errorMessage}
          </p>
        )}
      </div>
    </div>
  );
}
