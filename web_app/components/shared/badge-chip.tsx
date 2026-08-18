"use client";

import React from "react";
import {
  Award,
  BookOpen,
  Crown,
  Gem,
  Heart,
  Pin,
  Sparkles,
  Star,
  Trophy,
  Users,
} from "lucide-react";
import {
  formatBadgeTierLabel,
  getBadgeTierStyle,
  resolveBadgeIconKind,
  type BadgeIconKind,
} from "@/lib/badge-tier-visuals";
import { translateServerMessage } from "@/lib/i18n";
import { useThemeStore } from "@/lib/theme-store";
import { useTranslation } from "@/lib/use-translation";

export function BadgeGlyph({
  kind,
  className = "w-4 h-4",
  style,
}: {
  kind: BadgeIconKind;
  className?: string;
  style?: React.CSSProperties;
}) {
  switch (kind) {
    case "crown":
      return <Crown className={className} style={style} />;
    case "trophy":
      return <Trophy className={className} style={style} />;
    case "gem":
      return <Gem className={className} style={style} />;
    case "book":
      return <BookOpen className={className} style={style} />;
    case "users":
      return <Users className={className} style={style} />;
    case "sparkles":
      return <Sparkles className={className} style={style} />;
    case "heart":
      return <Heart className={className} style={style} />;
    case "star":
      return <Star className={className} style={style} />;
    default:
      return <Award className={className} style={style} />;
  }
}

export function ProfileBadgeCard({ badge }: { badge: any }) {
  const tokens = useThemeStore((s) => s.tokens);
  const { tr, locale } = useTranslation();

  const meta = badge?.badge ?? badge ?? {};
  const tier = badge?.tier ?? meta?.tier;
  const category = badge?.category ?? meta?.category;
  const slug = meta?.slug ?? badge?.slug;
  const condType = meta?.condition_type ?? badge?.condition_type;
  const isPinned = Boolean(badge?.is_pinned ?? badge?.pinned);
  const tierStyle = getBadgeTierStyle(tier);
  const iconKind = resolveBadgeIconKind(slug, category, condType);
  const name = translateServerMessage(meta?.name, locale) || meta?.name || "Badge";
  const desc = translateServerMessage(meta?.description, locale) || meta?.description || "";

  return (
    <div
      style={{
        backgroundColor: tokens.surfaceAlt,
        borderColor: isPinned ? tierStyle.badgeBorder : tokens.border,
      }}
      className="p-3 rounded-xl border flex items-start gap-3 transition hover:opacity-95"
    >
      <div
        style={{
          backgroundColor: tierStyle.badgeBg,
          borderColor: tierStyle.badgeBorder,
        }}
        className="w-10 h-10 rounded-xl border flex items-center justify-center shrink-0"
      >
        <BadgeGlyph
          kind={iconKind}
          className="w-5 h-5"
          style={{ color: tierStyle.iconColor }}
        />
      </div>

      <div className="min-w-0 flex-1 space-y-1">
        <div className="flex items-center gap-1.5 flex-wrap">
          <span className="text-xs font-extrabold leading-tight truncate">
            {name}
          </span>
          {isPinned && (
            <span
              title={tr("Pinned on profile", "Disematkan di profil")}
              style={{ color: tierStyle.iconColor }}
              className="inline-flex items-center shrink-0"
            >
              <Pin className="w-3 h-3" />
            </span>
          )}
        </div>

        <div className="flex items-center gap-1.5 flex-wrap">
          <span
            style={{
              backgroundColor: tierStyle.badgeBg,
              borderColor: tierStyle.badgeBorder,
              color: tierStyle.badgeText,
            }}
            className="px-1.5 py-0.5 rounded-md border text-[9px] font-extrabold uppercase tracking-wider"
          >
            {formatBadgeTierLabel(tier, tr)}
          </span>
        </div>

        {desc && (
          <p
            style={{ color: tokens.textSecondary }}
            className="text-[11px] leading-snug line-clamp-2"
          >
            {desc}
          </p>
        )}
      </div>
    </div>
  );
}
