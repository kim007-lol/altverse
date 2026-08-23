export type BadgeTier = "bronze" | "silver" | "gold" | "legendary";
export type BadgeCategory = "reader" | "author" | "supporter";
export type AuthorTierKey = "bronze" | "silver" | "gold" | "diamond" | "popular";

export type BadgeIconKind =
  | "crown"
  | "trophy"
  | "gem"
  | "book"
  | "users"
  | "sparkles"
  | "heart"
  | "star"
  | "award";

export interface TierVisualStyle {
  badgeBg: string;
  badgeBorder: string;
  badgeText: string;
  iconColor: string;
  cardRing: string;
}

export function normalizeBadgeTier(raw?: string | null): BadgeTier {
  switch (String(raw ?? "").toLowerCase().trim()) {
    case "legendary":
      return "legendary";
    case "gold":
      return "gold";
    case "silver":
      return "silver";
    default:
      return "bronze";
  }
}

export function normalizeBadgeCategory(
  raw?: string | null,
  conditionType?: string | null
): BadgeCategory {
  const cat = String(raw ?? "").toLowerCase().trim();
  if (cat === "reader" || cat === "author" || cat === "supporter") {
    return cat;
  }
  const cond = String(conditionType ?? "").toLowerCase().trim();
  if (cond === "followers_count" || cond === "author_rank") return "author";
  if (cond === "coins_spent" || cond === "supporter_rank") return "supporter";
  return "reader";
}

export function normalizeAuthorTier(raw?: string | null): AuthorTierKey {
  switch (String(raw ?? "").toLowerCase().trim()) {
    case "popular":
    case "top":
      return "popular";
    case "diamond":
      return "diamond";
    case "gold":
      return "gold";
    case "silver":
      return "silver";
    default:
      return "bronze";
  }
}

export function getBadgeTierStyle(tierRaw?: string | null): TierVisualStyle {
  switch (normalizeBadgeTier(tierRaw)) {
    case "legendary":
      return {
        badgeBg: "rgba(168, 85, 247, 0.16)",
        badgeBorder: "rgba(192, 132, 252, 0.55)",
        badgeText: "#d8b4fe",
        iconColor: "#c084fc",
        cardRing: "rgba(192, 132, 252, 0.45)",
      };
    case "gold":
      return {
        badgeBg: "rgba(245, 158, 11, 0.16)",
        badgeBorder: "rgba(251, 191, 36, 0.55)",
        badgeText: "#fcd34d",
        iconColor: "#f59e0b",
        cardRing: "rgba(251, 191, 36, 0.45)",
      };
    case "silver":
      return {
        badgeBg: "rgba(148, 163, 184, 0.16)",
        badgeBorder: "rgba(148, 163, 184, 0.5)",
        badgeText: "#cbd5e1",
        iconColor: "#94a3b8",
        cardRing: "rgba(148, 163, 184, 0.4)",
      };
    default:
      return {
        badgeBg: "rgba(217, 119, 6, 0.15)",
        badgeBorder: "rgba(217, 119, 6, 0.45)",
        badgeText: "#fdba74",
        iconColor: "#d97706",
        cardRing: "rgba(217, 119, 6, 0.35)",
      };
  }
}

export function getAuthorTierStyle(tierRaw?: string | null): TierVisualStyle {
  switch (normalizeAuthorTier(tierRaw)) {
    case "popular":
      return {
        badgeBg: "rgba(139, 92, 246, 0.18)",
        badgeBorder: "rgba(167, 139, 250, 0.55)",
        badgeText: "#ddd6fe",
        iconColor: "#a78bfa",
        cardRing: "rgba(167, 139, 250, 0.45)",
      };
    case "diamond":
      return {
        badgeBg: "rgba(6, 182, 212, 0.16)",
        badgeBorder: "rgba(34, 211, 238, 0.5)",
        badgeText: "#a5f3fc",
        iconColor: "#22d3ee",
        cardRing: "rgba(34, 211, 238, 0.4)",
      };
    case "gold":
      return {
        badgeBg: "rgba(245, 158, 11, 0.16)",
        badgeBorder: "rgba(251, 191, 36, 0.55)",
        badgeText: "#fde68a",
        iconColor: "#fbbf24",
        cardRing: "rgba(251, 191, 36, 0.45)",
      };
    case "silver":
      return {
        badgeBg: "rgba(148, 163, 184, 0.16)",
        badgeBorder: "rgba(148, 163, 184, 0.5)",
        badgeText: "#e2e8f0",
        iconColor: "#cbd5e1",
        cardRing: "rgba(148, 163, 184, 0.4)",
      };
    default:
      return {
        badgeBg: "rgba(180, 83, 9, 0.18)",
        badgeBorder: "rgba(217, 119, 6, 0.45)",
        badgeText: "#fdba74",
        iconColor: "#f59e0b",
        cardRing: "rgba(217, 119, 6, 0.35)",
      };
  }
}

export function resolveBadgeIconKind(
  slug?: string | null,
  category?: string | null,
  conditionType?: string | null
): BadgeIconKind {
  const s = String(slug ?? "").toLowerCase();
  if (s === "season-champion" || s === "author-of-the-season") return "crown";
  if (s === "emperor-supporter" || s === "royal-supporter" || s === "top-supporter" || s === "big-spender") {
    return "gem";
  }
  if (s === "patron") return "heart";
  if (s === "rising-star" || s === "popular-author") return "star";
  if (s === "first-fan" || s === "social-butterfly") return "users";
  if (s === "first-read" || s === "avid-reader" || s === "bookworm") return "book";
  if (s.includes("season") || s.includes("top-10") || s.includes("top-author")) {
    return "trophy";
  }
  if (s.includes("elite") || s.includes("rising")) return "sparkles";
  const cat = normalizeBadgeCategory(category, conditionType);
  if (cat === "supporter") return "gem";
  if (cat === "author") return "sparkles";
  return "award";
}

export function cleanPublicHandle(raw?: string | null): string | null {
  if (!raw || typeof raw !== "string") return null;
  const trimmed = raw.trim().replace(/^@+/, "");
  if (!trimmed || /\s/.test(trimmed)) return null;
  const lower = trimmed.toLowerCase();
  if (lower === "reader" || lower === "creator") return null;
  return trimmed;
}

export function formatBadgeTierLabel(
  tier: string | null | undefined,
  tr: (en: string, id: string) => string
): string {
  switch (normalizeBadgeTier(tier)) {
    case "legendary":
      return tr("Legendary", "Legendaris");
    case "gold":
      return tr("Gold", "Emas");
    case "silver":
      return tr("Silver", "Perak");
    default:
      return tr("Bronze", "Perunggu");
  }
}

export function formatBadgeCategoryLabel(
  category: string | null | undefined,
  tr: (en: string, id: string) => string
): string {
  switch (normalizeBadgeCategory(category)) {
    case "author":
      return tr("Creator", "Kreator");
    case "supporter":
      return tr("Supporter", "Supporter");
    default:
      return tr("Reader", "Pembaca");
  }
}

export function formatAuthorTierLabel(
  tier: string | null | undefined,
  tr: (en: string, id: string) => string
): string {
  switch (normalizeAuthorTier(tier)) {
    case "popular":
      return tr("Popular Tier", "Tier Popular");
    case "diamond":
      return tr("Diamond Tier", "Tier Diamond");
    case "gold":
      return tr("Gold Tier", "Tier Gold");
    case "silver":
      return tr("Silver Tier", "Tier Silver");
    default:
      return tr("Bronze Tier", "Tier Bronze");
  }
}

export function formatTierBenefitLabel(
  key: string,
  tr: (en: string, id: string) => string
): string {
  switch (key) {
    case "banner_customization":
    case "can_customize_banner":
      return tr("Custom Profile Banner", "Banner Profil Kustom");
    case "tipping":
    case "can_tip":
      return tr("Reader Coin Tips", "Terima Tip Koin");
    case "priority_search":
      return tr("Priority Search Boost", "Prioritas Pencarian");
    case "verified_badge":
    case "is_verified":
      return tr("Verified Creator Badge", "Lencana Kreator Terverifikasi");
    default:
      return key.replace(/_/g, " ");
  }
}

export function formatTierReqLabel(
  key: string,
  tr: (en: string, id: string) => string
): string {
  switch (key) {
    case "followers":
      return tr("Followers", "Pengikut");
    case "episodes":
    case "published_episodes":
      return tr("Published Episodes", "Episode Terbit");
    case "total_views":
      return tr("Total Views", "Total Penayangan");
    case "completed_series":
    case "has_archived_series":
      return tr("Completed Series", "Series Tamat");
    default:
      return key.replace(/_/g, " ");
  }
}
