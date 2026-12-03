'use client';

import React, { useEffect, useRef, useState } from 'react';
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
import { useTranslation } from '@/lib/use-translation';
import { LanguageSwitcher } from '@/components/shared/language-switcher';
import GoogleSignInButton, {
  readSafeNextPathFromLocation,
  resolveWebClientId,
  type GoogleAuthConfig,
} from '@/components/shared/google-sign-in-button';

// Match backend rules (dto RegisterRequest: name 2..100, username omitempty 3..50, password min=8).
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

interface ValidationMessages {
  nameRequiredError: string;
  nameMinErrorPrefix: string;
  nameMaxErrorPrefix: string;
  usernameMinErrorPrefix: string;
  usernameMaxErrorPrefix: string;
  emailRequiredError: string;
  invalidEmailFormatError: string;
  passwordMinErrorPrefix: string;
  charsSuffix: string;
}

const DEFAULT_VALIDATION_MESSAGES: ValidationMessages = {
  nameRequiredError: 'Name is required',
  nameMinErrorPrefix: 'Name must be at least',
  nameMaxErrorPrefix: 'Name must be at most',
  usernameMinErrorPrefix: 'Username must be at least',
  usernameMaxErrorPrefix: 'Username must be at most',
  emailRequiredError: 'Email is required.',
  invalidEmailFormatError: 'Invalid email format',
  passwordMinErrorPrefix: 'Password must be at least',
  charsSuffix: 'characters',
};

function validateFieldValue(
  field: 'name' | 'username' | 'email' | 'password',
  value: string,
  messages: ValidationMessages = DEFAULT_VALIDATION_MESSAGES,
): string | undefined {
  if (field === 'name') {
    const trimmed = value.trim();
    if (!trimmed) return messages.nameRequiredError;
    if (trimmed.length < MIN_NAME_LENGTH) {
      return `${messages.nameMinErrorPrefix} ${MIN_NAME_LENGTH} ${messages.charsSuffix}`;
    }
    if (trimmed.length > MAX_NAME_LENGTH) {
      return `${messages.nameMaxErrorPrefix} ${MAX_NAME_LENGTH} ${messages.charsSuffix}`;
    }
    return undefined;
  }
  if (field === 'username') {
    const trimmed = value.trim();
    if (!trimmed) return undefined;
    if (trimmed.length < MIN_USERNAME_LENGTH) {
      return `${messages.usernameMinErrorPrefix} ${MIN_USERNAME_LENGTH} ${messages.charsSuffix}`;
    }
    if (trimmed.length > MAX_USERNAME_LENGTH) {
      return `${messages.usernameMaxErrorPrefix} ${MAX_USERNAME_LENGTH} ${messages.charsSuffix}`;
    }
    return undefined;
  }
  if (field === 'email') {
    if (!value.trim()) return messages.emailRequiredError;
    return EMAIL_REGEX.test(value.trim())
      ? undefined
      : messages.invalidEmailFormatError;
  }
  return value.length >= MIN_PASSWORD_LENGTH
    ? undefined
    : `${messages.passwordMinErrorPrefix} ${MIN_PASSWORD_LENGTH} ${messages.charsSuffix}`;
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

// Backend returns errors as a map of field -> list of messages (422).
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
  const { locale, t } = useTranslation();

  const [name, setName] = useState('');
  const [username, setUsername] = useState('');
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [role, setRole] = useState<'reader' | 'author'>('reader');
  const [honeypot, setHoneypot] = useState('');
  const [showPass, setShowPass] = useState(false);
  const [signupConsent, setSignupConsent] = useState(false);
  const consentRef = useRef<HTMLInputElement>(null);
  const [consentError, setConsentError] = useState(false);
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
      [field]: validateFieldValue(field, value, t.auth),
    }));
  };

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (isSubmitting) return;
    if (!signupConsent) {
      setConsentError(true);
      consentRef.current?.focus();
      return;
    }
    const nextErrors: FieldErrors = {
      name: validateFieldValue('name', name, t.auth),
      username: validateFieldValue('username', username, t.auth),
      email: validateFieldValue('email', email, t.auth),
      password: validateFieldValue('password', password, t.auth),
    };
    setErrors(nextErrors);
    if (
      nextErrors.name ||
      nextErrors.username ||
      nextErrors.email ||
      nextErrors.password
    ) {
      toast.error(t.auth.checkFormFieldsToast);
      return;
    }

    setIsSubmitting(true);
    try {
      const resp = await fetch('/api/auth/register', {
        method: 'POST',
        credentials: 'same-origin',
        headers: {
          'Content-Type': 'application/json',
          'Accept-Language': locale,
        },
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
        message: t.auth.processRegisterError,
      }));

      if (!resp.ok || json?.success === false) {
        const mapped = mapBackendErrors(json?.errors);
        if (mapped.name || mapped.username || mapped.email || mapped.password) {
          setErrors(mapped);
        }
        toast.error(json?.message || t.auth.registerFailedError);
        return;
      }

      const user = json?.data?.user ?? json?.data;
      if (user) {
        setUser(user);
        setActiveMode(role);
      }
      toast.success(t.auth.accountCreatedWelcomeToast);
      const nextPath = readSafeNextPathFromLocation();
      router.push(nextPath ?? '/onboarding');
      router.refresh();
    } catch {
      toast.error(t.auth.registerServerNetworkError);
    } finally {
      setIsSubmitting(false);
    }
  };

  return (
    <div className="min-h-dvh flex flex-col justify-center items-center px-4 py-10">
      <div className="w-full max-w-lg space-y-5">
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
              <span>{t.auth.antiBotProtected}</span>
            </span>
          </div>
        </div>

        <div className="pop-card p-6 sm:p-8 space-y-6 shadow-lg">
          <div className="space-y-1.5 text-center">
            <h1 className="font-display text-2xl font-extrabold tracking-tight">
              {t.auth.registerTitle}
            </h1>
            <p style={{ color: tokens.textSecondary }} className="text-xs">
              {t.auth.registerSubtitle}
            </p>
          </div>

          {/* Initial Role Selection */}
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
              <div className="text-xs font-extrabold">
                {t.auth.readerModeTitle}
              </div>
              <div className="text-[11px] opacity-80">
                {t.auth.readerModeDesc}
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
              <div className="text-xs font-extrabold">
                {t.auth.authorModeTitle}
              </div>
              <div className="text-[11px] opacity-80">
                {t.auth.authorModeDesc}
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
                <label className="block text-xs font-bold">
                  {t.auth.displayNameLabel}
                </label>
                <input
                  type="text"
                  required
                  placeholder={t.auth.displayNamePlaceholder}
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
                <label className="block text-xs font-bold">
                  {t.auth.usernameLabel}
                </label>
                <input
                  type="text"
                  placeholder={t.auth.usernamePlaceholder}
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
              <label className="block text-xs font-bold">
                {t.auth.emailLabel}
              </label>
              <input
                type="email"
                required
                placeholder={t.auth.emailPlaceholder}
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
                {t.auth.passwordMinLabelPrefix} {MIN_PASSWORD_LENGTH}{' '}
                {t.auth.charsSuffix})
              </label>
              <div className="relative">
                <input
                  type={showPass ? 'text' : 'password'}
                  required
                  minLength={MIN_PASSWORD_LENGTH}
                  placeholder={`${t.auth.passwordMinPlaceholderPrefix} ${MIN_PASSWORD_LENGTH} ${t.auth.charsSuffix}`}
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
                ref={consentRef}
                type="checkbox"
                required
                checked={signupConsent}
                onChange={(event) => {
                  setSignupConsent(event.target.checked);
                  setConsentError(false);
                }}
                aria-describedby="signup-consent-help"
                aria-invalid={consentError}
                className="mt-0.5"
              />
              <div>
                <label htmlFor="signup-consent">{t.auth.consentLabel}</label>
                <div className="mt-1 flex flex-wrap gap-x-3">
                  <Link
                    href="/terms"
                    target="_blank"
                    rel="noopener noreferrer"
                    className="underline"
                  >
                    {t.auth.termsLink}
                  </Link>
                  <Link
                    href="/eula"
                    target="_blank"
                    rel="noopener noreferrer"
                    className="underline"
                  >
                    {t.auth.eulaLink}
                  </Link>
                </div>
              </div>
            </div>
            <p
              id="signup-consent-help"
              role={consentError ? 'alert' : undefined}
              style={{
                color: consentError ? tokens.danger : tokens.textSecondary,
              }}
              className="text-xs leading-relaxed"
            >
              {t.auth.consentRequiredHelp}
            </p>

            <button
              type="submit"
              disabled={isSubmitting || !signupConsent}
              className="pop-btn-primary w-full py-3 text-sm flex items-center justify-center gap-2 cursor-pointer disabled:opacity-60 disabled:cursor-not-allowed"
            >
              <UserPlus className="w-4 h-4" />
              <span>
                {isSubmitting
                  ? t.auth.registeringAccount
                  : `${t.auth.registerAsPrefix} ${role === 'author' ? 'Author' : 'Reader'}`}
              </span>
            </button>
          </form>

          {resolveWebClientId(googleConfig) &&
            (signupConsent ? (
              <GoogleSignInButton
                config={googleConfig}
                variant="signup"
                signupConsent={signupConsent}
                preferredRole={role}
              />
            ) : (
              <div
                className="pt-2 border-t space-y-2"
                style={{ borderColor: tokens.border }}
              >
                <button
                  type="button"
                  onClick={() => {
                    setConsentError(true);
                    consentRef.current?.scrollIntoView?.({
                      behavior: 'smooth',
                      block: 'center',
                    });
                    consentRef.current?.focus();
                  }}
                  style={{
                    backgroundColor: tokens.surfaceAlt,
                    borderColor: tokens.border,
                    color: tokens.textPrimary,
                  }}
                  className="w-full py-2.5 px-4 rounded-xl border text-xs font-extrabold flex items-center justify-center gap-2 hover:opacity-90 transition cursor-pointer"
                >
                  <span className="font-black text-sm">G</span>
                  <span>{t.auth.googleConsentGateBtn}</span>
                </button>
                <p
                  style={{
                    color: consentError ? tokens.danger : tokens.textSecondary,
                  }}
                  className="text-[11px] text-center leading-relaxed"
                >
                  {t.auth.googleConsentGateHint}
                </p>
              </div>
            ))}

          <div
            style={{ borderColor: tokens.border, color: tokens.textSecondary }}
            className="pt-4 border-t text-center text-xs space-y-2"
          >
            <div>
              {t.auth.alreadyHaveAccount}{' '}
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
                {t.auth.signInHereLink}
              </Link>
            </div>
            <div className="pt-1 text-[11px] text-[#8E8EA6]">
              {t.auth.registerLegalPrefix}
              <Link href="/privacy" className="underline hover:text-white">
                {t.auth.privacyPolicyLink}
              </Link>
              .
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}
