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
import { useTranslation } from '@/lib/use-translation';
import { LanguageSwitcher } from '@/components/shared/language-switcher';
import GoogleSignInButton, {
  readSafeNextPathFromLocation,
  type GoogleAuthConfig,
} from '@/components/shared/google-sign-in-button';

type ForgotStatus = 'idle' | 'loading' | 'sent' | 'error';

interface ForgotErrorStrings {
  forgotRateLimitError: string;
  forgotInvalidEmailError: string;
  forgotServerError: string;
  forgotGenericError: string;
}

/**
 * Failure message when sending a password reset link. The proxy forwards the
 * backend status and message as-is so actionable messages (e.g. 503 SMTP not
 * configured or 429 rate limit) are prioritized.
 */
function forgotFailureMessage(
  status: number,
  json: any,
  strings: ForgotErrorStrings,
): string {
  const backendMessage =
    typeof json?.message === 'string' ? json.message.trim() : '';
  if (
    backendMessage &&
    backendMessage !== 'Validation failed' &&
    backendMessage !== 'Bad Request'
  ) {
    return backendMessage;
  }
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
    return strings.forgotRateLimitError;
  }
  if (status === 422) {
    return strings.forgotInvalidEmailError;
  }
  if (status >= 500) {
    return strings.forgotServerError;
  }
  return strings.forgotGenericError;
}

export default function LoginPage() {
  const router = useRouter();
  const { setUser, setActiveMode } = useAuthStore();
  const tokens = useThemeStore((s) => s.tokens);
  const { locale, t } = useTranslation();

  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [honeypot, setHoneypot] = useState('');
  const [showPass, setShowPass] = useState(false);
  const [showForgotModal, setShowForgotModal] = useState(false);
  const [adminPortalNotice, setAdminPortalNotice] = useState(false);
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
      setForgotMessage(t.auth.emailRequiredError);
      return;
    }

    forgotSubmittingRef.current = true;
    setForgotStatus('loading');
    setForgotMessage('');
    try {
      const resp = await fetch('/api/proxy/auth/forgot-password', {
        method: 'POST',
        credentials: 'same-origin',
        headers: {
          'Content-Type': 'application/json',
          'Accept-Language': locale,
        },
        body: JSON.stringify({ email: trimmedEmail }),
      });
      const json = await resp.json().catch(() => ({
        success: false,
        message: '',
      }));

      if (!resp.ok || json?.success === false) {
        setForgotStatus('error');
        setForgotMessage(forgotFailureMessage(resp.status, json, t.auth));
        return;
      }

      // Uniform backend response for registered and unregistered emails
      // (anti-enumeration); display as-is so registration status is never leaked.
      const message =
        typeof json?.message === 'string' && json.message.trim()
          ? json.message.trim()
          : t.auth.forgotSuccessUniform;
      setForgotMessage(message);
      setForgotStatus('sent');
    } catch {
      setForgotStatus('error');
      setForgotMessage(t.auth.forgotNetworkError);
    } finally {
      forgotSubmittingRef.current = false;
    }
  };

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!email.trim() || !password) {
      toast.error(t.auth.emailPasswordRequiredToast);
      return;
    }

    setIsSubmitting(true);
    try {
      const resp = await fetch('/api/auth/login', {
        method: 'POST',
        credentials: 'same-origin',
        headers: {
          'Content-Type': 'application/json',
          'Accept-Language': locale,
        },
        body: JSON.stringify({
          email: email.trim(),
          password,
          _hp: honeypot,
        }),
      });
      const json = await resp.json().catch(() => ({
        success: false,
        message: t.auth.readLoginResponseError,
      }));

      if (!resp.ok || json?.success === false) {
        const errMsg = json?.message || t.auth.invalidCredentialsError;
        if (/administrator|web admin/i.test(String(errMsg))) {
          setAdminPortalNotice(true);
        } else {
          setAdminPortalNotice(false);
        }
        toast.error(errMsg);
        return;
      }
      setAdminPortalNotice(false);

      const user = json?.data?.user ?? json?.data;
      setUser(user);
      const targetMode = user?.role === 'author' ? 'author' : 'reader';
      setActiveMode(targetMode);
      toast.success(
        `${t.auth.welcomeBackToastPrefix} ${user?.display_name || user?.name || user?.username || 'AltVerse Reader'}!`,
      );
      const nextPath = readSafeNextPathFromLocation();
      router.push(
        nextPath ?? (targetMode === 'author' ? '/author/dashboard' : '/'),
      );
      router.refresh();
    } catch {
      toast.error(t.auth.authServerNetworkError);
    } finally {
      setIsSubmitting(false);
    }
  };

  return (
    <div className="min-h-dvh flex flex-col justify-center items-center px-4 py-10">
      <div className="w-full max-w-md space-y-6">
        <div className="flex items-center justify-between gap-2">
          <Link
            href="/"
            style={{ color: tokens.textSecondary }}
            className="inline-flex items-center gap-2 text-xs font-bold hover:underline"
          >
            <ArrowLeft className="w-4 h-4" />
            <span>{t.auth.backToHome}</span>
          </Link>
          <div className="flex items-center gap-2">
            <LanguageSwitcher variant="compact" />
            <span
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
                color: tokens.accent,
              }}
              className="px-2.5 py-1 rounded-full border text-[11px] font-bold inline-flex items-center gap-1"
            >
              <ShieldCheck className="w-3.5 h-3.5" />
              <span>{t.auth.httpOnlyProtected}</span>
            </span>
          </div>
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
              {t.auth.loginTitle}
            </h1>
            <p style={{ color: tokens.textSecondary }} className="text-xs">
              {t.auth.loginSubtitle}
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
              <label className="block text-xs font-bold">
                {t.auth.emailLabel}
              </label>
              <input
                type="email"
                required
                placeholder={t.auth.emailPlaceholder}
                value={email}
                onChange={(e) => setEmail(e.target.value)}
                className="pop-input w-full text-sm"
              />
            </div>

            <div className="space-y-1.5">
              <div className="flex items-center justify-between">
                <label className="block text-xs font-bold">
                  {t.auth.passwordLabel}
                </label>
                <button
                  type="button"
                  onClick={openForgotModal}
                  style={{ color: tokens.accent }}
                  className="text-xs hover:underline cursor-pointer"
                >
                  {t.auth.forgotPasswordBtn}
                </button>
              </div>
              <div className="relative">
                <input
                  type={showPass ? 'text' : 'password'}
                  required
                  placeholder={t.auth.passwordPlaceholder}
                  value={password}
                  onChange={(e) => setPassword(e.target.value)}
                  className="pop-input w-full text-sm pr-10"
                />
                <button
                  type="button"
                  onClick={() => setShowPass((v) => !v)}
                  style={{ color: tokens.textSecondary }}
                  className="absolute right-3 top-1/2 -translate-y-1/2 cursor-pointer"
                  aria-label={
                    showPass ? t.auth.hidePasswordAria : t.auth.showPasswordAria
                  }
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
              <span>
                {isSubmitting ? t.auth.processing : t.auth.signInNowBtn}
              </span>
            </button>

            {adminPortalNotice && (
              <div
                role="alert"
                style={{
                  backgroundColor: tokens.surfaceAlt,
                  borderColor: tokens.accent,
                }}
                className="rounded-xl border p-3.5 text-xs space-y-2"
              >
                <p className="font-bold">
                  {locale === 'id'
                    ? 'Akun administrator masuk melalui Portal Web Admin.'
                    : 'Administrator accounts sign in via the Web Admin Portal.'}
                </p>
                <a
                  href={
                    process.env.NEXT_PUBLIC_ADMIN_URL ||
                    'https://admin.altverse.web.id/login'
                  }
                  style={{ color: tokens.accent }}
                  className="inline-flex items-center gap-1 font-extrabold underline"
                >
                  {locale === 'id'
                    ? 'Buka Portal Web Admin (admin.altverse.web.id)'
                    : 'Open Web Admin Portal (admin.altverse.web.id)'}
                </a>
              </div>
            )}
          </form>

          <GoogleSignInButton config={googleConfig} />

          <div
            style={{ borderColor: tokens.border, color: tokens.textSecondary }}
            className="pt-4 border-t text-center text-xs space-y-2"
          >
            <div>
              {t.auth.noAccountYet}{' '}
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
                {t.auth.signUpFreeLink}
              </Link>
            </div>
            <div className="pt-2 text-[11px] text-[#8E8EA6]">
              {t.auth.loginLegalPrefix}
              <Link href="/privacy" className="underline hover:text-white">
                {t.auth.privacyPolicyLink}
              </Link>
              {t.auth.loginLegalMid}
              <Link href="/terms" className="underline">
                {t.auth.termsLink}
              </Link>
              {t.auth.andText}
              <Link href="/eula" className="underline">
                {t.auth.eulaLink}
              </Link>
              .
            </div>
          </div>
        </div>
      </div>

      {showForgotModal && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60 backdrop-blur-sm animate-fade-in">
          <div
            role="dialog"
            aria-modal="true"
            aria-label={t.auth.resetPasswordTitle}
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
              {forgotStatus === 'sent'
                ? t.auth.checkYourEmailTitle
                : t.auth.resetPasswordTitle}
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
                  {t.auth.forgotSpamHint}
                </p>
                <button
                  type="button"
                  onClick={closeForgotModal}
                  className="pop-btn-primary w-full py-2 text-xs cursor-pointer"
                >
                  {t.auth.closeBtn}
                </button>
              </div>
            ) : (
              <form onSubmit={handleForgotSubmit} className="space-y-4">
                <p
                  style={{ color: tokens.textSecondary }}
                  className="text-xs leading-relaxed"
                >
                  {t.auth.forgotPromptDesc}
                </p>
                <div className="space-y-1.5 text-left">
                  <label className="block text-xs font-bold">
                    {t.auth.emailLabel}
                  </label>
                  <input
                    type="email"
                    required
                    placeholder={t.auth.emailPlaceholder}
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
                      ? t.auth.sending
                      : t.auth.sendResetLinkBtn}
                  </span>
                </button>
                <button
                  type="button"
                  onClick={closeForgotModal}
                  style={{ color: tokens.textSecondary }}
                  className="text-xs hover:underline cursor-pointer"
                >
                  {t.auth.closeBtn}
                </button>
              </form>
            )}
          </div>
        </div>
      )}
    </div>
  );
}
