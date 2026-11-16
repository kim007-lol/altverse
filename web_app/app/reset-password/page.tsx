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

const INVALID_LINK_MESSAGE =
  "Link reset tidak valid atau sudah kedaluwarsa. Minta link baru dari halaman login.";
const RESET_SUCCESS_MESSAGE =
  "Password berhasil diperbarui. Silakan masuk dengan password baru kamu.";
const NETWORK_ERROR_MESSAGE =
  "Gagal menghubungi server. Periksa koneksi internet kamu, lalu coba lagi.";

type ResetStatus = "checking" | "invalid" | "form" | "submitting" | "success";

/**
 * Pesan gagal reset password. Proxy meneruskan status + message backend apa
 * adanya, jadi pesan backend diprioritaskan (400 link kedaluwarsa, 422 password
 * terlalu pendek, 429 rate limit).
 */
function resetFailureMessage(status: number, json: any): string {
  const backendMessage =
    typeof json?.message === "string" ? json.message.trim() : "";
  if (
    backendMessage &&
    backendMessage !== "Validation failed" &&
    backendMessage !== "Bad Request"
  ) {
    return backendMessage;
  }
  if (status === 400) return INVALID_LINK_MESSAGE;
  if (status === 422) return "Password minimal 8 karakter.";
  if (status === 429) {
    return "Terlalu banyak percobaan. Tunggu beberapa saat, lalu coba lagi.";
  }
  if (status >= 500) return "Server sedang bermasalah. Coba lagi beberapa saat.";
  return "Gagal memperbarui password. Coba lagi.";
}

function ResetPasswordForm() {
  const router = useRouter();
  const searchParams = useSearchParams();
  const tokens = useThemeStore((s) => s.tokens);
  // Token hanya dibaca dari URL dan disimpan di memory; tidak pernah ditulis
  // ke storage browser mana pun.
  const token = (searchParams.get("token") ?? "").trim();

  const [status, setStatus] = useState<ResetStatus>("checking");
  const [invalidReason, setInvalidReason] = useState<"token" | "network">("token");
  const [password, setPassword] = useState("");
  const [confirmPassword, setConfirmPassword] = useState("");
  const [showPass, setShowPass] = useState(false);
  const [showConfirm, setShowConfirm] = useState(false);
  const [formError, setFormError] = useState("");
  const [successMessage, setSuccessMessage] = useState(RESET_SUCCESS_MESSAGE);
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
      { method: "GET", credentials: "same-origin" }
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
      setFormError("Password minimal 8 karakter.");
      return;
    }
    if (password !== confirmPassword) {
      setFormError("Konfirmasi password tidak cocok.");
      return;
    }

    submittingRef.current = true;
    setFormError("");
    setStatus("submitting");
    try {
      const resp = await fetch("/api/proxy/auth/reset-password", {
        method: "POST",
        credentials: "same-origin",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ token, password }),
      });
      const json = await resp.json().catch(() => ({
        success: false,
        message: "",
      }));

      if (!resp.ok || json?.success === false) {
        setFormError(resetFailureMessage(resp.status, json));
        setStatus("form");
        return;
      }

      const message =
        typeof json?.message === "string" && json.message.trim()
          ? json.message.trim()
          : RESET_SUCCESS_MESSAGE;
      setSuccessMessage(message);
      setStatus("success");
      toast.success(message);
      router.push("/login");
    } catch {
      setFormError(NETWORK_ERROR_MESSAGE);
      setStatus("form");
    } finally {
      submittingRef.current = false;
    }
  };

  const isBusy = status === "submitting";

  return (
    <div className="min-h-dvh flex flex-col justify-center items-center px-4 py-10">
      <div className="w-full max-w-md space-y-6">
        <div className="flex items-center justify-between">
          <Link
            href="/login"
            style={{ color: tokens.textSecondary }}
            className="inline-flex items-center gap-2 text-xs font-bold hover:underline"
          >
            <ArrowLeft className="w-4 h-4" />
            <span>Kembali ke Halaman Login</span>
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
            <span>Link Reset Sekali Pakai</span>
          </span>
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
                ? "Password Diperbarui"
                : status === "invalid"
                ? "Link Reset Bermasalah"
                : "Buat Password Baru"}
            </h1>
            <p style={{ color: tokens.textSecondary }} className="text-xs">
              {status === "success"
                ? "Akun kamu sudah aman dengan password baru."
                : status === "invalid"
                ? "Link reset password tidak bisa dipakai."
                : "Masukkan password baru untuk akun Altverse kamu."}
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
              <span>Memeriksa link reset...</span>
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
                  ? NETWORK_ERROR_MESSAGE
                  : INVALID_LINK_MESSAGE}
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
                  Coba lagi
                </button>
              )}
              <Link
                href="/login"
                className="pop-btn-primary w-full py-3 text-sm flex items-center justify-center gap-2 cursor-pointer"
              >
                <ArrowLeft className="w-4 h-4" />
                <span>Kembali ke Halaman Login</span>
              </Link>
            </div>
          )}

          {(status === "form" || status === "submitting") && (
            <form onSubmit={handleSubmit} className="space-y-4">
              <div className="space-y-1.5">
                <label className="block text-xs font-bold">Password Baru</label>
                <div className="relative">
                  <input
                    type={showPass ? "text" : "password"}
                    required
                    placeholder="Minimal 8 karakter"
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
                    aria-label={showPass ? "Sembunyikan password" : "Tampilkan password"}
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
                <label className="block text-xs font-bold">Konfirmasi Password</label>
                <div className="relative">
                  <input
                    type={showConfirm ? "text" : "password"}
                    required
                    placeholder="Ulangi password baru"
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
                      showConfirm ? "Sembunyikan konfirmasi password" : "Tampilkan konfirmasi password"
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
                <span>{isBusy ? "Menyimpan..." : "Simpan Password Baru"}</span>
              </button>
            </form>
          )}

          {status === "success" && (
            <div className="space-y-4" aria-live="polite">
              <p
                className="text-xs leading-relaxed"
                style={{ color: tokens.textSecondary }}
              >
                {successMessage}
              </p>
              <p className="text-[11px]" style={{ color: tokens.textSecondary }}>
                Mengalihkan ke halaman login...
              </p>
              <Link
                href="/login"
                className="pop-btn-primary w-full py-3 text-sm flex items-center justify-center gap-2 cursor-pointer"
              >
                <span>Masuk Sekarang</span>
              </Link>
            </div>
          )}
        </div>
      </div>
    </div>
  );
}

// Next 16 mewajibkan Suspense di sekitar useSearchParams agar halaman bisa
// diprerender; fallback menampilkan panel checking yang sama.
export default function ResetPasswordPage() {
  return (
    <Suspense
      fallback={
        <div className="min-h-dvh flex flex-col justify-center items-center px-4 py-10">
          <div className="pop-card w-full max-w-md p-6 sm:p-8 text-center">
            <p className="text-xs font-bold">Memeriksa link reset...</p>
          </div>
        </div>
      }
    >
      <ResetPasswordForm />
    </Suspense>
  );
}
