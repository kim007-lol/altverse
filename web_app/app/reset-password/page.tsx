"use client";

import React, { Suspense, useEffect, useRef, useState } from "react";
import Link from "next/link";
import { useRouter, useSearchParams } from "next/navigation";
import {
  ArrowLeft,
  CheckCircle2,
  Eye,
  EyeOff,
  KeyRound,
  MailWarning,
  ShieldCheck,
} from "lucide-react";
import { toast } from "sonner";
import { useThemeStore } from "@/lib/theme-store";
import { useTranslation } from "@/lib/use-translation";
import { LanguageSwitcher } from "@/components/shared/language-switcher";

type ResetStatus = "checking" | "invalid" | "form" | "submitting" | "success";

interface ResetErrorStrings {
  resetInvalidLinkMessage: string;
  passwordMinErrorPrefix: string;
  charsSuffix: string;
  resetRateLimitError: string;
  forgotServerError: string;
  resetGenericError: string;
}

/**
 * Password reset failure message. The proxy forwards backend status and message
 * as-is so actionable responses (400 expired link, 422 short password, 429 rate
 * limit) are prioritized.
 */
function resetFailureMessage(
  status: number,
  json: any,
  strings: ResetErrorStrings
): string {
  const backendMessage =
    typeof json?.message === "string" ? json.message.trim() : "";
  if (
    backendMessage &&
    backendMessage !== "Validation failed" &&
    backendMessage !== "Bad Request"
  ) {
    return backendMessage;
  }
  if (status === 400) return strings.resetInvalidLinkMessage;
  if (status === 422) {
    return `${strings.passwordMinErrorPrefix} 8 ${strings.charsSuffix}.`;
  }
  if (status === 429) {
    return strings.resetRateLimitError;
  }
  if (status >= 500) return strings.forgotServerError;
  return strings.resetGenericError;
}

function ResetPasswordForm() {
  const router = useRouter();
  const searchParams = useSearchParams();
  const tokens = useThemeStore((s) => s.tokens);
  const { locale, t } = useTranslation();
  // Token is read strictly from the URL and kept in memory only; never written
  // to any browser storage.
  const token = (searchParams.get("token") ?? "").trim();

  const [status, setStatus] = useState<ResetStatus>("checking");
  const [invalidReason, setInvalidReason] = useState<"token" | "network">("token");
  const [password, setPassword] = useState("");
  const [confirmPassword, setConfirmPassword] = useState("");
  const [showPass, setShowPass] = useState(false);
  const [showConfirm, setShowConfirm] = useState(false);
  const [formError, setFormError] = useState("");
  const [successMessage, setSuccessMessage] = useState("");
  const submittingRef = useRef(false);

  function validateToken() {
    if (!token) {
      setInvalidReason("token");
      setStatus("invalid");
      return;
    }
    setStatus("checking");
    fetch(
      `/api/proxy/auth/reset-password/validate?token=${encodeURIComponent(token)}`,
      {
        method: "GET",
        credentials: "same-origin",
        headers: { "Accept-Language": locale },
      }
    )
      .then(async (resp) => {
        const json = await resp.json().catch(() => null);
        if (resp.ok && json?.success !== false && json?.data?.valid === true) {
          setStatus("form");
        } else {
          setInvalidReason("token");
          setStatus("invalid");
        }
      })
      .catch(() => {
        setInvalidReason("network");
        setStatus("invalid");
      });
  }

  useEffect(() => {
    validateToken();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [token]);

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (submittingRef.current) return;
    if (password.length < 8) {
      setFormError(`${t.auth.passwordMinErrorPrefix} 8 ${t.auth.charsSuffix}.`);
      return;
    }
    if (password !== confirmPassword) {
      setFormError(t.auth.resetConfirmMismatchError);
      return;
    }

    submittingRef.current = true;
    setFormError("");
    setStatus("submitting");
    try {
      const resp = await fetch("/api/proxy/auth/reset-password", {
        method: "POST",
        credentials: "same-origin",
        headers: {
          "Content-Type": "application/json",
          "Accept-Language": locale,
        },
        body: JSON.stringify({ token, password }),
      });
      const json = await resp.json().catch(() => ({
        success: false,
        message: "",
      }));

      if (!resp.ok || json?.success === false) {
        setFormError(resetFailureMessage(resp.status, json, t.auth));
        setStatus("form");
        return;
      }

      const message =
        typeof json?.message === "string" && json.message.trim()
          ? json.message.trim()
          : t.auth.resetSuccessMessage;
      setSuccessMessage(message);
      setStatus("success");
      toast.success(message);
      router.push("/login");
    } catch {
      setFormError(t.auth.resetNetworkErrorMessage);
      setStatus("form");
    } finally {
      submittingRef.current = false;
    }
  };

  const isBusy = status === "submitting";

  return (
    <div className="min-h-dvh flex flex-col justify-center items-center px-4 py-10">
      <div className="w-full max-w-md space-y-6">
        <div className="flex items-center justify-between gap-2">
          <Link
            href="/login"
            style={{ color: tokens.textSecondary }}
            className="inline-flex items-center gap-2 text-xs font-bold hover:underline"
          >
            <ArrowLeft className="w-4 h-4" />
            <span>{t.auth.backToLogin}</span>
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
              <span>{t.auth.oneTimeResetLink}</span>
            </span>
          </div>
        </div>

        <div className="pop-card p-6 sm:p-8 space-y-6 shadow-lg">
          <div className="space-y-2 text-center">
            <div
              style={{ backgroundColor: tokens.accent }}
              className="w-12 h-12 rounded-2xl mx-auto flex items-center justify-center text-white shadow-md"
            >
              {status === "success" ? (
                <CheckCircle2 className="w-6 h-6" />
              ) : status === "invalid" ? (
                <MailWarning className="w-6 h-6" />
              ) : (
                <KeyRound className="w-6 h-6" />
              )}
            </div>
            <h1 className="font-display text-2xl font-extrabold tracking-tight">
              {status === "success"
                ? t.auth.passwordUpdatedTitle
                : status === "invalid"
                  ? t.auth.resetLinkIssueTitle
                  : t.auth.createNewPasswordTitle}
            </h1>
            <p style={{ color: tokens.textSecondary }} className="text-xs">
              {status === "success"
                ? t.auth.passwordUpdatedSubtitle
                : status === "invalid"
                  ? t.auth.resetLinkIssueSubtitle
                  : t.auth.createNewPasswordSubtitle}
            </p>
          </div>

          {status === "checking" && (
            <div
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
              }}
              className="w-full py-3 px-4 rounded-xl border text-xs font-bold flex items-center justify-center gap-2"
              aria-live="polite"
            >
              <span>{t.auth.checkingResetLink}</span>
            </div>
          )}

          {status === "invalid" && (
            <div className="space-y-4">
              <p
                className="text-xs leading-relaxed"
                style={{ color: tokens.danger }}
                role="alert"
              >
                {invalidReason === "network"
                  ? t.auth.resetNetworkErrorMessage
                  : t.auth.resetInvalidLinkMessage}
              </p>
              {invalidReason === "network" && (
                <button
                  type="button"
                  onClick={validateToken}
                  style={{
                    backgroundColor: tokens.surfaceAlt,
                    borderColor: tokens.border,
                  }}
                  className="w-full py-2.5 px-4 rounded-xl border text-xs font-bold hover:opacity-90 transition cursor-pointer"
                >
                  {t.auth.retryBtn}
                </button>
              )}
              <Link
                href="/login"
                className="pop-btn-primary w-full py-3 text-sm flex items-center justify-center gap-2 cursor-pointer"
              >
                <ArrowLeft className="w-4 h-4" />
                <span>{t.auth.backToLogin}</span>
              </Link>
            </div>
          )}

          {(status === "form" || status === "submitting") && (
            <form onSubmit={handleSubmit} className="space-y-4">
              <div className="space-y-1.5">
                <label className="block text-xs font-bold">
                  {t.auth.newPasswordLabel}
                </label>
                <div className="relative">
                  <input
                    type={showPass ? "text" : "password"}
                    required
                    placeholder={t.auth.min8CharsPlaceholder}
                    value={password}
                    onChange={(e) => {
                      setPassword(e.target.value);
                      setFormError("");
                    }}
                    disabled={isBusy}
                    className="pop-input w-full text-sm pr-10"
                  />
                  <button
                    type="button"
                    onClick={() => setShowPass((v) => !v)}
                    style={{ color: tokens.textSecondary }}
                    className="absolute right-3 top-1/2 -translate-y-1/2 cursor-pointer"
                    aria-label={
                      showPass
                        ? t.auth.hidePasswordAria
                        : t.auth.showPasswordAria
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

              <div className="space-y-1.5">
                <label className="block text-xs font-bold">
                  {t.auth.confirmPasswordLabel}
                </label>
                <div className="relative">
                  <input
                    type={showConfirm ? "text" : "password"}
                    required
                    placeholder={t.auth.repeatNewPasswordPlaceholder}
                    value={confirmPassword}
                    onChange={(e) => {
                      setConfirmPassword(e.target.value);
                      setFormError("");
                    }}
                    disabled={isBusy}
                    className="pop-input w-full text-sm pr-10"
                  />
                  <button
                    type="button"
                    onClick={() => setShowConfirm((v) => !v)}
                    style={{ color: tokens.textSecondary }}
                    className="absolute right-3 top-1/2 -translate-y-1/2 cursor-pointer"
                    aria-label={
                      showConfirm
                        ? t.auth.hideConfirmPasswordAria
                        : t.auth.showConfirmPasswordAria
                    }
                  >
                    {showConfirm ? (
                      <EyeOff className="w-4 h-4" />
                    ) : (
                      <Eye className="w-4 h-4" />
                    )}
                  </button>
                </div>
              </div>

              {formError && (
                <p
                  className="text-xs leading-relaxed"
                  style={{ color: tokens.danger }}
                  role="alert"
                >
                  {formError}
                </p>
              )}

              <button
                type="submit"
                disabled={isBusy}
                className="pop-btn-primary w-full py-3 text-sm flex items-center justify-center gap-2 cursor-pointer"
              >
                <KeyRound className="w-4 h-4" />
                <span>
                  {isBusy ? t.auth.saving : t.auth.saveNewPasswordBtn}
                </span>
              </button>
            </form>
          )}

          {status === "success" && (
            <div className="space-y-4" aria-live="polite">
              <p
                className="text-xs leading-relaxed"
                style={{ color: tokens.textSecondary }}
              >
                {successMessage || t.auth.resetSuccessMessage}
              </p>
              <p className="text-[11px]" style={{ color: tokens.textSecondary }}>
                {t.auth.redirectingToLogin}
              </p>
              <Link
                href="/login"
                className="pop-btn-primary w-full py-3 text-sm flex items-center justify-center gap-2 cursor-pointer"
              >
                <span>{t.auth.signInNowBtn}</span>
              </Link>
            </div>
          )}
        </div>
      </div>
    </div>
  );
}

// Next 16 requires Suspense around useSearchParams for prerendering;
// fallback renders the same checking panel.
export default function ResetPasswordPage() {
  return (
    <Suspense
      fallback={
        <div className="min-h-dvh flex flex-col justify-center items-center px-4 py-10">
          <div className="pop-card w-full max-w-md p-6 sm:p-8 text-center">
            <p className="text-xs font-bold">Checking reset link...</p>
          </div>
        </div>
      }
    >
      <ResetPasswordForm />
    </Suspense>
  );
}
