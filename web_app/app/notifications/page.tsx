"use client";

import React, { useEffect, useState } from "react";
import { useRouter } from "next/navigation";
import { ArrowRight, Bell, CheckCheck, Trash2 } from "lucide-react";
import { toast } from "sonner";
import { AppShell } from "@/components/layout/app-shell";
import {
  apiDelete,
  apiGet,
  apiPost,
  getCached,
} from "@/lib/api-client";
import { useAuthStore } from "@/lib/auth-store";
import { resolveWebNotificationTarget } from "@/lib/notification-target";
import { translateServerMessage } from "@/lib/i18n";
import { useThemeStore } from "@/lib/theme-store";
import { useTranslation } from "@/lib/use-translation";

export default function NotificationsPage() {
  const router = useRouter();
  const { user } = useAuthStore();
  const tokens = useThemeStore((s) => s.tokens);
  const { t, locale, formatDate } = useTranslation();

  const localizeActionLabel = (label: string): string => {
    switch (label) {
      case "Baca Episode":
        return t.notifications.actionReadEpisode;
      case "Lihat Series":
        return t.notifications.actionViewSeries;
      case "Baca Series":
        return t.notifications.actionReadSeries;
      case "Buka Episode":
        return t.notifications.actionOpenEpisode;
      case "Lihat Profil":
        return t.notifications.actionViewProfile;
      case "Lihat Pengikut":
        return t.notifications.actionViewFollowers;
      case "Lihat Pengirim":
        return t.notifications.actionViewSender;
      case "Lihat Dompet":
        return t.notifications.actionViewWallet;
      case "Lihat Lencana":
        return t.notifications.actionViewBadges;
      case "Lihat Misi":
        return t.notifications.actionViewMissions;
      case "Lihat Penarikan":
        return t.notifications.actionViewWithdrawals;
      case "Lihat Author Pro":
        return t.notifications.actionViewAuthorPro;
      case "Lihat Author":
        return t.notifications.actionViewAuthor;
      case "Lihat Laporan":
        return t.notifications.actionViewReports;
      case "Buka Aktivitas":
        return t.notifications.actionOpenActivity;
      case "Buka":
        return t.notifications.actionOpen;
      default:
        return label;
    }
  };

  const extractList = (d: any): any[] => {
    if (!d) return [];
    if (Array.isArray(d)) return d;
    if (Array.isArray(d.data)) return d.data;
    if (Array.isArray(d.notifications)) return d.notifications;
    if (Array.isArray(d.items)) return d.items;
    return [];
  };

  const cached = getCached("notifications");
  const [notifications, setNotifications] = useState<any[]>(() =>
    extractList(cached?.data)
  );
  const [isLoading, setIsLoading] = useState<boolean>(
    extractList(cached?.data).length === 0
  );

  const loadNotifications = async (force = false) => {
    const res = await apiGet("notifications", undefined, {
      forceRefresh: force,
    });
    if (res.success) {
      setNotifications(extractList(res.data));
    }
    setIsLoading(false);
  };

  useEffect(() => {
    if (!user) {
      setIsLoading(false);
      return;
    }
    loadNotifications(true);
  }, [user, locale]);

  const handleMarkRead = async (id: number | string) => {
    await apiPost(`notifications/${id}/read`, {});
    setNotifications((prev) =>
      prev.map((n) => (n.id === id ? { ...n, is_read: true } : n))
    );
  };

  const handleMarkAllRead = async () => {
    const res = await apiPost("notifications/read-all", {});
    if (res.success) {
      setNotifications((prev) => prev.map((n) => ({ ...n, is_read: true })));
      toast.success(t.notifications.allMarkedReadToast);
    }
  };

  const handleCleanup = async () => {
    const res = await apiDelete("notifications/cleanup");
    if (res.success) {
      loadNotifications(true);
      toast.success(t.notifications.cleanedUpToast);
    }
  };

  return (
    <AppShell>
      <div className="space-y-6 max-w-3xl mx-auto">
        <div className="flex items-center justify-between gap-4 flex-wrap">
          <div>
            <h1 className="font-display text-2xl font-extrabold flex items-center gap-2">
              <Bell style={{ color: tokens.accent }} className="w-6 h-6" />
              <span>{t.notifications.title}</span>
            </h1>
            <p style={{ color: tokens.textSecondary }} className="text-xs">
              {t.notifications.subtitle}
            </p>
          </div>

          <div className="flex items-center gap-2">
            <button
              onClick={handleMarkAllRead}
              style={{
                backgroundColor: tokens.surface,
                borderColor: tokens.border,
              }}
              className="px-3.5 py-2 rounded-xl border text-xs font-bold flex items-center gap-1.5 cursor-pointer"
            >
              <CheckCheck className="w-4 h-4" />
              <span>{t.notifications.markAllRead}</span>
            </button>
            <button
              onClick={handleCleanup}
              style={{
                backgroundColor: tokens.surface,
                borderColor: tokens.border,
                color: tokens.danger,
              }}
              className="px-3.5 py-2 rounded-xl border text-xs font-bold flex items-center gap-1.5 cursor-pointer"
            >
              <Trash2 className="w-4 h-4" />
              <span>{t.notifications.cleanUp}</span>
            </button>
          </div>
        </div>

        <div className="pop-card divide-y" style={{ borderColor: tokens.border }}>
          {isLoading ? (
            <div className="p-8 text-center text-xs">{t.notifications.loading}</div>
          ) : notifications.length === 0 ? (
            <div
              style={{ color: tokens.textSecondary }}
              className="p-10 text-center text-xs"
            >
              {t.notifications.empty}
            </div>
          ) : (
            notifications.map((n: any, idx: number) => {
              const unread = !n.is_read && !n.read_at;
              const target = resolveWebNotificationTarget(
                n,
                user?.role || "reader"
              );
              const handleOpen = () => {
                if (unread && n.id) {
                  void handleMarkRead(n.id);
                }
                if (target) {
                  router.push(target.href);
                }
              };
              return (
                <div
                  key={n.id ?? idx}
                  onClick={handleOpen}
                  role={target ? "button" : undefined}
                  tabIndex={target ? 0 : undefined}
                  onKeyDown={(e) => {
                    if (target && (e.key === "Enter" || e.key === " ")) {
                      e.preventDefault();
                      handleOpen();
                    }
                  }}
                  style={{
                    backgroundColor: unread ? tokens.surfaceAlt : "transparent",
                  }}
                  className="p-4 flex items-start justify-between gap-4 cursor-pointer hover:opacity-90 transition"
                >
                  <div className="space-y-1 flex-1 min-w-0">
                    <div className="text-xs sm:text-sm font-extrabold flex items-center gap-2">
                      {unread && (
                        <span
                          style={{ backgroundColor: tokens.accent }}
                          className="w-2 h-2 rounded-full shrink-0"
                        />
                      )}
                      <span>{translateServerMessage(n.title, locale) || t.notifications.defaultTitle}</span>
                    </div>
                    <p
                      style={{ color: tokens.textSecondary }}
                      className="text-xs leading-relaxed"
                    >
                      {translateServerMessage(n.message || n.body, locale)}
                    </p>
                    {target && (
                      <div className="pt-1">
                        <span
                          style={{
                            color: tokens.accent,
                            backgroundColor: tokens.surface,
                            borderColor: tokens.border,
                          }}
                          className="inline-flex items-center gap-1 px-2 py-0.5 rounded-lg border text-[11px] font-bold"
                        >
                          <span>{localizeActionLabel(target.label)}</span>
                          <ArrowRight className="w-3 h-3" />
                        </span>
                      </div>
                    )}
                  </div>
                  <span
                    style={{ color: tokens.textSecondary }}
                    className="text-[10px] shrink-0"
                  >
                    {n.created_at ? formatDate(n.created_at) : ""}
                  </span>
                </div>
              );
            })
          )}
        </div>
      </div>
    </AppShell>
  );
}

