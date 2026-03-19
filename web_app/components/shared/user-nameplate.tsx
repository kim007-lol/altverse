"use client";

import React from "react";
import {
  Crown,
  Gem,
  Sparkles,
  Award,
  ShieldCheck,
  CheckCircle2,
} from "lucide-react";
import { useTranslation } from "@/lib/use-translation";

export type NameplateId =
  | "gold_champion"
  | "silver_podium"
  | "bronze_podium"
  | "royal_gem"
  | "pro_author"
  | "top_ten"
  | "default"
  | string;

export interface UserNameplateProps {
  name: string;
  username?: string | null;
  nameplateId?: NameplateId | null;
  specialBadge?: string | null;
  authorTier?: string | null;
  isAuthorPro?: boolean;
  role?: string;
  rank?: number;
  size?: "xs" | "sm" | "md" | "lg";
  showHandle?: boolean;
  className?: string;
  onClick?: () => void;
}

export function UserNameplate({
  name,
  username,
  nameplateId = "default",
  specialBadge,
  authorTier,
  isAuthorPro = false,
  role,
  rank,
  size = "md",
  showHandle = true,
  className = "",
  onClick,
}: UserNameplateProps) {
  const { tr } = useTranslation();

  // 1. Resolve Effective Nameplate ID
  let plate = (nameplateId || "default").toLowerCase();
  if (plate === "default" && rank) {
    if (rank === 1) plate = "gold_champion";
    else if (rank === 2) plate = "silver_podium";
    else if (rank === 3) plate = "bronze_podium";
    else if (rank <= 10) plate = "top_ten";
  }

  // 2. Resolve Rare Status Icon (NO EMOJIS - Native Lucide React Icons Only)
  const renderStatusBadge = () => {
    const s = (specialBadge || "").toLowerCase();
    const iconSize = size === "xs" ? "w-3 h-3" : size === "sm" ? "w-3.5 h-3.5" : "w-4 h-4";

    if (role === "admin" || s === "staff" || s === "admin") {
      return (
        <span
          title={tr("Official AltVerse Staff", "Staff Resmi AltVerse")}
          className="inline-flex items-center gap-0.5 px-1.5 py-0.5 rounded-md text-[10px] font-black uppercase tracking-wider bg-sky-100 dark:bg-sky-950/40 text-sky-950 dark:text-sky-200 border border-sky-500/40"
        >
          <ShieldCheck className={iconSize} />
          <span>Staff</span>
        </span>
      );
    }

    if (s === "emperor_supporter") {
      return (
        <span
          title={tr("Rank #1 Emperor Supporter", "Peringkat #1 Emperor Supporter")}
          className="inline-flex items-center gap-1 px-1.5 py-0.5 rounded-md text-[10px] font-black uppercase tracking-wider bg-purple-200/80 dark:bg-purple-500/25 text-purple-950 dark:text-purple-200 border border-purple-500/50"
        >
          <Gem className={`${iconSize} text-purple-700 dark:text-purple-300`} />
          <span>{tr("#1 Emperor", "#1 Emperor")}</span>
        </span>
      );
    }

    if (s === "royal_supporter") {
      return (
        <span
          title={tr("Royal Supporter Podium", "Podium Royal Supporter")}
          className="inline-flex items-center gap-1 px-1.5 py-0.5 rounded-md text-[10px] font-black uppercase tracking-wider bg-violet-100 dark:bg-violet-900/35 text-violet-950 dark:text-violet-200 border border-violet-500/45"
        >
          <Gem className={`${iconSize} text-violet-700 dark:text-violet-300`} />
          <span>Royal</span>
        </span>
      );
    }

    if (s === "top_supporter" || s.includes("supporter") || plate === "royal_gem") {
      return (
        <span
          title={tr("Top 10 Supporter", "Top 10 Supporter")}
          className="inline-flex items-center gap-1 px-1.5 py-0.5 rounded-md text-[10px] font-black uppercase tracking-wider bg-emerald-100 dark:bg-emerald-900/30 text-emerald-950 dark:text-emerald-200 border border-emerald-500/40"
        >
          <Gem className={`${iconSize} text-emerald-700 dark:text-emerald-400`} />
          <span>{tr("Top Supporter", "Top Supporter")}</span>
        </span>
      );
    }

    if (s === "author_of_season") {
      return (
        <span
          title={tr("Rank #1 Creator of the Season", "Kreator #1 Musim Ini")}
          className="inline-flex items-center gap-1 px-1.5 py-0.5 rounded-md text-[10px] font-black uppercase tracking-wider bg-amber-200/80 dark:bg-amber-500/25 text-amber-950 dark:text-amber-200 border border-amber-600/50 dark:border-amber-400/60 shadow-sm"
        >
          <Crown className={`${iconSize} text-amber-600 dark:text-amber-400`} />
          <span>{tr("#1 Creator", "#1 Kreator")}</span>
        </span>
      );
    }

    if (s === "elite_author") {
      return (
        <span
          title={tr("Rank #2 Elite Creator", "Kreator #2 Elite")}
          className="inline-flex items-center gap-1 px-1.5 py-0.5 rounded-md text-[10px] font-black uppercase tracking-wider bg-slate-200 dark:bg-slate-700/40 text-slate-900 dark:text-slate-100 border border-slate-400/60"
        >
          <Award className={`${iconSize} text-slate-700 dark:text-slate-300`} />
          <span>{tr("#2 Creator", "#2 Kreator")}</span>
        </span>
      );
    }

    if (s === "podium_author") {
      return (
        <span
          title={tr("Rank #3 Podium Creator", "Kreator #3 Podium")}
          className="inline-flex items-center gap-1 px-1.5 py-0.5 rounded-md text-[10px] font-black uppercase tracking-wider bg-amber-100 dark:bg-amber-900/35 text-amber-950 dark:text-amber-200 border border-amber-600/50"
        >
          <Award className={`${iconSize} text-amber-700 dark:text-amber-400`} />
          <span>{tr("#3 Creator", "#3 Kreator")}</span>
        </span>
      );
    }

    if (s === "top_10_author") {
      return (
        <span
          title={tr("Top 10 Author", "Top 10 Author")}
          className="inline-flex items-center gap-1 px-1.5 py-0.5 rounded-md text-[10px] font-black uppercase tracking-wider bg-indigo-100 dark:bg-indigo-950/40 text-indigo-950 dark:text-indigo-200 border border-indigo-500/40"
        >
          <Award className={`${iconSize} text-indigo-700 dark:text-indigo-400`} />
          <span>{tr("Top 10 Author", "Top 10 Author")}</span>
        </span>
      );
    }

    if (s.includes("champion") || plate === "gold_champion" || rank === 1) {
      return (
        <span
          title="Season Champion #1"
          className="inline-flex items-center gap-1 px-1.5 py-0.5 rounded-md text-[10px] font-black uppercase tracking-wider bg-amber-200/80 dark:bg-amber-500/25 text-amber-950 dark:text-amber-200 border border-amber-600/50 dark:border-amber-400/60 shadow-sm"
        >
          <Crown className={`${iconSize} text-amber-600 dark:text-amber-400 animate-pulse`} />
          <span>{tr("#1 Champion", "Juara 1")}</span>
        </span>
      );
    }

    if (s.includes("runner-up") || s.includes("runner_up") || plate === "silver_podium" || rank === 2) {
      return (
        <span
          title={tr("Silver Podium #2", "Podium Perak #2")}
          className="inline-flex items-center gap-1 px-1.5 py-0.5 rounded-md text-[10px] font-black uppercase tracking-wider bg-slate-200 dark:bg-slate-700/40 text-slate-900 dark:text-slate-100 border border-slate-400/60 dark:border-slate-400/50"
        >
          <Award className={`${iconSize} text-slate-700 dark:text-slate-300`} />
          <span>{tr("#2 Podium", "Podium 2")}</span>
        </span>
      );
    }

    if (s.includes("bronze") || plate === "bronze_podium" || rank === 3) {
      return (
        <span
          title={tr("Bronze Podium #3", "Podium Perunggu #3")}
          className="inline-flex items-center gap-1 px-1.5 py-0.5 rounded-md text-[10px] font-black uppercase tracking-wider bg-amber-100 dark:bg-amber-900/35 text-amber-950 dark:text-amber-200 border border-amber-600/50 dark:border-amber-700/60"
        >
          <Award className={`${iconSize} text-amber-700 dark:text-amber-400`} />
          <span>{tr("#3 Podium", "Podium 3")}</span>
        </span>
      );
    }

    if (s.includes("top-10") || s.includes("top_10") || (rank && rank <= 10)) {
      return (
        <span
          title="Top 10 Global"
          className="inline-flex items-center gap-1 px-1.5 py-0.5 rounded-md text-[10px] font-black uppercase tracking-wider bg-indigo-100 dark:bg-indigo-950/40 text-indigo-950 dark:text-indigo-200 border border-indigo-500/40"
        >
          <Award className={`${iconSize} text-indigo-700 dark:text-indigo-400`} />
          <span>Top 10</span>
        </span>
      );
    }

    if (authorTier && authorTier.toLowerCase() !== "bronze") {
      const tier = authorTier.toLowerCase();
      const col =
        tier === "diamond"
          ? "text-cyan-400 border-cyan-400/40 bg-cyan-500/10"
          : tier === "gold"
          ? "text-amber-400 border-amber-400/40 bg-amber-500/10"
          : "text-slate-300 border-slate-400/40 bg-slate-500/10";
      return (
        <span
          title={`Author Tier: ${authorTier}`}
          className={`inline-flex items-center gap-1 px-1.5 py-0.5 rounded-md text-[10px] font-extrabold uppercase tracking-wider border ${col}`}
        >
          <CheckCircle2 className={iconSize} />
          <span>{authorTier}</span>
        </span>
      );
    }

    return null;
  };

  const renderAuthorProBadge = () => {
    const s = (specialBadge || "").toLowerCase();
    const activePro = Boolean(isAuthorPro) || s === "verified_pro";
    if (!activePro) return null;
    const iconSize = size === "xs" ? "w-3 h-3" : size === "sm" ? "w-3.5 h-3.5" : "w-4 h-4";
    return (
      <span
        title={tr("Verified Author Pro", "Author Pro Terverifikasi")}
        className="inline-flex items-center gap-1 px-1.5 py-0.5 rounded-md text-[10px] font-black uppercase tracking-wider bg-rose-100 dark:bg-rose-950/40 text-rose-950 dark:text-rose-200 border border-rose-500/40"
      >
        <Sparkles className={`${iconSize} text-rose-600 dark:text-rose-400`} />
        <span>Author Pro</span>
      </span>
    );
  };

  // 3. Nameplate Background ID Styling
  const getPlateStyles = () => {
    switch (plate) {
      case "gold_champion":
        return "bg-gradient-to-r from-amber-500/20 via-yellow-500/10 to-amber-600/20 border-amber-400/70 shadow-sm shadow-amber-500/15 text-amber-100";
      case "silver_podium":
        return "bg-gradient-to-r from-slate-200/20 via-zinc-300/10 to-slate-400/20 border-slate-300/60 shadow-sm text-slate-100";
      case "bronze_podium":
        return "bg-gradient-to-r from-orange-400/20 via-amber-700/10 to-amber-800/20 border-amber-700/60 shadow-sm text-amber-200";
      case "royal_gem":
        return "bg-gradient-to-r from-violet-600/20 via-purple-600/10 to-indigo-700/20 border-purple-400/60 shadow-sm shadow-purple-500/15 text-purple-100";
      case "pro_author":
        return "bg-gradient-to-r from-rose-500/15 via-orange-500/10 to-amber-500/15 border-rose-400/50 shadow-sm text-rose-100";
      case "top_ten":
        return "bg-gradient-to-r from-indigo-500/15 via-slate-800/20 to-slate-900/20 border-indigo-400/40 shadow-sm text-indigo-100";
      default:
        return "bg-surface-alt/40 border-border/40 text-inherit";
    }
  };

  const cleanHandle = username
    ? username.startsWith("@")
      ? username
      : `@${username}`
    : null;

  const sizeClasses = {
    xs: "px-2 py-0.5 text-xs rounded-md border",
    sm: "px-2.5 py-1 text-xs rounded-lg border",
    md: "px-3 py-1.5 text-sm rounded-xl border-[1.5px]",
    lg: "px-4 py-2 text-base rounded-2xl border-2",
  }[size];

  const nameTextSize = {
    xs: "text-xs font-bold",
    sm: "text-xs font-bold",
    md: "text-sm font-extrabold",
    lg: "text-base font-extrabold",
  }[size];

  return (
    <div
      onClick={onClick}
      className={`inline-flex items-center flex-wrap gap-1.5 transition-all duration-200 ${sizeClasses} ${getPlateStyles()} ${
        onClick ? "cursor-pointer hover:opacity-90 active:scale-[0.99]" : ""
      } ${className}`}
    >
      <span className={`tracking-tight truncate ${nameTextSize}`}>
        {name || "User"}
      </span>

      {showHandle && cleanHandle && (
        <span className="text-[11px] opacity-70 font-mono tracking-normal">
          {cleanHandle}
        </span>
      )}

      {renderStatusBadge()}
      {renderAuthorProBadge()}
    </div>
  );
}

