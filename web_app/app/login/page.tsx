"use client";

import React, { useEffect, useState } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { Eye, EyeOff, LogIn, Sparkles, ShieldCheck, ArrowLeft } from "lucide-react";
import { toast } from "sonner";
import { useAuthStore } from "@/lib/auth-store";
import { useThemeStore } from "@/lib/theme-store";
import { apiGet } from "@/lib/api-client";

export default function LoginPage() {
  const router = useRouter();
  const { setUser, setActiveMode } = useAuthStore();
  const tokens = useThemeStore((s) => s.getTokens());

  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [honeypot, setHoneypot] = useState("");
  const [showPass, setShowPass] = useState(false);
  const [isSubmitting, setIsSubmitting] = useState(false);
  const [googleEnabled, setGoogleEnabled] = useState(false);

  useEffect(() => {
    apiGet("auth/google/config").then((res) => {
      if (res.success && res.data?.enabled) {
        setGoogleEnabled(true);
      }
    });
  }, []);

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!email.trim() || !password) {
      toast.error("Email dan password wajib diisi");
      return;
    }

    setIsSubmitting(true);
    try {
      const resp = await fetch("/api/auth/login", {
        method: "POST",
        credentials: "same-origin",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          email: email.trim(),
          password,
          _hp: honeypot,
        }),
      });
      const json = await resp.json().catch(() => ({
        success: false,
        message: "Gagal membaca respons login",
      }));

      if (!resp.ok || json?.success === false) {
        toast.error(json?.message || "Email atau password salah");
        return;
      }

      const user = json?.data?.user ?? json?.data;
      setUser(user);
      const targetMode = user?.role === "author" ? "author" : "reader";
      setActiveMode(targetMode);
      toast.success(`Selamat datang kembali, ${user?.display_name || user?.name || user?.username || "Sobat Altverse"}!`);
      router.push(targetMode === "author" ? "/author/dashboard" : "/");
    } catch {
      toast.error("Gagal menghubungi server autentikasi");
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
              <label className="block text-xs font-bold">Password</label>
              <div className="relative">
                <input
                  type={showPass ? "text" : "password"}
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
              <span>{isSubmitting ? "Memproses..." : "Masuk Sekarang"}</span>
            </button>
          </form>

          {googleEnabled && (
            <div className="pt-2 border-t" style={{ borderColor: tokens.border }}>
              <a
                href="/api/proxy/auth/google/url"
                style={{
                  backgroundColor: tokens.surfaceAlt,
                  borderColor: tokens.border,
                }}
                className="w-full py-2.5 px-4 rounded-xl border text-xs font-bold flex items-center justify-center gap-2 hover:opacity-90 transition"
              >
                <Sparkles className="w-4 h-4 text-amber-400" />
                <span>Lanjutkan dengan Google</span>
              </a>
            </div>
          )}

          <div
            style={{ borderColor: tokens.border, color: tokens.textSecondary }}
            className="pt-4 border-t text-center text-xs space-y-2"
          >
            <div>
              Belum punya akun?{" "}
              <Link
                href="/register"
                style={{ color: tokens.accent }}
                className="font-extrabold hover:underline"
              >
                Daftar Gratis
              </Link>
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}

