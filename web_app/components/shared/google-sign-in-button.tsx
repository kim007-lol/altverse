'use client';

import { useEffect, useRef, useState } from 'react';
import { useRouter } from 'next/navigation';
import { toast } from 'sonner';
import { useAuthStore } from '@/lib/auth-store';
import { useThemeStore } from '@/lib/theme-store';
import { useTranslation } from '@/lib/use-translation';

/**
 * Google sign-in / sign-up button for web readers and authors.
 *
 * Flow: Google Identity Services (GIS) opens a popup, receives an ID token (JWT),
 * and posts it to same-origin BFF /api/auth/login. The BFF forwards it to backend
 * /auth/google, stores the session in an HttpOnly cookie, and rejects admin accounts.
 * No client secret or token is exposed to browser storage.
 */

export interface GoogleAuthConfig {
  enabled?: boolean;
  /** True when the web ID-token flow is enabled and a WEB OAuth client id is configured. */
  web_enabled?: boolean;
  /** Legacy code flow. Never used as a gate for this button. */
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

let gisScriptPromise: Promise<GisAccountsId> | null = null;
let initializedAccountsId: GisAccountsId | null = null;
let initializedClientId: string | null = null;
let activeCredentialHandler:
  | ((response: GisCredentialResponse) => void)
  | null = null;

/**
 * Validate internal redirect target (?next=...) to prevent open redirects.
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
 * Determine which web client id can be used. Primary gate: web_enabled === true.
 * Legacy fallback when web_enabled is omitted: enabled === true and non-empty client_id.
 */
export function resolveWebClientId(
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
    return Promise.reject(new Error('GIS is only available in the browser'));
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
        gisScriptPromise = null;
        script.remove();
        reject(new Error('Failed to load Google script'));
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

interface GoogleFailureStrings {
  googleEmailRequiresPasswordFallback: string;
  googleServerError: string;
  googleSigninFailed: string;
}

/**
 * User-visible Google sign-in failure message. Prioritizes actionable backend
 * messages (such as email_requires_password).
 */
function loginFailureMessage(
  status: number,
  json: Record<string, unknown> | null | undefined,
  strings: GoogleFailureStrings,
): string {
  const backendMessage =
    typeof json?.message === 'string' ? json.message.trim() : '';
  const sentinel =
    json?.code === 'email_requires_password' ||
    json?.error === 'email_requires_password';
  if (status === 403 || sentinel) {
    return backendMessage || strings.googleEmailRequiresPasswordFallback;
  }
  if (backendMessage) return backendMessage;
  if (status >= 500) return strings.googleServerError;
  return strings.googleSigninFailed;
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
  locale: string,
): Promise<GoogleUserRecord> {
  try {
    const resp = await fetch('/api/auth/switch-role', {
      method: 'POST',
      credentials: 'same-origin',
      headers: {
        'Content-Type': 'application/json',
        'Accept-Language': locale,
      },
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
    // Continue onboarding if role switch fails transiently.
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
  const { locale, t, tr } = useTranslation();

  const clientId = resolveWebClientId(config);
  const buttonText = VARIANT_TEXT_MAP[variant] ?? 'signin_with';

  const [status, setStatus] = useState<GisStatus>('loading');
  const [isExchanging, setIsExchanging] = useState(false);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);
  const [needsSignupRedirect, setNeedsSignupRedirect] = useState(false);

  const slotRef = useRef<HTMLDivElement>(null);
  const buttonRef = useRef<HTMLDivElement>(null);
  const exchangingRef = useRef(false);
  const attemptRef = useRef(0);
  const credentialHandlerRef = useRef<
    (response: GisCredentialResponse) => void
  >(() => {});

  async function exchangeCredential(credential: string | undefined) {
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
    setNeedsSignupRedirect(false);
    try {
      const isLinkMode = mode === 'link';
      const endpoint = isLinkMode
        ? '/api/proxy/auth/google/link'
        : '/api/auth/login';
      const resp = await fetch(endpoint, {
        method: 'POST',
        credentials: 'same-origin',
        headers: {
          'Content-Type': 'application/json',
          'Accept-Language': locale,
        },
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
        const message = loginFailureMessage(resp.status, json, t.auth);
        const signupRequired =
          !isLinkMode &&
          !signup &&
          resp.status === 403 &&
          (json?.code === 'signup_required' ||
            json?.error === 'signup_required' ||
            /belum terdaftar|not registered/i.test(message));
        setNeedsSignupRedirect(signupRequired);
        setErrorMessage(message);
        toast.error(message);
        return;
      }

      const payload = json?.data ?? json;
      if (isLinkMode) {
        const linkedEmail =
          typeof payload?.email === 'string' ? payload.email : undefined;
        toast.success(
          typeof json?.message === 'string' && json.message.trim()
            ? json.message
            : t.auth.googleLinkedToast,
        );
        onLinked?.(linkedEmail);
        return;
      }

      let user = (payload?.user ?? payload) as GoogleUserRecord | undefined;
      if (!user || typeof user !== 'object') {
        const message = t.auth.googleProfileProcessError;
        setErrorMessage(message);
        toast.error(message);
        return;
      }

      const isNewAccount = Boolean(payload?.new_account ?? json?.new_account);
      if (isNewAccount && preferredRole === 'author') {
        user = await promoteNewGoogleAccountToAuthor(user, locale);
      }

      setUser(user as any);
      const role = user.role === 'author' ? 'author' : 'reader';
      setActiveMode(role);

      const displayName =
        (typeof user.display_name === 'string' && user.display_name.trim()) ||
        (typeof user.name === 'string' && user.name.trim()) ||
        (typeof user.username === 'string' && user.username.trim()) ||
        tr('there', 'Kamu');
      toast.success(
        isNewAccount
          ? `${t.auth.googleNewAccountToastPrefix} ${displayName}!`
          : `${t.auth.googleWelcomeBackToastPrefix} ${displayName}!`,
      );

      const safeNext =
        nextPath === undefined
          ? readSafeNextPathFromLocation()
          : resolveSafeNextPath(nextPath);
      const target =
        safeNext ??
        (isNewAccount
          ? '/onboarding'
          : role === 'author'
            ? '/author/dashboard'
            : '/');
      router.replace(target);
      router.refresh();
    } catch {
      const message = t.auth.googleNetworkError;
      setErrorMessage(message);
      toast.error(message);
    } finally {
      exchangingRef.current = false;
      setIsExchanging(false);
    }
  }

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
      ? t.auth.googleActionLink
      : variant === 'signup'
        ? t.auth.googleActionSignup
        : t.auth.googleActionSignin;
  const placeholderText = isExchanging
    ? `${t.auth.googleProcessingPrefix} ${actionLabel}...`
    : `${t.auth.googleLoadingPrefix} ${actionLabel}...`;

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
              {t.auth.googleLoadErrorText}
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
              <span>{t.auth.retryBtn}</span>
            </button>
          </div>
        )}
        {errorMessage && status !== 'error' && (
          <div className="space-y-2" role="alert">
            <p className="text-xs leading-relaxed" style={{ color: tokens.danger }}>
              {errorMessage}
            </p>
            {needsSignupRedirect && (
              <button
                type="button"
                onClick={() => {
                  const safeNext =
                    nextPath === undefined
                      ? readSafeNextPathFromLocation()
                      : resolveSafeNextPath(nextPath);
                  router.push(
                    safeNext
                      ? `/register?next=${encodeURIComponent(safeNext)}`
                      : '/register',
                  );
                }}
                style={{
                  backgroundColor: tokens.surfaceAlt,
                  borderColor: tokens.accent,
                  color: tokens.accent,
                }}
                className="w-full py-2 px-3 rounded-xl border text-xs font-extrabold hover:opacity-90 transition cursor-pointer"
              >
                {t.auth.googleGoToSignupCta}
              </button>
            )}
          </div>
        )}
      </div>
    </div>
  );
}
