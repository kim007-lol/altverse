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
  SlidersHorizontal,
  X,
} from "lucide-react";
import { toast } from "sonner";
import { LanguageSwitcher } from "@/components/shared/language-switcher";
import { useAuthStore } from "@/lib/auth-store";
import { useThemeStore } from "@/lib/theme-store";
import {
  apiGet,
  applyMediaFallbackOnError,
  getCached,
  resolveMediaUrl,
} from "@/lib/api-client";
import { useTranslation } from "@/lib/use-translation";

export function AppShell({ children }: { children: React.ReactNode }) {
  const pathname = usePathname();
  const router = useRouter();
  const { user, activeMode, setActiveMode, switchRole, logout, isInitialized } =
    useAuthStore();
  const { brightness, toggleBrightness, tokens } = useThemeStore();
  const { t, formatNumber, formatCompactNumber } = useTranslation();

  const [unreadCount, setUnreadCount] = useState<number>(() => {
    const cached = getCached("notifications/unread-count");
    return Number(cached?.data?.unread_count ?? cached?.data?.count ?? 0);
  });
  const [isSwitchingRole, setIsSwitchingRole] = useState(false);
  const [quickMenuOpen, setQuickMenuOpen] = useState(false);

  const isAuthorRoute =
    pathname.startsWith("/author/") || pathname === "/author";
  const effectiveMode = isAuthorRoute ? "author" : activeMode;

  useEffect(() => {
    setQuickMenuOpen(false);
  }, [pathname]);

  useEffect(() => {
    if (!quickMenuOpen) return;
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === "Escape") setQuickMenuOpen(false);
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [quickMenuOpen]);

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
      toast.info(t.nav.loginToAuthorToast);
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
            ? t.nav.switchedToAuthorToast
            : t.nav.switchedToReaderToast
        );
      }
      setQuickMenuOpen(false);
      router.push(nextMode === "author" ? "/author/dashboard" : "/");
    } finally {
      setIsSwitchingRole(false);
    }
  };

  const readerTabs = [
    { href: "/", label: t.nav.home, icon: Home, match: (p: string) => p === "/" },
    {
      href: "/search",
      label: t.nav.explore,
      icon: Search,
      match: (p: string) => p.startsWith("/search"),
    },
    {
      href: "/library",
      label: t.nav.library,
      icon: BookMarked,
      match: (p: string) => p.startsWith("/library"),
    },
    {
      href: "/leaderboard",
      label: t.nav.leaderboard,
      icon: Trophy,
      match: (p: string) => p.startsWith("/leaderboard"),
    },
    {
      href: "/profile",
      label: t.nav.profile,
      icon: User,
      match: (p: string) => p.startsWith("/profile"),
    },
  ];

  const authorTabs = [
    {
      href: "/author/dashboard",
      label: t.nav.dashboard,
      icon: LayoutDashboard,
      match: (p: string) => p === "/author/dashboard",
    },
    {
      href: "/author/series",
      label: t.nav.mySeries,
      icon: Layers,
      match: (p: string) => p.startsWith("/author/series"),
    },
    {
      href: "/author/builder",
      label: t.nav.authorStudio,
      icon: Wand2,
      match: (p: string) =>
        p.startsWith("/author/builder") || p.startsWith("/author/episodes"),
    },
    {
      href: "/author/analytics",
      label: t.nav.analytics,
      icon: BarChart3,
      match: (p: string) => p.startsWith("/author/analytics"),
    },
    {
      href: "/profile",
      label: t.nav.profile,
      icon: User,
      match: (p: string) => p.startsWith("/profile"),
    },
  ];

  const mainNav = effectiveMode === "author" ? authorTabs : readerTabs;

  const secondaryNav =
    effectiveMode === "author"
      ? [
          { href: "/author/pro", label: t.nav.authorPro, icon: Sparkles },
          {
            href: "/author/withdrawals",
            label: t.nav.withdrawals,
            icon: Banknote,
          },
          { href: "/wallet", label: t.nav.walletAndCoins, icon: Wallet },
          {
            href: "/notifications",
            label: t.nav.notifications,
            icon: Bell,
            badge: unreadCount,
          },
          { href: "/settings", label: t.nav.settingsAndTheme, icon: Settings },
        ]
      : [
          { href: "/wallet", label: t.nav.walletAndTopup, icon: Wallet },
          { href: "/author/pro", label: t.nav.authorPro, icon: Sparkles },
          { href: "/missions", label: t.nav.missionsAndXp, icon: Target },
          { href: "/badges", label: t.nav.badges, icon: Award },
          { href: "/activity", label: t.nav.activity, icon: Activity },
          {
            href: "/notifications",
            label: t.nav.notifications,
            icon: Bell,
            badge: unreadCount,
          },
          { href: "/settings", label: t.nav.settingsAndTheme, icon: Settings },
        ];

  const coins = user?.coins ?? user?.coin_balance ?? 0;
  const xp = user?.exp_points ?? user?.xp ?? user?.lifetime_xp ?? 0;

  return (
    <div className="min-h-dvh flex flex-col lg:flex-row">
      {/* Tablet Icon Rail (lg:w-20) -> Full Desktop Sidebar (xl:w-68) */}
      <aside
        style={{
          backgroundColor: tokens.surface,
          borderColor: tokens.border,
        }}
        className="hidden lg:flex lg:w-20 xl:w-68 lg:flex-col lg:fixed lg:inset-y-0 lg:left-0 border-r z-40 select-none transition-[width] duration-200"
      >
        {/* Brand Header */}
        <div
          style={{ borderColor: tokens.border }}
          className="px-3 xl:px-4 py-3 border-b flex flex-col gap-2.5"
        >
          <div className="flex items-center justify-center xl:justify-between gap-2">
            <Link
              href={effectiveMode === "author" ? "/author/dashboard" : "/"}
              className="flex items-center gap-2.5 min-w-0"
              title="ALTVERSE"
            >
              <div
                style={{
                  backgroundColor: tokens.accent,
                  borderColor: "rgba(29, 22, 17, 0.25)",
                }}
                className="w-9 h-9 rounded-lg border flex items-center justify-center text-white font-black text-lg shadow-[2px_2px_0px_rgba(29,22,17,0.28)] shrink-0"
              >
                A
              </div>
              <div className="hidden xl:block min-w-0">
                <div className="font-display font-extrabold text-base leading-tight tracking-tight whitespace-nowrap">
                  ALTVERSE
                </div>
                <div
                  style={{ color: tokens.textSecondary }}
                  className="text-[10px] font-semibold uppercase tracking-wider whitespace-nowrap"
                >
                  {effectiveMode === "author"
                    ? t.nav.authorStudio
                    : t.nav.readerWeb}
                </div>
              </div>
            </Link>

            <button
              onClick={toggleBrightness}
              title={t.nav.toggleThemeTitle}
              aria-label={
                brightness === "dark" ? t.nav.useLightTheme : t.nav.useDarkTheme
              }
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
              }}
              className="hidden xl:inline-flex p-2 rounded-lg border hover:opacity-80 transition cursor-pointer shrink-0"
            >
              {brightness === "dark" ? (
                <Sun className="w-4 h-4 text-amber-400" />
              ) : (
                <Moon style={{ color: tokens.accent }} className="w-4 h-4" />
              )}
            </button>
          </div>
          <div className="hidden xl:flex items-center justify-end">
            <LanguageSwitcher variant="compact" />
          </div>
        </div>

        {/* Mode Switcher Pill (Reader <-> Author) */}
        <div className="px-2.5 xl:px-4 pt-3.5 pb-2">
          <button
            onClick={handleToggleMode}
            disabled={isSwitchingRole}
            title={
              effectiveMode === "author"
                ? t.nav.switchToReaderAria
                : t.nav.switchToStudioAria
            }
            aria-label={
              effectiveMode === "author"
                ? t.nav.switchToReaderAria
                : t.nav.switchToStudioAria
            }
            style={{
              backgroundColor: tokens.surfaceAlt,
              borderColor: tokens.border,
            }}
            className="w-full min-h-10 px-2 xl:px-3.5 py-2 rounded-lg border-[1.5px] flex items-center justify-center xl:justify-between text-xs font-bold hover:opacity-90 transition cursor-pointer"
          >
            <span className="flex items-center gap-2">
              <ArrowLeftRight
                style={{ color: tokens.accent }}
                className="w-4 h-4 shrink-0"
              />
              <span className="hidden xl:inline">
                {t.nav.modeLabel}{" "}
                <strong style={{ color: tokens.accent }}>
                  {effectiveMode === "author"
                    ? t.nav.authorStudio
                    : t.nav.reader}
                </strong>
              </span>
            </span>
            <span
              style={{
                backgroundColor: tokens.accent,
                color: "#fff",
              }}
              className="hidden xl:inline px-2 py-0.5 rounded-md text-[10px] uppercase tracking-wider"
            >
              {t.nav.switchBtn}
            </span>
          </button>
        </div>

        {/* Primary & Secondary Navigation */}
        <nav className="flex-1 px-2.5 xl:px-3 py-2 space-y-1 overflow-y-auto no-scrollbar">
          <div
            style={{ color: tokens.textSecondary }}
            className="hidden xl:block px-3 py-1.5 text-[11px] font-bold uppercase tracking-wider"
          >
            {t.nav.mainMenu}
          </div>
          {mainNav.map((item) => {
            const Icon = item.icon;
            const active = item.match(pathname);
            return (
              <Link
                key={item.href}
                href={item.href}
                title={item.label}
                aria-label={item.label}
                style={{
                  backgroundColor: active ? tokens.accent : "transparent",
                  color: active ? "#ffffff" : tokens.textPrimary,
                }}
                className={`flex items-center justify-center xl:justify-start gap-3 px-2.5 xl:px-3.5 py-2.5 rounded-lg text-sm font-bold transition ${
                  active
                    ? "border border-black/20 shadow-[2px_2px_0px_rgba(29,22,17,0.25)]"
                    : "hover:opacity-80"
                }`}
              >
                <Icon className="w-4 h-4 shrink-0" />
                <span className="hidden xl:inline truncate">{item.label}</span>
              </Link>
            );
          })}

          <div
            style={{ borderColor: tokens.border }}
            className="my-2 border-t xl:hidden"
          />

          <div
            style={{ color: tokens.textSecondary }}
            className="hidden xl:block px-3 pt-4 pb-1.5 text-[11px] font-bold uppercase tracking-wider"
          >
            {t.nav.featuresAndEcosystem}
          </div>
          {secondaryNav.map((item) => {
            const Icon = item.icon;
            const active = pathname.startsWith(item.href);
            return (
              <Link
                key={item.href}
                href={item.href}
                title={item.label}
                aria-label={item.label}
                style={{
                  backgroundColor: active ? tokens.surfaceAlt : "transparent",
                  color: active ? tokens.accent : tokens.textSecondary,
                }}
                className="relative flex items-center justify-center xl:justify-between px-2.5 xl:px-3.5 py-2.5 xl:py-2 rounded-lg text-xs font-semibold hover:opacity-90 transition"
              >
                <span className="flex items-center gap-3">
                  <Icon className="w-4 h-4 shrink-0" />
                  <span className="hidden xl:inline truncate">{item.label}</span>
                </span>
                {item.badge && item.badge > 0 ? (
                  <span
                    style={{ backgroundColor: tokens.danger }}
                    className="xl:static absolute top-1 right-1 px-1.5 py-0.5 text-[9px] xl:text-[10px] font-extrabold text-white rounded-md"
                  >
                    {item.badge > 99 ? "99+" : item.badge}
                  </span>
                ) : null}
              </Link>
            );
          })}

          {/* Compact tablet rail theme button */}
          <div className="pt-2 flex justify-center xl:hidden">
            <button
              onClick={toggleBrightness}
              title={t.nav.toggleThemeTitle}
              aria-label={
                brightness === "dark" ? t.nav.useLightTheme : t.nav.useDarkTheme
              }
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
              }}
              className="p-2.5 rounded-lg border hover:opacity-80 transition cursor-pointer"
            >
              {brightness === "dark" ? (
                <Sun className="w-4 h-4 text-amber-400" />
              ) : (
                <Moon style={{ color: tokens.accent }} className="w-4 h-4" />
              )}
            </button>
          </div>
        </nav>

        {/* User Footer Card */}
        <div
          style={{ borderColor: tokens.border }}
          className="p-3 xl:p-4 border-t space-y-3"
        >
          {user ? (
            <>
              <div className="hidden xl:flex items-center justify-between text-xs font-bold px-1">
                <Link
                  href="/wallet"
                  className="flex items-center gap-1.5 hover:underline"
                >
                  <span className="w-2 h-2 rounded-full bg-amber-400" />
                  <span>
                    {formatNumber(coins)} {t.common.coins}
                  </span>
                </Link>
                <Link
                  href="/missions"
                  style={{ color: tokens.accent }}
                  className="hover:underline"
                >
                  {formatNumber(xp)} {t.common.xp}
                </Link>
              </div>
              <div className="flex items-center justify-center xl:justify-between gap-2">
                <Link
                  href="/profile"
                  title={user.display_name || user.name || user.username}
                  className="flex items-center gap-2.5 min-w-0 xl:flex-1"
                >
                  {user.avatar_url ? (
                    <img
                      src={resolveMediaUrl(user.avatar_url)}
                      alt={user.name || user.username || "User"}
                      onError={(e) => applyMediaFallbackOnError(e.currentTarget)}
                      className="w-9 h-9 rounded-full object-cover border shrink-0"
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
                  <div className="hidden xl:block min-w-0">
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
                    toast.success(t.nav.signedOutToast);
                    router.push("/login");
                  }}
                  title={t.nav.signOut}
                  aria-label={t.nav.signOut}
                  style={{
                    backgroundColor: tokens.surfaceAlt,
                    color: tokens.danger,
                  }}
                  className="hidden xl:flex p-2 rounded-lg hover:opacity-80 transition cursor-pointer"
                >
                  <LogOut className="w-4 h-4" />
                </button>
              </div>
            </>
          ) : isInitialized ? (
            <div className="grid grid-cols-1 xl:grid-cols-2 gap-2">
              <Link
                href="/login"
                title={t.nav.signIn}
                className="pop-btn-primary py-2 px-2.5 text-xs text-center flex items-center justify-center gap-1.5"
              >
                <LogIn className="w-3.5 h-3.5 shrink-0" />
                <span className="hidden xl:inline">{t.nav.signIn}</span>
              </Link>
              <Link
                href="/register"
                style={{
                  backgroundColor: tokens.surfaceAlt,
                  borderColor: tokens.border,
                }}
                className="hidden xl:block py-2 px-3 text-xs font-bold rounded-xl border text-center hover:opacity-80"
              >
                {t.nav.signUp}
              </Link>
            </div>
          ) : null}
        </div>
      </aside>

      {/* Mobile / Tablet Sticky Top Bar (Streamlined to 4 crisp controls) */}
      <header
        style={{
          backgroundColor: tokens.surface,
          borderColor: tokens.border,
        }}
        className="lg:hidden sticky top-0 z-30 border-b px-3.5 py-2 flex items-center justify-between gap-2 backdrop-blur-md shadow-2xs"
      >
        <Link
          href={effectiveMode === "author" ? "/author/dashboard" : "/"}
          className="flex shrink-0 items-center gap-2"
          aria-label={t.nav.altverseHomeAria}
        >
          <div
            style={{ backgroundColor: tokens.accent }}
            className="w-9 h-9 rounded-xl flex items-center justify-center text-white font-black text-base shadow-[2px_2px_0px_rgba(29,22,17,0.22)]"
          >
            A
          </div>
          <div className="min-w-0">
            <span className="font-display font-extrabold text-base tracking-tight block leading-none">
              ALTVERSE
            </span>
            <span
              style={{ color: tokens.textSecondary }}
              className="text-[10px] font-bold uppercase tracking-wider block mt-0.5"
            >
              {effectiveMode === "author" ? t.nav.studio : t.nav.reader}
            </span>
          </div>
        </Link>

        <div className="flex items-center gap-1.5 shrink-0">
          <Link
            href="/wallet"
            aria-label={`${t.nav.walletAriaPrefix} ${coins} ${t.common.coins}`}
            style={{
              backgroundColor: tokens.surfaceAlt,
              borderColor: tokens.border,
            }}
            className="min-h-11 px-2.5 rounded-xl border text-xs font-extrabold inline-flex items-center gap-1.5"
          >
            <Wallet className="w-4 h-4 text-amber-500 shrink-0" />
            <span
              className="tabular-nums"
              title={`${coins} ${t.common.coins}`}
            >
              {formatCompactNumber(Number(coins) || 0)}
            </span>
          </Link>

          <Link
            href="/notifications"
            aria-label={
              unreadCount > 0
                ? `${t.nav.notifications}, ${unreadCount} ${t.nav.notificationsUnreadAria}`
                : t.nav.notifications
            }
            style={{
              backgroundColor: tokens.surfaceAlt,
              borderColor: tokens.border,
            }}
            className="relative flex min-h-11 min-w-11 items-center justify-center rounded-xl border"
          >
            <Bell className="w-4 h-4" />
            {unreadCount > 0 && (
              <span
                style={{ backgroundColor: tokens.danger }}
                className="absolute -top-1 -right-1 min-w-4 h-4 px-1 rounded-full text-[9px] font-bold text-white flex items-center justify-center"
              >
                {unreadCount > 9 ? "9+" : unreadCount}
              </span>
            )}
          </Link>

          <button
            type="button"
            onClick={() => setQuickMenuOpen(true)}
            aria-label={t.nav.quickMenu}
            aria-expanded={quickMenuOpen}
            style={{
              backgroundColor: tokens.surfaceAlt,
              borderColor: tokens.border,
            }}
            className="flex min-h-11 min-w-11 items-center justify-center rounded-xl border cursor-pointer"
          >
            <SlidersHorizontal className="w-4 h-4" />
          </button>
        </div>
      </header>

      {/* Mobile Quick Menu Bottom Sheet */}
      {quickMenuOpen && (
        <div
          role="dialog"
          aria-modal="true"
          aria-label={t.nav.quickMenu}
          className="lg:hidden fixed inset-0 z-50 bg-black/65 backdrop-blur-xs flex items-end justify-center"
          onClick={() => setQuickMenuOpen(false)}
        >
          <div
            onClick={(e) => e.stopPropagation()}
            style={{
              backgroundColor: tokens.surface,
              borderColor: tokens.border,
            }}
            className="w-full max-w-lg rounded-t-2xl border-t-[1.5px] border-x-[1.5px] p-5 space-y-4 shadow-2xl pb-safe"
          >
            <div className="flex items-center justify-between">
              <div className="font-display font-extrabold text-base">
                {t.nav.quickMenu}
              </div>
              <button
                type="button"
                onClick={() => setQuickMenuOpen(false)}
                aria-label={t.common.close}
                style={{
                  backgroundColor: tokens.surfaceAlt,
                  borderColor: tokens.border,
                }}
                className="w-10 h-10 rounded-xl border flex items-center justify-center cursor-pointer"
              >
                <X className="w-4 h-4" />
              </button>
            </div>

            {/* Mode Switcher */}
            <button
              type="button"
              onClick={handleToggleMode}
              disabled={isSwitchingRole}
              style={{
                backgroundColor: tokens.surfaceAlt,
                borderColor: tokens.border,
              }}
              className="w-full min-h-12 px-4 py-2.5 rounded-xl border-[1.5px] flex items-center justify-between text-xs font-bold cursor-pointer"
            >
              <span className="flex items-center gap-2.5">
                <ArrowLeftRight
                  style={{ color: tokens.accent }}
                  className="w-4 h-4"
                />
                <span>
                  {t.nav.modeLabel}{" "}
                  <strong style={{ color: tokens.accent }}>
                    {effectiveMode === "author"
                      ? t.nav.authorStudio
                      : t.nav.reader}
                  </strong>
                </span>
              </span>
              <span
                style={{ backgroundColor: tokens.accent, color: "#fff" }}
                className="px-2.5 py-1 rounded-lg text-[11px] font-extrabold uppercase"
              >
                {t.nav.switchBtn}
              </span>
            </button>

            {/* Theme + Language Row */}
            <div className="grid grid-cols-2 gap-2.5">
              <button
                type="button"
                onClick={toggleBrightness}
                style={{
                  backgroundColor: tokens.surfaceAlt,
                  borderColor: tokens.border,
                }}
                className="min-h-12 px-3.5 rounded-xl border text-xs font-bold flex items-center justify-center gap-2 cursor-pointer"
              >
                {brightness === "dark" ? (
                  <>
                    <Sun className="w-4 h-4 text-amber-400" />
                    <span>{t.nav.useLightTheme}</span>
                  </>
                ) : (
                  <>
                    <Moon
                      style={{ color: tokens.accent }}
                      className="w-4 h-4"
                    />
                    <span>{t.nav.useDarkTheme}</span>
                  </>
                )}
              </button>

              <div
                style={{
                  backgroundColor: tokens.surfaceAlt,
                  borderColor: tokens.border,
                }}
                className="min-h-12 px-3 rounded-xl border flex items-center justify-center"
              >
                <LanguageSwitcher variant="compact" />
              </div>
            </div>

            {/* Quick Ecosystem Links */}
            <div className="grid grid-cols-2 gap-2">
              {secondaryNav.map((item) => {
                const Icon = item.icon;
                return (
                  <Link
                    key={item.href}
                    href={item.href}
                    onClick={() => setQuickMenuOpen(false)}
                    style={{
                      backgroundColor: tokens.surfaceAlt,
                      borderColor: tokens.border,
                    }}
                    className="min-h-11 px-3 py-2 rounded-xl border text-xs font-bold flex items-center gap-2"
                  >
                    <Icon
                      style={{ color: tokens.accent }}
                      className="w-4 h-4 shrink-0"
                    />
                    <span className="truncate">{item.label}</span>
                  </Link>
                );
              })}
            </div>

            {/* Auth row */}
            {user ? (
              <button
                type="button"
                onClick={async () => {
                  setQuickMenuOpen(false);
                  await logout();
                  toast.success(t.nav.signedOutToast);
                  router.push("/login");
                }}
                style={{
                  backgroundColor: tokens.surfaceAlt,
                  borderColor: tokens.border,
                  color: tokens.danger,
                }}
                className="w-full min-h-11 rounded-xl border text-xs font-extrabold flex items-center justify-center gap-2 cursor-pointer"
              >
                <LogOut className="w-4 h-4" />
                <span>{t.nav.signOut}</span>
              </button>
            ) : (
              <div className="grid grid-cols-2 gap-2">
                <Link
                  href="/login"
                  onClick={() => setQuickMenuOpen(false)}
                  className="pop-btn-primary min-h-11 text-xs flex items-center justify-center gap-1.5"
                >
                  <LogIn className="w-4 h-4" />
                  <span>{t.nav.signIn}</span>
                </Link>
                <Link
                  href="/register"
                  onClick={() => setQuickMenuOpen(false)}
                  className="pop-btn-outline min-h-11 text-xs flex items-center justify-center"
                >
                  {t.nav.signUp}
                </Link>
              </div>
            )}
          </div>
        </div>
      )}

      {/* Main Content Stage */}
      <main className="flex-1 lg:pl-20 xl:pl-68 pb-24 lg:pb-10 min-w-0">
        <div className="max-w-[1440px] mx-auto px-4 sm:px-6 lg:px-8 py-5">
          {children}
        </div>
      </main>

      {/* Mobile Bottom Navigation Dock (Icons + Labels on ALL items, 48px+ targets) */}
      <div className="lg:hidden fixed bottom-0 inset-x-0 z-30 px-2.5 pt-1.5 pb-safe pointer-events-none">
        <nav
          aria-label={t.nav.mainMenu}
          style={{
            backgroundColor: tokens.surface,
            borderColor: tokens.border,
          }}
          className="pointer-events-auto max-w-lg mx-auto rounded-2xl border-[1.5px] shadow-[0px_6px_22px_rgba(29,22,17,0.28)] px-1.5 py-1 flex items-center justify-between gap-1 select-none"
        >
          {mainNav.map((item) => {
            const Icon = item.icon;
            const active = item.match(pathname);
            return (
              <Link
                key={item.href}
                href={item.href}
                aria-current={active ? "page" : undefined}
                style={{
                  backgroundColor: active ? tokens.accent : "transparent",
                  color: active ? "#ffffff" : tokens.textSecondary,
                }}
                className={`flex-1 min-h-12 flex flex-col items-center justify-center gap-0.5 py-1 px-1 rounded-xl transition ${
                  active
                    ? "shadow-[2px_2px_0px_rgba(29,22,17,0.22)]"
                    : "hover:opacity-85"
                }`}
              >
                <Icon className="w-4 h-4 shrink-0" />
                <span className="font-display font-extrabold text-[10px] leading-tight truncate max-w-full">
                  {item.label}
                </span>
              </Link>
            );
          })}
        </nav>
      </div>
    </div>
  );
}
