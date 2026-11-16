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
  Music2,
  BookOpen,
  AtSign,
  Globe,
  ShieldCheck,
  CheckCircle2,
} from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/layout/app-shell";
import GoogleSignInButton, {
  type GoogleAuthConfig,
} from "@/components/shared/google-sign-in-button";
import { apiGet, apiPost, resolveMediaUrl } from "@/lib/api-client";
import { useAuthStore } from "@/lib/auth-store";
import { useThemeStore } from "@/lib/theme-store";

type SocialKey = "instagram" | "tiktok" | "wattpad" | "twitter" | "website";

interface SocialEntryState {
  url: string;
  is_visible: boolean;
}

function parseUserSocialLinks(raw: any): Record<SocialKey, SocialEntryState> {
  let obj: Record<string, any> = {};
  if (typeof raw === "string" && raw.trim()) {
    try {
      obj = JSON.parse(raw);
    } catch {
      obj = {};
    }
  } else if (raw && typeof raw === "object") {
    obj = raw;
  }
  const readKey = (k: SocialKey): SocialEntryState => {
    const val = obj[k];
    if (!val) return { url: "", is_visible: true };
    if (typeof val === "string") {
      return { url: val.trim(), is_visible: true };
    }
    if (typeof val === "object") {
      const url = String(val.url ?? "").trim();
      const vis =
        url.length === 0
          ? true
          : val.is_visible !== false && val.is_visible !== "false";
      return { url, is_visible: vis };
    }
    return { url: "", is_visible: true };
  };
  return {
    instagram: readKey("instagram"),
    tiktok: readKey("tiktok"),
    wattpad: readKey("wattpad"),
    twitter: readKey("twitter"),
    website: readKey("website"),
  };
}

export default function ProfilePage() {
  const router = useRouter();
  const { user, isInitialized, refreshProfile, switchRole, logout } = useAuthStore();
  const tokens = useThemeStore((s) => s.tokens);

  const isAuthorRole = user?.role === "author";
  const [displayName, setDisplayName] = useState(
    isAuthorRole
      ? user?.pen_name || user?.display_name || user?.name || ""
      : user?.display_name || user?.name || ""
  );
  const [username, setUsername] = useState(user?.username || "");
  const [bio, setBio] = useState(user?.bio || "");
  const [socialState, setSocialState] = useState<Record<SocialKey, SocialEntryState>>(() =>
    parseUserSocialLinks(
      user?.role === "author"
        ? (user as any)?.author_social_links ?? user?.social_links
        : user?.social_links
    )
  );
  const [avatarFile, setAvatarFile] = useState<File | null>(null);
  const [isSaving, setIsSaving] = useState(false);
  const [followingCount, setFollowingCount] = useState(0);
  const [followersCount, setFollowersCount] = useState(0);
  const [pinnedBadges, setPinnedBadges] = useState<any[]>([]);
  const [googleConfig, setGoogleConfig] = useState<GoogleAuthConfig | null>(null);
  const [googleLinkStatus, setGoogleLinkStatus] = useState<{
    linked: boolean;
    email?: string;
    loading: boolean;
  }>({ linked: false, loading: true });

  useEffect(() => {
    if (!user) return;
    if (user.role === "author") {
      setDisplayName(user.pen_name || user.display_name || user.name || "");
    } else {
      setDisplayName(user.display_name || user.name || "");
    }
    setUsername(user.username || "");
    setBio(user.bio || "");
    setSocialState(
      parseUserSocialLinks(
        user.role === "author"
          ? (user as any).author_social_links ?? user.social_links
          : user.social_links
      )
    );

    const endpoint = user.role === "author" ? "author/followers" : "reader/following";
    apiGet(endpoint).then((res) => {
      const list = Array.isArray(res.data)
        ? res.data
        : Array.isArray(res.data?.users)
        ? res.data.users
        : [];
      const count = Number(
        (res as any).pagination?.total ??
          (res as any).meta?.total ??
          list.length
      );
      if (user.role === "author") {
        setFollowersCount(count);
        setFollowingCount(0);
      } else {
        setFollowingCount(count);
        setFollowersCount(0);
      }
    });
    apiGet("users/badges", undefined, { forceRefresh: true }).then((bRes) => {
      if (!bRes.success) return;
      const list = Array.isArray(bRes.data)
        ? bRes.data
        : Array.isArray(bRes.data?.badges)
        ? bRes.data.badges
        : [];
      setPinnedBadges(
        list.filter((b: any) => Boolean(b.is_pinned ?? b.pinned))
      );
    });
    apiGet<GoogleAuthConfig>("auth/google/config", undefined, {
      forceRefresh: true,
    }).then((cfgRes) => {
      if (cfgRes.success && cfgRes.data) {
        setGoogleConfig(cfgRes.data);
      }
    });
    apiGet<{ linked?: boolean; email?: string }>(
      "auth/google/status",
      undefined,
      { forceRefresh: true }
    ).then((stRes) => {
      if (stRes.success && stRes.data) {
        setGoogleLinkStatus({
          linked: Boolean(stRes.data.linked),
          email:
            typeof stRes.data.email === "string"
              ? stRes.data.email
              : undefined,
          loading: false,
        });
      } else {
        setGoogleLinkStatus((prev) => ({ ...prev, loading: false }));
      }
    });
  }, [user]);

  const handleSaveProfile = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!user) return;
    setIsSaving(true);
    try {
      const encodedSocial = JSON.stringify({
        instagram: {
          url: socialState.instagram.url.trim(),
          is_visible:
            socialState.instagram.is_visible &&
            socialState.instagram.url.trim().length > 0,
        },
        tiktok: {
          url: socialState.tiktok.url.trim(),
          is_visible:
            socialState.tiktok.is_visible &&
            socialState.tiktok.url.trim().length > 0,
        },
        wattpad: {
          url: socialState.wattpad.url.trim(),
          is_visible:
            socialState.wattpad.is_visible &&
            socialState.wattpad.url.trim().length > 0,
        },
        twitter: {
          url: socialState.twitter.url.trim(),
          is_visible:
            socialState.twitter.is_visible &&
            socialState.twitter.url.trim().length > 0,
        },
        website: {
          url: socialState.website.url.trim(),
          is_visible:
            socialState.website.is_visible &&
            socialState.website.url.trim().length > 0,
        },
      });

      const form = new FormData();
      if (user.role === "author") {
        form.append("profile_role", "author");
        form.append("pen_name", displayName.trim());
        form.append("author_bio", bio.trim());
      } else {
        form.append("profile_role", "reader");
        form.append("name", displayName.trim());
        form.append("display_name", displayName.trim());
        form.append("bio", bio.trim());
      }
      if (username.trim()) {
        form.append("username", username.trim().toLowerCase());
      }
      if (user.role === "author") {
        form.append("author_social_links", encodedSocial);
      } else {
        form.append("social_links", encodedSocial);
      }
      if (avatarFile) {
        form.append("avatar", avatarFile);
      }
      const res = await apiPost("auth/profile", form);
      if (res.success) {
        toast.success(
          user.role === "author"
            ? "Profil Author berhasil diperbarui!"
            : "Profil Reader berhasil diperbarui!"
        );
        setAvatarFile(null);
        await refreshProfile();
      } else {
        toast.error(res.message || "Gagal memperbarui profil");
      }
    } finally {
      setIsSaving(false);
    }
  };

  if (!isInitialized) {
    return (
      <AppShell>
        <div className="pop-card p-10 text-center space-y-4 max-w-md mx-auto animate-pulse">
          <div className="w-16 h-16 mx-auto rounded-full bg-zinc-800" />
          <div className="h-4 w-40 mx-auto rounded bg-zinc-800" />
          <div className="h-3 w-56 mx-auto rounded bg-zinc-800" />
        </div>
      </AppShell>
    );
  }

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
                  {user.role === "author"
                    ? user.pen_name || user.display_name || user.name || user.username
                    : user.display_name || user.name || user.username}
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
                {user.role !== "author" && user.has_author_profile && (
                  <span className="px-2.5 py-0.5 rounded-full text-[10px] font-extrabold uppercase bg-amber-500/20 text-amber-400 border border-amber-500/40">
                    Author
                  </span>
                )}
              </div>
              <div style={{ color: tokens.textSecondary }} className="text-xs flex items-center gap-2">
                {user.username && <span className="font-semibold text-zinc-300">@{user.username}</span>}
                {user.username && <span>•</span>}
                <span>{user.email}</span>
              </div>
              {user.bio && (
                <p className="text-xs text-zinc-300 line-clamp-2 pt-0.5">{user.bio}</p>
              )}
              {(() => {
                const items = [
                  { key: "instagram" as const, label: "IG", icon: Camera },
                  { key: "tiktok" as const, label: "TikTok", icon: Music2 },
                  { key: "wattpad" as const, label: "Wattpad", icon: BookOpen },
                  { key: "twitter" as const, label: "X", icon: AtSign },
                  { key: "website" as const, label: "Web", icon: Globe },
                ].filter(
                  (item) =>
                    socialState[item.key].is_visible &&
                    socialState[item.key].url.trim().length > 0
                );
                if (items.length === 0) return null;
                return (
                  <div className="flex flex-wrap items-center gap-1.5 pt-1">
                    {items.map((item) => {
                      const Icon = item.icon;
                      const rawUrl = socialState[item.key].url.trim();
                      const href = rawUrl.startsWith("http")
                        ? rawUrl
                        : `https://${rawUrl}`;
                      return (
                        <a
                          key={item.key}
                          href={href}
                          target="_blank"
                          rel="noopener noreferrer"
                          style={{
                            backgroundColor: tokens.surfaceAlt,
                            borderColor: tokens.border,
                          }}
                          className="px-2.5 py-1 rounded-lg border text-[11px] font-bold inline-flex items-center gap-1 hover:opacity-85 transition"
                        >
                          <Icon className="w-3 h-3" style={{ color: tokens.accent }} />
                          <span>{item.label}</span>
                        </a>
                      );
                    })}
                  </div>
                );
              })()}
              <div className="flex items-center gap-4 text-xs font-bold pt-1">
                {user.role === "author" ? (
                  <>
                    <Link href="/activity?tab=followers" className="hover:underline">
                      <strong>{followersCount}</strong> Pengikut • Kelola ›
                    </Link>
                    <Link
                      href={`/author-profile/${user.id}`}
                      style={{ color: tokens.accent }}
                      className="hover:underline"
                    >
                      Lihat Profil Publik Author →
                    </Link>
                  </>
                ) : (
                  <>
                    <Link href="/activity?tab=following" className="hover:underline">
                      <strong>{followingCount}</strong> Kreator Diikuti • Kelola ›
                    </Link>
                    <Link
                      href={`/u/${user.id}`}
                      style={{ color: tokens.accent }}
                      className="hover:underline"
                    >
                      Lihat Profil Publik Reader →
                    </Link>
                  </>
                )}
              </div>
              {pinnedBadges.length > 0 && (
                <div className="flex flex-wrap items-center gap-1.5 pt-1">
                  {pinnedBadges.slice(0, 4).map((pb: any, idx: number) => {
                    const meta = pb.badge ?? pb;
                    return (
                      <Link
                        key={meta.id ?? pb.id ?? idx}
                        href="/badges"
                        style={{
                          backgroundColor: tokens.surfaceAlt,
                          borderColor: tokens.accent,
                        }}
                        className="px-2 py-0.5 rounded-full border text-[10px] font-extrabold inline-flex items-center gap-1 hover:opacity-85"
                        title={meta.description || meta.name}
                      >
                        <Award style={{ color: tokens.accent }} className="w-3 h-3" />
                        <span>{meta.name || "Badge"}</span>
                      </Link>
                    );
                  })}
                </div>
              )}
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
                {Number(user.exp_points ?? user.lifetime_xp ?? user.xp ?? 0).toLocaleString("id-ID")} XP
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
            <Settings style={{ color: tokens.accent }} className="w-5 h-5" />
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
          <div className="space-y-0.5">
            <h2 className="font-display font-extrabold text-base">
              {user.role === "author"
                ? "Edit Profil Author (Terpisah dari Profil Reader)"
                : "Edit Profil Reader (Terpisah dari Profil Author)"}
            </h2>
            <p style={{ color: tokens.textSecondary }} className="text-xs">
              {user.role === "author"
                ? "Perubahan di sini hanya berlaku untuk identitas kreator/Author-mu."
                : "Perubahan di sini hanya berlaku untuk identitas pembaca/Reader-mu."}
            </p>
          </div>

          <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
            <div className="space-y-1.5">
              <label className="block text-xs font-bold">
                {user.role === "author"
                  ? "Pen Name (Nama Pena Kreator)"
                  : "Nama Tampilan (Reader)"}
              </label>
              <input
                type="text"
                value={displayName}
                onChange={(e) => setDisplayName(e.target.value)}
                className="pop-input w-full text-xs"
              />
            </div>

            <div className="space-y-1.5">
              <label className="block text-xs font-bold">Username</label>
              <input
                type="text"
                value={username}
                onChange={(e) => setUsername(e.target.value)}
                placeholder="huruf kecil, angka, underscore"
                className="pop-input w-full text-xs"
              />
            </div>
          </div>

          <div className="space-y-1.5">
            <label className="block text-xs font-bold">
              {user.role === "author" ? "Bio Kreator" : "Bio Reader"}
            </label>
            <textarea
              rows={3}
              value={bio}
              onChange={(e) => setBio(e.target.value)}
              placeholder={
                user.role === "author"
                  ? "Ceritakan tentang karya dan dunia AU yang kamu tulis..."
                  : "Ceritakan sedikit tentang dirimu atau genre AU favoritmu..."
              }
              className="pop-input w-full text-xs"
            />
          </div>

          {/* Social Links & Visibility Toggles */}
          <div className="space-y-3 pt-2">
            <div>
              <label className="block text-xs font-extrabold">
                Tautan Sosial Media ({user.role === "author" ? "Profil Author" : "Profil Reader"})
              </label>
              <p style={{ color: tokens.textSecondary }} className="text-[11px]">
                Centang &ldquo;Tampilkan&rdquo; agar ikon sosial media muncul di profil publikmu.
              </p>
            </div>

            {(
              [
                {
                  key: "instagram" as const,
                  label: "Instagram URL",
                  placeholder: "https://instagram.com/username",
                },
                {
                  key: "tiktok" as const,
                  label: "TikTok URL",
                  placeholder: "https://tiktok.com/@username",
                },
                {
                  key: "wattpad" as const,
                  label: "Wattpad URL",
                  placeholder: "https://wattpad.com/user/username",
                },
                {
                  key: "twitter" as const,
                  label: "X / Twitter URL",
                  placeholder: "https://x.com/username",
                },
                {
                  key: "website" as const,
                  label: "Website URL",
                  placeholder: "https://domainmu.com",
                },
              ]
            ).map((field) => (
              <div
                key={field.key}
                className="flex flex-col sm:flex-row sm:items-center gap-2 sm:gap-3"
              >
                <div className="flex-1 space-y-1">
                  <label className="block text-[11px] font-bold">
                    {field.label}
                  </label>
                  <input
                    type="text"
                    value={socialState[field.key].url}
                    onChange={(e) =>
                      setSocialState((prev) => ({
                        ...prev,
                        [field.key]: {
                          ...prev[field.key],
                          url: e.target.value,
                        },
                      }))
                    }
                    placeholder={field.placeholder}
                    className="pop-input w-full text-xs"
                  />
                </div>
                <label className="inline-flex items-center gap-2 text-xs font-bold pt-1 sm:pt-5 cursor-pointer select-none">
                  <input
                    type="checkbox"
                    checked={socialState[field.key].is_visible}
                    onChange={(e) =>
                      setSocialState((prev) => ({
                        ...prev,
                        [field.key]: {
                          ...prev[field.key],
                          is_visible: e.target.checked,
                        },
                      }))
                    }
                    className="w-4 h-4 accent-amber-500 rounded cursor-pointer"
                  />
                  <span>Tampilkan</span>
                </label>
              </div>
            ))}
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

        {(googleLinkStatus.linked ||
          googleConfig?.web_enabled ||
          (googleConfig?.enabled && googleConfig?.client_id)) && (
          <div className="pop-card p-6 space-y-3">
            <div className="flex items-start justify-between gap-4">
              <div className="space-y-1">
                <h2 className="font-display font-extrabold text-base flex items-center gap-2">
                  <ShieldCheck
                    style={{ color: tokens.accent }}
                    className="w-4 h-4"
                  />
                  <span>Tautan Akun Google</span>
                </h2>
                <p style={{ color: tokens.textSecondary }} className="text-xs">
                  {googleLinkStatus.linked
                    ? "Akun Google kamu sudah terhubung sehingga kamu dapat masuk lewat tombol Google kapan saja."
                    : "Tautkan akun Google yang sama dengan email akunmu untuk masuk lebih cepat."}
                </p>
              </div>
              {googleLinkStatus.linked && (
                <span className="px-2.5 py-1 rounded-full text-[11px] font-extrabold bg-emerald-500/15 text-emerald-400 border border-emerald-500/30 inline-flex items-center gap-1 shrink-0">
                  <CheckCircle2 className="w-3.5 h-3.5" />
                  <span>Tertaut</span>
                </span>
              )}
            </div>

            {googleLinkStatus.linked ? (
              <div
                style={{
                  backgroundColor: tokens.surfaceAlt,
                  borderColor: tokens.border,
                }}
                className="px-4 py-3 rounded-xl border text-xs flex items-center justify-between gap-2"
              >
                <span style={{ color: tokens.textSecondary }}>Akun Google</span>
                <span className="font-bold">
                  {googleLinkStatus.email || user.email}
                </span>
              </div>
            ) : (
              <GoogleSignInButton
                config={googleConfig}
                variant="continue"
                mode="link"
                onLinked={(email) => {
                  setGoogleLinkStatus({ linked: true, email, loading: false });
                  void refreshProfile();
                }}
              />
            )}
          </div>
        )}
      </div>
    </AppShell>
  );
}

