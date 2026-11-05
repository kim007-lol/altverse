"use client";

import React, { useEffect, useState } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import {
  User,
  Wallet,
  Target,
  Award,
  Bell,
  Settings,
  ArrowLeftRight,
  Camera,
  Save,
  LogOut,
  Activity,
} from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/layout/app-shell";
import { apiGet, apiPost, resolveMediaUrl } from "@/lib/api-client";
import { useAuthStore } from "@/lib/auth-store";
import { useThemeStore } from "@/lib/theme-store";

export default function ProfilePage() {
  const router = useRouter();
  const { user, refreshProfile, switchRole, logout } = useAuthStore();
  const tokens = useThemeStore((s) => s.getTokens());

  const [displayName, setDisplayName] = useState(
    user?.display_name || user?.name || ""
  );
  const [bio, setBio] = useState(user?.bio || "");
  const [avatarFile, setAvatarFile] = useState<File | null>(null);
  const [isSaving, setIsSaving] = useState(false);
  const [followingCount, setFollowingCount] = useState(0);
  const [followersCount, setFollowersCount] = useState(0);

  useEffect(() => {
    if (!user) return;
    setDisplayName(user.display_name || user.name || "");
    setBio(user.bio || "");

    Promise.all([
      apiGet("reader/following"),
      apiGet("reader/followers"),
    ]).then(([fwing, fwers]) => {
      if (fwing.success) {
        const l = Array.isArray(fwing.data)
          ? fwing.data
          : Array.isArray(fwing.data?.users)
          ? fwing.data.users
          : [];
        setFollowingCount(l.length);
      }
      if (fwers.success) {
        const l = Array.isArray(fwers.data)
          ? fwers.data
          : Array.isArray(fwers.data?.users)
          ? fwers.data.users
          : [];
        setFollowersCount(l.length);
      }
    });
  }, [user]);

  const handleSaveProfile = async (e: React.FormEvent) => {
    e.preventDefault();
    setIsSaving(true);
    try {
      const form = new FormData();
      form.append("name", displayName.trim());
      form.append("display_name", displayName.trim());
      form.append("bio", bio.trim());
      if (avatarFile) {
        form.append("avatar", avatarFile);
      }
      const res = await apiPost("auth/profile", form);
      if (res.success) {
        toast.success("Profil berhasil diperbarui!");
        setAvatarFile(null);
        await refreshProfile();
      } else {
        toast.error(res.message || "Gagal memperbarui profil");
      }
    } finally {
      setIsSaving(false);
    }
  };

  if (!user) {
    return (
      <AppShell>
        <div className="pop-card p-10 text-center space-y-4 max-w-md mx-auto">
          <User style={{ color: tokens.accent }} className="w-12 h-12 mx-auto" />
          <h1 className="font-display text-xl font-extrabold">
            Masuk ke Profil Altverse
          </h1>
          <p style={{ color: tokens.textSecondary }} className="text-xs">
            Sinkronkan koin, XP, badge, dan karya AU-mu di web maupun aplikasi mobile.
          </p>
          <div className="flex justify-center gap-3">
            <Link href="/login" className="pop-btn-primary px-6 py-2.5 text-xs">
              Masuk
            </Link>
            <Link
              href="/register"
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
              }}
              className="px-6 py-2.5 rounded-xl border text-xs font-bold"
            >
              Daftar Baru
            </Link>
          </div>
        </div>
      </AppShell>
    );
  }

  const avatar = avatarFile
    ? URL.createObjectURL(avatarFile)
    : resolveMediaUrl(user.avatar_url);

  return (
    <AppShell>
      <div className="space-y-6 max-w-4xl mx-auto">
        {/* Profile Summary Card */}
        <div className="pop-card p-6 sm:p-8 flex flex-col sm:flex-row items-start sm:items-center justify-between gap-6">
          <div className="flex items-center gap-4">
            <label className="relative w-20 h-20 rounded-2xl overflow-hidden cursor-pointer group shrink-0 border" style={{ borderColor: tokens.border }}>
              {avatar ? (
                <img
                  src={avatar}
                  alt={user.name || "Avatar"}
                  className="w-full h-full object-cover"
                />
              ) : (
                <div
                  style={{ backgroundColor: tokens.accent }}
                  className="w-full h-full flex items-center justify-center text-white font-display font-black text-2xl"
                >
                  {(user.display_name || user.name || "U")
                    .charAt(0)
                    .toUpperCase()}
                </div>
              )}
              <div className="absolute inset-0 bg-black/50 opacity-0 group-hover:opacity-100 flex items-center justify-center transition">
                <Camera className="w-5 h-5 text-white" />
              </div>
              <input
                type="file"
                accept="image/*"
                className="hidden"
                onChange={(e) => setAvatarFile(e.target.files?.[0] ?? null)}
              />
            </label>

            <div className="space-y-1">
              <div className="flex items-center gap-2">
                <h1 className="font-display text-xl font-extrabold">
                  {user.display_name || user.name || user.username}
                </h1>
                <span
                  style={{
                    backgroundColor: tokens.accent,
                    color: "#fff",
                  }}
                  className="px-2.5 py-0.5 rounded-full text-[10px] font-extrabold uppercase"
                >
                  {user.role}
                </span>
              </div>
              <div style={{ color: tokens.textSecondary }} className="text-xs">
                {user.email}
              </div>
              <div className="flex items-center gap-4 text-xs font-bold pt-1">
                <Link href="/activity" className="hover:underline">
                  <strong>{followingCount}</strong> Mengikuti
                </Link>
                <Link href="/activity" className="hover:underline">
                  <strong>{followersCount}</strong> Pengikut
                </Link>
              </div>
            </div>
          </div>

          <button
            onClick={async () => {
              const target = user.role === "author" ? "reader" : "author";
              const res = await switchRole(target);
              if (res.success) {
                toast.success(res.message);
                router.push(target === "author" ? "/author/dashboard" : "/");
              } else {
                toast.error(res.message);
              }
            }}
            className="pop-btn-primary px-4 py-2.5 text-xs flex items-center gap-2 cursor-pointer"
          >
            <ArrowLeftRight className="w-4 h-4" />
            <span>
              Beralih ke {user.role === "author" ? "Mode Reader" : "Mode Author Studio"}
            </span>
          </button>
        </div>

        {/* Quick Feature Grid */}
        <div className="grid grid-cols-2 sm:grid-cols-3 gap-3.5">
          <Link
            href="/wallet"
            className="pop-card p-4 flex items-center gap-3 hover:opacity-90"
          >
            <Wallet className="w-5 h-5 text-amber-400" />
            <div>
              <div className="text-xs font-extrabold">Dompet & Top-Up</div>
              <div style={{ color: tokens.textSecondary }} className="text-[11px]">
                {Number(user.coins ?? user.coin_balance ?? 0).toLocaleString("id-ID")} Koin
              </div>
            </div>
          </Link>

          <Link
            href="/missions"
            className="pop-card p-4 flex items-center gap-3 hover:opacity-90"
          >
            <Target style={{ color: tokens.accent }} className="w-5 h-5" />
            <div>
              <div className="text-xs font-extrabold">Misi & XP</div>
              <div style={{ color: tokens.textSecondary }} className="text-[11px]">
                {Number(user.lifetime_xp ?? user.xp ?? 0).toLocaleString("id-ID")} XP
              </div>
            </div>
          </Link>

          <Link
            href="/badges"
            className="pop-card p-4 flex items-center gap-3 hover:opacity-90"
          >
            <Award className="w-5 h-5 text-emerald-400" />
            <div>
              <div className="text-xs font-extrabold">Koleksi Badge</div>
              <div style={{ color: tokens.textSecondary }} className="text-[11px]">
                Pin Lencana Profil
              </div>
            </div>
          </Link>

          <Link
            href="/activity"
            className="pop-card p-4 flex items-center gap-3 hover:opacity-90"
          >
            <Activity className="w-5 h-5 text-sky-400" />
            <div>
              <div className="text-xs font-extrabold">Aktivitas Saya</div>
              <div style={{ color: tokens.textSecondary }} className="text-[11px]">
                Komentar, Follow & Laporan
              </div>
            </div>
          </Link>

          <Link
            href="/notifications"
            className="pop-card p-4 flex items-center gap-3 hover:opacity-90"
          >
            <Bell className="w-5 h-5 text-pink-400" />
            <div>
              <div className="text-xs font-extrabold">Kotak Notifikasi</div>
              <div style={{ color: tokens.textSecondary }} className="text-[11px]">
                Update Episode & Sistem
              </div>
            </div>
          </Link>

          <Link
            href="/settings"
            className="pop-card p-4 flex items-center gap-3 hover:opacity-90"
          >
            <Settings className="w-5 h-5 text-purple-400" />
            <div>
              <div className="text-xs font-extrabold">Tema & Pengaturan</div>
              <div style={{ color: tokens.textSecondary }} className="text-[11px]">
                3 Preset & Warna Aksen
              </div>
            </div>
          </Link>
        </div>

        {/* Edit Profile Form */}
        <form onSubmit={handleSaveProfile} className="pop-card p-6 space-y-4">
          <h2 className="font-display font-extrabold text-base">
            Edit Informasi Profil
          </h2>

          <div className="space-y-1.5">
            <label className="block text-xs font-bold">Nama Tampilan</label>
            <input
              type="text"
              value={displayName}
              onChange={(e) => setDisplayName(e.target.value)}
              className="pop-input w-full text-xs"
            />
          </div>

          <div className="space-y-1.5">
            <label className="block text-xs font-bold">Bio Singkat</label>
            <textarea
              rows={3}
              value={bio}
              onChange={(e) => setBio(e.target.value)}
              placeholder="Ceritakan sedikit tentang dirimu atau genre AU favoritmu..."
              className="pop-input w-full text-xs"
            />
          </div>

          <div className="flex items-center justify-between pt-2">
            <button
              type="button"
              onClick={async () => {
                await logout();
                router.push("/login");
              }}
              style={{ color: tokens.danger }}
              className="text-xs font-bold flex items-center gap-1.5 cursor-pointer hover:underline"
            >
              <LogOut className="w-4 h-4" />
              <span>Keluar dari Akun</span>
            </button>

            <button
              type="submit"
              disabled={isSaving}
              className="pop-btn-primary px-5 py-2.5 text-xs flex items-center gap-1.5 cursor-pointer"
            >
              <Save className="w-4 h-4" />
              <span>{isSaving ? "Menyimpan..." : "Simpan Perubahan"}</span>
            </button>
          </div>
        </form>
      </div>
    </AppShell>
  );
}

