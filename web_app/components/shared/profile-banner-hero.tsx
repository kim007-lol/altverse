"use client";

import React, { useEffect, useRef, useState } from "react";
import Link from "next/link";
import {
  Camera,
  ImagePlus,
  Loader2,
  Lock,
  Sparkles,
  Trash2,
  X,
} from "lucide-react";
import { applyMediaFallbackOnError } from "@/lib/api-client";
import { useThemeStore } from "@/lib/theme-store";
import { useTranslation } from "@/lib/use-translation";

export interface ProfileHeroStat {
  label: string;
  value: string;
  href?: string;
  onClick?: () => void;
  accent?: boolean;
}

export interface BannerLockInfo {
  role: "reader" | "author";
  currentLevel?: number;
  requiredLevel?: number;
  authorTier?: string;
}

export interface ProfileBannerHeroProps {
  bannerUrl?: string | null;
  avatarUrl?: string | null;
  displayName: string;
  avatarRingColor?: string;
  avatarTopRightBadge?: React.ReactNode;
  onAvatarSelect?: (file: File) => void;
  topLeftSlot?: React.ReactNode;
  topRightExtraSlot?: React.ReactNode;
  identitySlot: React.ReactNode;
  pillsSlot?: React.ReactNode;
  stats?: ProfileHeroStat[];
  isSelf?: boolean;
  canCustomizeBanner?: boolean;
  bannerLockInfo?: BannerLockInfo;
  isUploadingBanner?: boolean;
  onBannerSelect?: (file: File) => void | Promise<void>;
  onBannerRemove?: () => void | Promise<void>;
  children?: React.ReactNode;
}

function hexWithAlpha(hex: string, alphaHex: string): string {
  const clean = (hex || "").trim();
  if (/^#[0-9a-fA-F]{6}$/.test(clean)) {
    return `${clean}${alphaHex}`;
  }
  return clean;
}

export function ProfileBannerHero({
  bannerUrl,
  avatarUrl,
  displayName,
  avatarRingColor,
  avatarTopRightBadge,
  onAvatarSelect,
  topLeftSlot,
  topRightExtraSlot,
  identitySlot,
  pillsSlot,
  stats,
  isSelf = false,
  canCustomizeBanner = false,
  bannerLockInfo,
  isUploadingBanner = false,
  onBannerSelect,
  onBannerRemove,
  children,
}: ProfileBannerHeroProps) {
  const tokens = useThemeStore((s) => s.tokens);
  const { tr } = useTranslation();
  const bannerInputRef = useRef<HTMLInputElement | null>(null);
  const [bannerBroken, setBannerBroken] = useState(false);
  const [showLockHint, setShowLockHint] = useState(false);

  const normalizedBannerUrl = typeof bannerUrl === "string" ? bannerUrl.trim() : "";
  const normalizedAvatarUrl = typeof avatarUrl === "string" ? avatarUrl.trim() : "";

  useEffect(() => {
    setBannerBroken(false);
  }, [normalizedBannerUrl]);

  const hasBanner = Boolean(normalizedBannerUrl && !bannerBroken);
  const surface = tokens.surface || "#161210";

  const handleBannerInput = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    e.target.value = "";
    if (!file || !onBannerSelect) return;
    setBannerBroken(false);
    await onBannerSelect(file);
  };

  const lockChipLabel =
    bannerLockInfo?.role === "reader"
      ? `Lv.${bannerLockInfo.requiredLevel ?? 5}`
      : tr("Silver / Pro", "Silver / Pro");

  return (
    <div className="pop-card overflow-hidden">
      {/* Immersive TikTok-style Full-Bleed Backdrop Zone */}
      <div className="relative w-full overflow-hidden">
        {/* Background Layer: Custom Banner or Editorial Ambient Gradient */}
        <div className="absolute inset-0 pointer-events-none select-none">
          {hasBanner ? (
            <img
              src={normalizedBannerUrl}
              alt={displayName}
              onError={(e) => {
                applyMediaFallbackOnError(e.currentTarget);
                setBannerBroken(true);
              }}
              className="w-full h-full object-cover object-center scale-[1.01]"
            />
          ) : (
            <div
              className="w-full h-full"
              style={{
                background: `radial-gradient(120% 90% at 15% 0%, ${hexWithAlpha(tokens.accent, "44")} 0%, ${tokens.surfaceAlt} 52%, ${surface} 100%)`,
              }}
            />
          )}

          {/* Top contrast vignette for frosted action controls */}
          <div
            className="absolute inset-x-0 top-0 h-24"
            style={{
              background: hasBanner
                ? "linear-gradient(180deg, rgba(0,0,0,0.48) 0%, rgba(0,0,0,0.14) 60%, rgba(0,0,0,0) 100%)"
                : "linear-gradient(180deg, rgba(0,0,0,0.16) 0%, rgba(0,0,0,0) 100%)",
            }}
          />

          {/* Seamless 5-stop bottom gradient dissolve into card surface (works in Dark & Light themes) */}
          <div
            className="absolute inset-0"
            style={{
              background: hasBanner
                ? `linear-gradient(180deg, rgba(0,0,0,0) 0%, ${hexWithAlpha(surface, "14")} 26%, ${hexWithAlpha(surface, "8c")} 54%, ${hexWithAlpha(surface, "eb")} 78%, ${surface} 100%)`
                : `linear-gradient(180deg, rgba(0,0,0,0) 0%, ${hexWithAlpha(surface, "55")} 52%, ${surface} 100%)`,
            }}
          />
        </div>

        {/* Foreground Content over Backdrop */}
        <div className="relative z-10 flex flex-col justify-between min-h-[228px] sm:min-h-[264px] px-4 sm:px-7 pt-3.5 sm:pt-5 pb-4">
          {/* Top Frosted Controls Bar */}
          <div className="flex items-center justify-between gap-2">
            <div className="flex items-center gap-2 min-w-0">{topLeftSlot}</div>

            <div className="flex items-center gap-1.5 shrink-0">
              {isSelf && canCustomizeBanner && onBannerSelect && (
                <>
                  <input
                    ref={bannerInputRef}
                    type="file"
                    accept="image/*"
                    className="hidden"
                    onChange={handleBannerInput}
                  />
                  <button
                    type="button"
                    disabled={isUploadingBanner}
                    onClick={() => bannerInputRef.current?.click()}
                    className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-full text-[11px] font-bold text-white bg-black/45 hover:bg-black/65 backdrop-blur-md border border-white/15 transition cursor-pointer disabled:opacity-60"
                  >
                    {isUploadingBanner ? (
                      <Loader2 className="w-3.5 h-3.5 animate-spin" />
                    ) : (
                      <ImagePlus className="w-3.5 h-3.5" />
                    )}
                    <span>
                      {hasBanner
                        ? tr("Edit Banner", "Ganti Banner")
                        : tr("Add Banner", "Tambah Banner")}
                    </span>
                  </button>
                </>
              )}

              {isSelf && !canCustomizeBanner && bannerLockInfo && (
                <button
                  type="button"
                  onClick={() => setShowLockHint((v) => !v)}
                  className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-full text-[11px] font-bold text-white bg-black/45 hover:bg-black/65 backdrop-blur-md border border-white/15 transition cursor-pointer"
                >
                  <Lock className="w-3 h-3 text-amber-300" />
                  <span>
                    {tr("Banner", "Banner")} • {lockChipLabel}
                  </span>
                </button>
              )}

              {isSelf && hasBanner && onBannerRemove && (
                <button
                  type="button"
                  disabled={isUploadingBanner}
                  onClick={() => {
                    setBannerBroken(false);
                    void onBannerRemove();
                  }}
                  title={tr("Remove Banner", "Hapus Banner")}
                  aria-label={tr("Remove Banner", "Hapus Banner")}
                  className="inline-flex items-center justify-center w-8 h-8 rounded-full text-white bg-black/45 hover:bg-rose-600/80 backdrop-blur-md border border-white/15 transition cursor-pointer disabled:opacity-60"
                >
                  <Trash2 className="w-3.5 h-3.5" />
                </button>
              )}

              {topRightExtraSlot}
            </div>
          </div>

          {/* TikTok-Style Asymmetric Identity Row: Left Identity + Stats, Right Circular Avatar */}
          <div className="mt-14 sm:mt-20 flex items-end justify-between gap-4">
            <div className="min-w-0 flex-1 space-y-2">
              {identitySlot}
              {pillsSlot && (
                <div className="flex flex-wrap items-center gap-1.5">{pillsSlot}</div>
              )}

              {stats && stats.length > 0 && (
                <div className="flex flex-wrap items-center gap-x-5 gap-y-1.5 pt-1">
                  {stats.map((st, idx) => {
                    const inner = (
                      <div className="flex flex-col text-left">
                        <span
                          style={st.accent ? { color: tokens.accent } : undefined}
                          className="font-display text-sm sm:text-base font-extrabold leading-tight tabular-nums"
                        >
                          {st.value}
                        </span>
                        <span
                          style={{ color: tokens.textSecondary }}
                          className="text-[11px] font-semibold leading-tight"
                        >
                          {st.label}
                        </span>
                      </div>
                    );

                    if (st.href) {
                      return (
                        <Link
                          key={idx}
                          href={st.href}
                          className="hover:opacity-80 transition"
                        >
                          {inner}
                        </Link>
                      );
                    }
                    if (st.onClick) {
                      return (
                        <button
                          key={idx}
                          type="button"
                          onClick={st.onClick}
                          className="hover:opacity-80 transition cursor-pointer"
                        >
                          {inner}
                        </button>
                      );
                    }
                    return <div key={idx}>{inner}</div>;
                  })}
                </div>
              )}
            </div>

            {/* Right Circular Avatar (TikTok Anchor) */}
            <div className="relative shrink-0 self-end">
              {onAvatarSelect ? (
                <label
                  style={{
                    borderColor: avatarRingColor || tokens.surface,
                    backgroundColor: tokens.surface,
                  }}
                  className="relative block w-20 h-20 sm:w-24 sm:h-24 rounded-full border-[3px] overflow-hidden cursor-pointer group shadow-xl ring-1 ring-black/15"
                >
                  {normalizedAvatarUrl ? (
                    <img
                      src={normalizedAvatarUrl}
                      alt={displayName}
                      onError={(e) => {
                        applyMediaFallbackOnError(e.currentTarget);
                      }}
                      className="w-full h-full object-cover"
                    />
                  ) : (
                    <div
                      style={{ backgroundColor: tokens.accent }}
                      className="w-full h-full flex items-center justify-center text-white font-display font-black text-2xl sm:text-3xl"
                    >
                      {(displayName || "U").charAt(0).toUpperCase()}
                    </div>
                  )}
                  <div className="absolute inset-0 bg-black/45 opacity-0 group-hover:opacity-100 flex items-center justify-center transition">
                    <Camera className="w-5 h-5 text-white" />
                  </div>
                  <input
                    type="file"
                    accept="image/*"
                    className="hidden"
                    onChange={(e) => {
                      const f = e.target.files?.[0];
                      e.target.value = "";
                      if (f) onAvatarSelect(f);
                    }}
                  />
                </label>
              ) : (
                <div
                  style={{
                    borderColor: avatarRingColor || tokens.surface,
                    backgroundColor: tokens.surface,
                  }}
                  className="w-20 h-20 sm:w-24 sm:h-24 rounded-full border-[3px] overflow-hidden shadow-xl ring-1 ring-black/15 flex items-center justify-center"
                >
                  {normalizedAvatarUrl ? (
                    <img
                      src={normalizedAvatarUrl}
                      alt={displayName}
                      onError={(e) => {
                        applyMediaFallbackOnError(e.currentTarget);
                      }}
                      className="w-full h-full object-cover"
                    />
                  ) : (
                    <div
                      style={{ backgroundColor: tokens.accent }}
                      className="w-full h-full flex items-center justify-center text-white font-display font-black text-2xl sm:text-3xl"
                    >
                      {(displayName || "U").charAt(0).toUpperCase()}
                    </div>
                  )}
                </div>
              )}

              {onAvatarSelect && (
                <span
                  style={{
                    backgroundColor: tokens.accent,
                    borderColor: tokens.surface,
                  }}
                  className="pointer-events-none absolute bottom-0 right-0 w-7 h-7 rounded-full border-2 text-white flex items-center justify-center shadow"
                >
                  <Camera className="w-3.5 h-3.5" />
                </span>
              )}

              {avatarTopRightBadge && (
                <div className="absolute -bottom-1 -left-1">{avatarTopRightBadge}</div>
              )}
            </div>
          </div>
        </div>
      </div>

      {/* Inline Banner Lock Guidance Popover (when locked user clicks the lock badge) */}
      {isSelf && !canCustomizeBanner && showLockHint && bannerLockInfo && (
        <div className="px-4 sm:px-7 pt-2">
          <div
            style={{
              backgroundColor: tokens.surfaceAlt,
              borderColor: tokens.border,
            }}
            className="p-3.5 rounded-xl border flex flex-col sm:flex-row sm:items-center justify-between gap-3 text-xs"
          >
            <div className="flex items-start gap-2.5 min-w-0">
              <div
                style={{ backgroundColor: `${tokens.accent}22` }}
                className="w-8 h-8 rounded-lg flex items-center justify-center shrink-0 mt-0.5"
              >
                <Lock className="w-4 h-4" style={{ color: tokens.accent }} />
              </div>
              <div className="space-y-0.5 min-w-0">
                <div className="font-extrabold">
                  {bannerLockInfo.role === "reader"
                    ? tr(
                        `Reader Profile Banner unlocks at Level ${bannerLockInfo.requiredLevel ?? 5}`,
                        `Banner Profil Reader terbuka di Level ${bannerLockInfo.requiredLevel ?? 5}`
                      )
                    : tr(
                        "Author Profile Banner requires Silver Tier or Author Pro",
                        "Banner Profil Author butuh Tier Silver atau Author Pro"
                      )}
                </div>
                <p style={{ color: tokens.textSecondary }} className="text-[11px] leading-relaxed">
                  {bannerLockInfo.role === "reader"
                    ? tr(
                        `Your current level is Lv.${bannerLockInfo.currentLevel ?? 1}. Earn XP by reading episodes and claiming missions.`,
                        `Level kamu saat ini Lv.${bannerLockInfo.currentLevel ?? 1}. Kumpulkan XP dengan membaca episode dan klaim misi.`
                      )
                    : tr(
                        "Reach Silver Tier (100 followers + 5 published episodes) or activate Author Pro to customize your creator banner right away.",
                        "Capai Tier Silver (100 pengikut + 5 episode terbit) atau aktifkan Author Pro untuk langsung memasang banner kreator."
                      )}
                </p>
              </div>
            </div>

            <div className="flex items-center gap-2 shrink-0 self-end sm:self-center">
              <Link
                href={bannerLockInfo.role === "reader" ? "/missions" : "/author/pro"}
                className="pop-btn-primary px-3 py-1.5 text-[11px] inline-flex items-center gap-1 whitespace-nowrap"
              >
                <Sparkles className="w-3.5 h-3.5" />
                <span>
                  {bannerLockInfo.role === "reader"
                    ? tr("Earn XP", "Kumpulkan XP")
                    : tr("Author Pro", "Author Pro")}
                </span>
              </Link>
              <button
                type="button"
                onClick={() => setShowLockHint(false)}
                aria-label={tr("Close", "Tutup")}
                style={{ color: tokens.textSecondary }}
                className="p-1.5 rounded-lg hover:opacity-80 cursor-pointer"
              >
                <X className="w-4 h-4" />
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Card Body below Seamless Dissolve */}
      {children && (
        <div className="px-4 sm:px-7 pb-6 pt-3 space-y-5">{children}</div>
      )}
    </div>
  );
}
