"use client";

import Link from "next/link";
import { usePathname, useRouter } from "next/navigation";
import { useQueryClient } from "@tanstack/react-query";
import { cn } from "@/lib/utils";
import { api } from "@/lib/api";
import { useAuthStore } from "@/lib/auth-store";
import {
  LayoutDashboard,
  Users,
  BookOpen,
  AlertCircle,
  Wallet,
  Settings,
  LogOut,
  TrendingUp,
  Trophy,
  Megaphone,
  ClipboardList,
} from "lucide-react";
import { Button } from "@/components/ui/button";
import { toast } from "sonner";

const nav = [
  { href: "/dashboard",             label: "Dashboard",   icon: LayoutDashboard },
  { href: "/dashboard/users",       label: "Users",       icon: Users },
  { href: "/dashboard/content",     label: "Content",     icon: BookOpen },
  { href: "/dashboard/reports",     label: "Reports",     icon: AlertCircle },
  { href: "/dashboard/withdrawals", label: "Withdrawals", icon: Wallet },
  { href: "/dashboard/finance",     label: "Finance",     icon: TrendingUp },
  { href: "/dashboard/seasons",     label: "Seasons",     icon: Trophy },
  { href: "/dashboard/broadcast",   label: "Broadcast",   icon: Megaphone },
  { href: "/dashboard/audit",       label: "Audit Log",   icon: ClipboardList },
  { href: "/dashboard/settings",    label: "Settings",    icon: Settings },
];

export function Sidebar() {
  const pathname = usePathname();
  const router = useRouter();
  const qc = useQueryClient();
  const { user, clearAuth } = useAuthStore();

  function handleLogout() {
    // Capture bearer header synchronously before clearing local storage so the
    // backend still revokes active sessions without blocking navigation.
    const token =
      typeof window !== "undefined" ? localStorage.getItem("admin_token") : null;
    void api
      .post(
        "/auth/logout",
        undefined,
        token ? { headers: { Authorization: `Bearer ${token}` } } : undefined
      )
      .catch(() => {});
    clearAuth();
    qc.clear();
    toast.success("Logged out");
    router.replace("/login");
  }

  return (
    <aside className="flex w-full shrink-0 flex-col border-b bg-card md:h-dvh md:w-60 md:border-b-0 md:border-r">
      {/* Brand */}
      <div className="flex h-12 shrink-0 items-center gap-2 border-b px-5 md:h-16">
        <BookOpen className="h-5 w-5 text-primary" />
        <span className="font-bold text-lg leading-tight">AltVerse<br />
          <span className="text-xs font-normal text-muted-foreground">Admin Panel</span>
        </span>
      </div>

      {/* Navigation */}
      <nav className="flex gap-1 overflow-x-auto px-3 py-2 md:block md:flex-1 md:space-y-0.5 md:overflow-x-hidden md:overflow-y-auto md:py-4">
        {nav.map(({ href, label, icon: Icon }) => (
          <Link
            key={href}
            href={href}
            className={cn(
              "flex shrink-0 items-center gap-3 rounded-md px-3 py-2 text-sm font-medium whitespace-nowrap transition-colors",
              pathname === href
                ? "bg-primary text-primary-foreground"
                : "text-muted-foreground hover:bg-accent hover:text-foreground"
            )}
          >
            <Icon size={16} />
            {label}
          </Link>
        ))}
      </nav>

      {/* User + Logout */}
      <div className="flex items-center justify-between gap-3 border-t px-4 py-2 md:block md:py-3">
        <p className="truncate text-xs font-medium">{user?.name}</p>
        <p className="hidden truncate text-xs text-muted-foreground md:block">{user?.email}</p>
        <Button
          variant="ghost"
          size="sm"
          className="w-auto shrink-0 justify-start gap-2 text-destructive hover:bg-destructive/10 md:mt-2 md:w-full"
          onClick={handleLogout}
        >
          <LogOut size={14} />
          Logout
        </Button>
      </div>
    </aside>
  );
}
