"use client";

import React, { useEffect, useState } from "react";
import Link from "next/link";
import { usePathname, useRouter } from "next/navigation";
import {
  Home,
  Search,
  BookMarked,
  Trophy,
  User,
  LayoutDashboard,
  Layers,
  Wand2,
  BarChart3,
  Wallet,
  Target,
  Award,
  Bell,
  Settings,
  Sparkles,
  ArrowLeftRight,
  Sun,
  Moon,
  LogOut,
  LogIn,
  Banknote,
  Activity,
} from "lucide-react";
import { toast } from "sonner";
import { useAuthStore } from "@/lib/auth-store";
import { useThemeStore } from "@/lib/theme-store";
import { apiGet, getCached, resolveMediaUrl } from "@/lib/api-client";

export function AppShell({ children }: { children: React.ReactNode }) {
  const pathname = usePathname();
  const router = useRouter();
  const { user, activeMode, setActiveMode, switchRole, logout, isInitialized } =
    useAuthStore();
  const { brightness, toggleBrightness, tokens } = useThemeStore();

  const [unreadCount, setUnreadCount] = useState<number>(() => {
    const cached = getCached("notifications/unread-count");
    return Number(cached?.data?.unread_count ?? cached?.data?.count ?? 0);
  });
  const [isSwitchingRole, setIsSwitchingRole] = useState(false);

  const isAuthorRoute = pathname.startsWith("/author/") || pathname === "/author";
  const effectiveMode = isAuthorRoute ? "author" : activeMode;

  useEffect(() => {
    if (!user) return;
    let mounted = true;
    apiGet("notifications/unread-count").then((res) => {
      if (mounted && res.success && res.data) {
        setUnreadCount(Number(res.data.unread_count ?? res.data.count ?? 0));
      }
    });
    return () => {
      mounted = false;
    };
  }, [user, pathname]);

  const handleToggleMode = async () => {
    if (!user) {
      toast.info("Silakan login terlebih dahulu untuk beralih ke Author Studio");
      router.push("/login");
      return;
    }

    const nextMode = effectiveMode === "author" ? "reader" : "author";
    setIsSwitchingRole(true);
    try {
      if (user.role !== nextMode) {
        const res = await switchRole(nextMode);
        if (!res.success) {
          toast.error(res.message);
          return;
        }
        toast.success(res.message);
      } else {
        setActiveMode(nextMode);
        toast.success(
          nextMode === "author"
            ? "Beralih ke tampilan Author Studio"
            : "Beralih ke tampilan Reader"
        );
      }
      router.push(nextMode === "author" ? "/author/dashboard" : "/");
    } finally {
      setIsSwitchingRole(false);
    }
  };

  const readerTabs = [
    { href: "/", label: "Beranda", icon: Home, match: (p: string) => p === "/" },
    {
      href: "/search",
      label: "Eksplor",
      icon: Search,
      match: (p: string) => p.startsWith("/search"),
    },
    {
      href: "/library",
      label: "Pustaka",
      icon: BookMarked,
      match: (p: string) => p.startsWith("/library"),
    },
    {
      href: "/leaderboard",
      label: "Ranking",
      icon: Trophy,
      match: (p: string) => p.startsWith("/leaderboard"),
    },
    {
      href: "/profile",
      label: "Profil",
      icon: User,
      match: (p: string) => p.startsWith("/profile"),
    },
  ];

  const authorTabs = [
    {
      href: "/author/dashboard",
      label: "Dashboard",
      icon: LayoutDashboard,
      match: (p: string) => p === "/author/dashboard",
    },
    {
      href: "/author/series",
      label: "Karya Saya",
      icon: Layers,
      match: (p: string) => p.startsWith("/author/series"),
    },
    {
      href: "/author/builder",
      label: "AU Builder",
      icon: Wand2,
      match: (p: string) =>
        p.startsWith("/author/builder") || p.startsWith("/author/episodes"),
    },
    {
      href: "/author/analytics",
      label: "Analitik",
      icon: BarChart3,
      match: (p: string) => p.startsWith("/author/analytics"),
    },
    {
      href: "/profile",
      label: "Profil",
      icon: User,
      match: (p: string) => p.startsWith("/profile"),
    },
  ];

  const mainNav = effectiveMode === "author" ? authorTabs : readerTabs;

  const secondaryNav =
    effectiveMode === "author"
      ? [
          { href: "/author/pro", label: "Author Pro", icon: Sparkles },
          { href: "/author/withdrawals", label: "Penarikan Dana", icon: Banknote },
          { href: "/wallet", label: "Dompet & Koin", icon: Wallet },
          {
            href: "/notifications",
            label: "Notifikasi",
            icon: Bell,
            badge: unreadCount,
          },
          { href: "/settings", label: "Pengaturan & Tema", icon: Settings },
        ]
      : [
          { href: "/wallet", label: "Dompet & Top-Up", icon: Wallet },
          { href: "/missions", label: "Misi & Hadiah XP", icon: Target },
          { href: "/badges", label: "Koleksi Badge", icon: Award },
          { href: "/activity", label: "Aktivitas & Komentar", icon: Activity },
          {
            href: "/notifications",
            label: "Notifikasi",
            icon: Bell,
            badge: unreadCount,
          },
          { href: "/settings", label: "Pengaturan & Tema", icon: Settings },
        ];

  const coins = user?.coins ?? user?.coin_balance ?? 0;
  const xp = user?.exp_points ?? user?.xp ?? user?.lifetime_xp ?? 0;

  return (
    <div className="min-h-dvh flex flex-col lg:flex-row">
      {/* ─── Desktop Sidebar Navigation Rail ─── */}
      <aside
        style={{
          backgroundColor: tokens.surface,
          borderColor: tokens.border,
        }}
        className="hidden lg:flex lg:w-68 lg:flex-col lg:fixed lg:inset-y-0 lg:left-0 border-r z-40 select-none"
      >
        {/* Brand Header */}
        <div
          style={{ borderColor: tokens.border }}
          className="px-5 py-4 border-b flex items-center justify-between"
        >
          <Link href={effectiveMode === "author" ? "/author/dashboard" : "/"} className="flex items-center gap-3">
            <div
              style={{
                backgroundColor: tokens.accent,
                borderColor: "rgba(29, 22, 17, 0.25)",
              }}
              className="w-9 h-9 rounded-lg border flex items-center justify-center text-white font-black text-lg shadow-[2px_2px_0px_rgba(29,22,17,0.28)]"
            >
              A
            </div>
            <div>
              <div className="font-display font-extrabold text-lg leading-tight tracking-tight">
                ALTVERSE
              </div>
              <div
                style={{ color: tokens.textSecondary }}
                className="text-[11px] font-semibold uppercase tracking-wider"
              >
                {effectiveMode === "author" ? "Author Studio" : "Reader Web"}
              </div>
            </div>
          </Link>

          <button
            onClick={toggleBrightness}
            title="Ubah Mode Terang / Gelap"
            style={{
              backgroundColor: tokens.surfaceAlt,
              borderColor: tokens.border,
            }}
            className="p-2 rounded-lg border hover:opacity-80 transition cursor-pointer"
          >
            {brightness === "dark" ? (
              <Sun className="w-4 h-4 text-amber-400" />
            ) : (
              <Moon style={{ color: tokens.accent }} className="w-4 h-4" />
            )}
          </button>
        </div>

        {/* Mode Switcher Pill (Reader <-> Author) */}
        <div className="px-4 pt-4 pb-2">
          <button
            onClick={handleToggleMode}
            disabled={isSwitchingRole}
            style={{
              backgroundColor: tokens.surfaceAlt,
              borderColor: tokens.border,
            }}
            className="w-full px-3.5 py-2.5 rounded-lg border-[1.5px] flex items-center justify-between text-xs font-bold hover:opacity-90 transition cursor-pointer"
          >
            <span className="flex items-center gap-2">
              <ArrowLeftRight
                style={{ color: tokens.accent }}
                className="w-4 h-4"
              />
              <span>
                Mode:{" "}
                <strong style={{ color: tokens.accent }}>
                  {effectiveMode === "author" ? "Author Studio" : "Reader"}
                </strong>
              </span>
            </span>
            <span
              style={{
                backgroundColor: tokens.accent,
                color: "#fff",
              }}
              className="px-2 py-0.5 rounded-md text-[10px] uppercase tracking-wider"
            >
              Ganti
            </span>
          </button>
        </div>

        {/* Primary Navigation */}
        <nav className="flex-1 px-3 py-2 space-y-1 overflow-y-auto">
          <div
            style={{ color: tokens.textSecondary }}
            className="px-3 py-1.5 text-[11px] font-bold uppercase tracking-wider"
          >
            Menu Utama
          </div>
          {mainNav.map((item) => {
            const Icon = item.icon;
            const active = item.match(pathname);
            return (
              <Link
                key={item.href}
                href={item.href}
                style={{
                  backgroundColor: active ? tokens.accent : "transparent",
                  color: active ? "#ffffff" : tokens.textPrimary,
                }}
                className={`flex items-center gap-3 px-3.5 py-2.5 rounded-lg text-sm font-bold transition ${
                  active
                    ? "border border-black/20 shadow-[2px_2px_0px_rgba(29,22,17,0.25)]"
                    : "hover:opacity-80"
                }`}
              >
                <Icon className="w-4 h-4 shrink-0" />
                <span>{item.label}</span>
              </Link>
            );
          })}

          <div
            style={{ color: tokens.textSecondary }}
            className="px-3 pt-4 pb-1.5 text-[11px] font-bold uppercase tracking-wider"
          >
            Fitur & Ekosistem
          </div>
          {secondaryNav.map((item) => {
            const Icon = item.icon;
            const active = pathname.startsWith(item.href);
            return (
              <Link
                key={item.href}
                href={item.href}
                style={{
                  backgroundColor: active ? tokens.surfaceAlt : "transparent",
                  color: active ? tokens.accent : tokens.textSecondary,
                }}
                className="flex items-center justify-between px-3.5 py-2 rounded-lg text-xs font-semibold hover:opacity-90 transition"
              >
                <span className="flex items-center gap-3">
                  <Icon className="w-4 h-4 shrink-0" />
                  <span>{item.label}</span>
                </span>
                {item.badge && item.badge > 0 ? (
                  <span
                    style={{ backgroundColor: tokens.danger }}
                    className="px-1.5 py-0.5 text-[10px] font-extrabold text-white rounded-md"
                  >
                    {item.badge > 99 ? "99+" : item.badge}
                  </span>
                ) : null}
              </Link>
            );
          })}
        </nav>

        {/* User Footer Card */}
        <div
          style={{ borderColor: tokens.border }}
          className="p-4 border-t space-y-3"
        >
          {user ? (
            <>
              <div className="flex items-center justify-between text-xs font-bold px-1">
                <Link
                  href="/wallet"
                  className="flex items-center gap-1.5 hover:underline"
                >
                  <span className="w-2 h-2 rounded-full bg-amber-400" />
                  <span>{coins.toLocaleString("id-ID")} Koin</span>
                </Link>
                <Link
                  href="/missions"
                  style={{ color: tokens.accent }}
                  className="hover:underline"
                >
                  {xp.toLocaleString("id-ID")} XP
                </Link>
              </div>
              <div className="flex items-center justify-between gap-2">
                <Link
                  href="/profile"
                  className="flex items-center gap-2.5 min-w-0 flex-1"
                >
                  {user.avatar_url ? (
                    <img
                      src={resolveMediaUrl(user.avatar_url)}
                      alt={user.name || user.username || "User"}
                      className="w-9 h-9 rounded-full object-cover border"
                      style={{ borderColor: tokens.border }}
                    />
                  ) : (
                    <div
                      style={{ backgroundColor: tokens.accent }}
                      className="w-9 h-9 rounded-full flex items-center justify-center text-white font-bold text-sm shrink-0"
                    >
                      {(user.display_name || user.name || user.username || "U")
                        .charAt(0)
                        .toUpperCase()}
                    </div>
                  )}
                  <div className="min-w-0">
                    <div className="text-xs font-bold truncate">
                      {user.display_name || user.name || user.username}
                    </div>
                    <div
                      style={{ color: tokens.textSecondary }}
                      className="text-[11px] truncate"
                    >
                      @{user.username || user.role}
                    </div>
                  </div>
                </Link>
                <button
                  onClick={async () => {
                    await logout();
                    toast.success("Berhasil keluar");
                    router.push("/login");
                  }}
                  title="Keluar"
                  style={{
                    backgroundColor: tokens.surfaceAlt,
                    color: tokens.danger,
                  }}
                  className="p-2 rounded-lg hover:opacity-80 transition cursor-pointer"
                >
                  <LogOut className="w-4 h-4" />
                </button>
              </div>
            </>
          ) : isInitialized ? (
            <div className="grid grid-cols-2 gap-2">
              <Link
                href="/login"
                className="pop-btn-primary py-2 px-3 text-xs text-center flex items-center justify-center gap-1.5"
              >
                <LogIn className="w-3.5 h-3.5" />
                <span>Masuk</span>
              </Link>
              <Link
                href="/register"
                style={{
                  backgroundColor: tokens.surfaceAlt,
                  borderColor: tokens.border,
                }}
                className="py-2 px-3 text-xs font-bold rounded-xl border text-center hover:opacity-80"
              >
                Daftar
              </Link>
            </div>
          ) : null}
        </div>
      </aside>

      {/* ─── Mobile / Tablet Sticky Top Bar ─── */}
      <header
        style={{
          backgroundColor: tokens.surface,
          borderColor: tokens.border,
        }}
        className="lg:hidden sticky top-0 z-30 border-b px-3 py-2 flex items-center justify-between gap-2"
      >
        <Link
          href={effectiveMode === "author" ? "/author/dashboard" : "/"}
          className="flex shrink-0 items-center gap-2"
          aria-label="Beranda Altverse"
        >
          <div
            style={{ backgroundColor: tokens.accent }}
            className="w-8 h-8 rounded-lg flex items-center justify-center text-white font-black text-sm"
          >
            A
          </div>
          <span className="hidden min-[480px]:inline font-display font-extrabold text-base tracking-tight">
            ALTVERSE
          </span>
        </Link>

        <div className="flex min-w-0 items-center gap-1">
          <button
            onClick={handleToggleMode}
            disabled={isSwitchingRole}
            aria-label={effectiveMode === "author" ? "Beralih ke mode Reader" : "Beralih ke mode Studio"}
            style={{
              backgroundColor: tokens.surfaceAlt,
              borderColor: tokens.border,
              color: tokens.accent,
            }}
            className="min-h-11 min-w-11 justify-center px-2 rounded-lg border text-[11px] font-extrabold flex items-center gap-1 cursor-pointer"
          >
            <ArrowLeftRight className="w-3.5 h-3.5" />
            <span className="hidden min-[360px]:inline">{effectiveMode === "author" ? "Studio" : "Reader"}</span>
          </button>

          <Link
            href="/wallet"
            aria-label={`Dompet, saldo ${coins} koin`}
            style={{
              backgroundColor: tokens.surfaceAlt,
              borderColor: tokens.border,
            }}
            className="min-h-11 min-w-11 justify-center px-1.5 rounded-lg border text-[11px] font-bold flex items-center gap-1"
          >
            <Wallet className="w-3.5 h-3.5 text-amber-400" />
            <span className="max-w-8 truncate tabular-nums" title={`${coins} koin`}>
              {new Intl.NumberFormat("id-ID", { notation: "compact", maximumFractionDigits: 1 }).format(Number(coins) || 0)}
            </span>
          </Link>

          <Link
            href="/notifications"
            aria-label={unreadCount > 0 ? `Notifikasi, ${unreadCount} belum dibaca` : "Notifikasi"}
            style={{
              backgroundColor: tokens.surfaceAlt,
              borderColor: tokens.border,
            }}
            className="relative flex min-h-11 min-w-11 items-center justify-center rounded-lg border"
          >
            <Bell className="w-4 h-4" />
            {unreadCount > 0 && (
              <span
                style={{ backgroundColor: tokens.danger }}
                className="absolute -top-1 -right-1 w-4 h-4 rounded-full text-[9px] font-bold text-white flex items-center justify-center"
              >
                {unreadCount > 9 ? "9+" : unreadCount}
              </span>
            )}
          </Link>

          <button
            onClick={toggleBrightness}
            aria-label={brightness === "dark" ? "Gunakan tema terang" : "Gunakan tema gelap"}
            style={{
              backgroundColor: tokens.surfaceAlt,
              borderColor: tokens.border,
            }}
            className="flex min-h-11 min-w-11 items-center justify-center rounded-lg border cursor-pointer"
          >
            {brightness === "dark" ? (
              <Sun className="w-4 h-4 text-amber-400" />
            ) : (
              <Moon style={{ color: tokens.accent }} className="w-4 h-4" />
            )}
          </button>

          <Link
            href="/settings"
            aria-label="Pengaturan"
            style={{
              backgroundColor: tokens.surfaceAlt,
              borderColor: tokens.border,
            }}
            className="flex min-h-11 min-w-11 items-center justify-center rounded-lg border"
          >
            <Settings className="w-4 h-4" />
          </Link>
        </div>
      </header>

      {/* ─── Main Content Stage ─── */}
      <main className="flex-1 lg:pl-68 pb-20 lg:pb-8 min-w-0">
        <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8 py-5">
          {children}
        </div>
      </main>

      {/* ─── Mobile Bottom Navigation Dock ─── */}
      <div className="lg:hidden fixed bottom-0 inset-x-0 z-30 p-2.5 sm:p-3 pointer-events-none">
        <nav
          style={{
            backgroundColor: tokens.surface,
            borderColor: tokens.border,
          }}
          className="pointer-events-auto max-w-lg mx-auto rounded-2xl border-[1.5px] shadow-[0px_4px_16px_rgba(29,22,17,0.25)] px-2 py-1.5 flex items-center justify-around select-none"
        >
          {mainNav.map((item) => {
            const Icon = item.icon;
            const active = item.match(pathname);
            return (
              <Link
                key={item.href}
                href={item.href}
                style={{
                  backgroundColor: active ? tokens.accent : "transparent",
                  color: active ? "#ffffff" : tokens.textSecondary,
                }}
                className={`flex items-center gap-1.5 py-1.5 px-3 rounded-xl text-xs font-bold transition ${
                  active
                    ? "shadow-[2px_2px_0px_rgba(29,22,17,0.25)]"
                    : "hover:opacity-80"
                }`}
              >
                <Icon className="w-4 h-4 shrink-0" />
                {active && (
                  <span className="font-display font-extrabold text-[11px] whitespace-nowrap">
                    {item.label}
                  </span>
                )}
              </Link>
            );
          })}
        </nav>
      </div>
    </div>
  );
}

