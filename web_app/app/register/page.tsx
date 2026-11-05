"use client";

import React, { useState } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import {
  UserPlus,
  BookOpen,
  Wand2,
  Eye,
  EyeOff,
  ArrowLeft,
  ShieldCheck,
} from "lucide-react";
import { toast } from "sonner";
import { useAuthStore } from "@/lib/auth-store";
import { useThemeStore } from "@/lib/theme-store";

export default function RegisterPage() {
  const router = useRouter();
  const { setUser, setActiveMode } = useAuthStore();
  const tokens = useThemeStore((s) => s.getTokens());

  const [name, setName] = useState("");
  const [username, setUsername] = useState("");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [role, setRole] = useState<"reader" | "author">("reader");
  const [honeypot, setHoneypot] = useState("");
  const [showPass, setShowPass] = useState(false);
  const [isSubmitting, setIsSubmitting] = useState(false);

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!name.trim() || !email.trim() || password.length < 6) {
      toast.error("Nama, email, dan password (minimal 6 karakter) wajib diisi");
      return;
    }

    setIsSubmitting(true);
    try {
      const resp = await fetch("/api/auth/register", {
        method: "POST",
        credentials: "same-origin",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          name: name.trim(),
          username: (username.trim() || name.trim().toLowerCase().replace(/\s+/g, "_")),
          email: email.trim(),
          password,
          role,
          _hp: honeypot,
        }),
      });

      const json = await resp.json().catch(() => ({
        success: false,
        message: "Gagal memproses registrasi",
      }));

      if (!resp.ok || json?.success === false) {
        toast.error(json?.message || "Registrasi gagal");
        return;
      }

      const user = json?.data?.user ?? json?.data;
      if (user) {
        setUser(user);
        setActiveMode(role);
      }
      toast.success("Akun berhasil dibuat! Selamat datang di Altverse.");
      router.push("/onboarding");
    } catch {
      toast.error("Gagal menghubungi server registrasi");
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
              Satu akun untuk membaca ribuan cerita & membangun karya AU-mu sendiri
            </p>
          </div>

          {/* Pilih Peran Awal */}
          <div className="grid grid-cols-2 gap-3">
            <button
              type="button"
              onClick={() => setRole("reader")}
              style={{
                backgroundColor:
                  role === "reader" ? tokens.accent : tokens.surfaceAlt,
                color: role === "reader" ? "#fff" : tokens.textPrimary,
                borderColor: role === "reader" ? tokens.accent : tokens.border,
              }}
              className="p-3.5 rounded-xl border text-left transition cursor-pointer space-y-1"
            >
              <BookOpen className="w-5 h-5" />
              <div className="text-xs font-extrabold">Mode Reader</div>
              <div className="text-[11px] opacity-80">
                Baca komik, AU Klasik & simulasi HP interaktif
              </div>
            </button>

            <button
              type="button"
              onClick={() => setRole("author")}
              style={{
                backgroundColor:
                  role === "author" ? tokens.accent : tokens.surfaceAlt,
                color: role === "author" ? "#fff" : tokens.textPrimary,
                borderColor: role === "author" ? tokens.accent : tokens.border,
              }}
              className="p-3.5 rounded-xl border text-left transition cursor-pointer space-y-1"
            >
              <Wand2 className="w-5 h-5" />
              <div className="text-xs font-extrabold">Mode Author Studio</div>
              <div className="text-[11px] opacity-80">
                Buat cerita AU, upload komik & hasilkan koin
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
                  className="pop-input w-full text-sm"
                />
              </div>
              <div className="space-y-1.5">
                <label className="block text-xs font-bold">Username</label>
                <input
                  type="text"
                  placeholder="username_unik"
                  value={username}
                  onChange={(e) => setUsername(e.target.value)}
                  className="pop-input w-full text-sm"
                />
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
                className="pop-input w-full text-sm"
              />
            </div>

            <div className="space-y-1.5">
              <label className="block text-xs font-bold">
                Password (min. 6 karakter)
              </label>
              <div className="relative">
                <input
                  type={showPass ? "text" : "password"}
                  required
                  minLength={6}
                  placeholder="Minimal 6 karakter"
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
              <UserPlus className="w-4 h-4" />
              <span>
                {isSubmitting
                  ? "Mendaftarkan Akun..."
                  : `Daftar sebagai ${role === "author" ? "Author" : "Reader"}`}
              </span>
            </button>
          </form>

          <div
            style={{ borderColor: tokens.border, color: tokens.textSecondary }}
            className="pt-4 border-t text-center text-xs"
          >
            Sudah punya akun?{" "}
            <Link
              href="/login"
              style={{ color: tokens.accent }}
              className="font-extrabold hover:underline"
            >
              Masuk di sini
            </Link>
          </div>
        </div>
      </div>
    </div>
  );
}

