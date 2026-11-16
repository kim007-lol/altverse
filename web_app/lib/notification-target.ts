export interface WebNotificationTarget {
  href: string;
  label: string;
}

export function parseWebNotificationData(raw: unknown): Record<string, any> {
  if (raw && typeof raw === "object" && !Array.isArray(raw)) {
    return raw as Record<string, any>;
  }
  if (typeof raw === "string") {
    const trimmed = raw.trim();
    if (trimmed) {
      try {
        const parsed = JSON.parse(trimmed);
        if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
          return parsed as Record<string, any>;
        }
      } catch {
        // Ignore malformed JSON string metadata.
      }
    }
  }
  return {};
}

function toPositiveInt(v: unknown): number {
  const n = typeof v === "number" ? v : Number.parseInt(String(v ?? ""), 10);
  return Number.isFinite(n) && n > 0 ? Math.trunc(n) : 0;
}

function normalizeWebActionUrl(rawUrl: string): WebNotificationTarget | null {
  let path = rawUrl.trim();
  if (!path) return null;
  if (/^https?:\/\//i.test(path)) {
    try {
      const parsed = new URL(path);
      const host = parsed.hostname.toLowerCase();
      if (host !== "altverse.web.id" && host !== "www.altverse.web.id") {
        return null;
      }
      path = `${parsed.pathname}${parsed.search}${parsed.hash}` || "/";
    } catch {
      return null;
    }
  }
  if (!path.startsWith("/") || path.startsWith("//")) return null;
  if (/^\/read\/\d+\/\d+(?:[/?#]|$)/.test(path)) {
    return { href: path, label: "Baca Episode" };
  }
  const legacyEpMatch = /^\/series\/([^/?#]+)\/episodes\/([^/?#]+)([?#].*)?$/.exec(path);
  if (legacyEpMatch) {
    return {
      href: `/series/${legacyEpMatch[1]}/${legacyEpMatch[2]}${legacyEpMatch[3] || ""}`,
      label: "Baca Episode",
    };
  }
  if (/^\/series\/([^/?#]+)\/([^/?#]+)(?:[?#].*)?$/.test(path)) {
    return { href: path, label: "Baca Episode" };
  }
  if (/^\/series\/([^/?#]+)(?:[?#].*)?$/.test(path)) {
    return { href: path, label: "Lihat Series" };
  }
  if (/^\/u\/\d+(?:[/?#]|$)/.test(path)) {
    return { href: path, label: "Lihat Profil" };
  }
  const authorMatch = /^\/author\/(\d+)(?:([/?#].*))?$/.exec(path);
  if (authorMatch) {
    return {
      href: `/author-profile/${authorMatch[1]}${authorMatch[2] || ""}`,
      label: "Lihat Author",
    };
  }
  if (/^\/author-profile\/\d+(?:[/?#]|$)/.test(path)) {
    return { href: path, label: "Lihat Author" };
  }
  if (path.startsWith("/author/withdrawals")) {
    return { href: path, label: "Lihat Penarikan" };
  }
  if (path.startsWith("/author/pro")) {
    return { href: path, label: "Lihat Author Pro" };
  }
  if (path.startsWith("/wallet")) {
    return { href: path, label: "Lihat Dompet" };
  }
  if (path.startsWith("/badges")) {
    return { href: path, label: "Lihat Lencana" };
  }
  if (path.startsWith("/missions")) {
    return { href: path, label: "Lihat Misi" };
  }
  if (path.startsWith("/activity")) {
    return { href: path, label: "Buka Aktivitas" };
  }
  return { href: path, label: "Buka" };
}

export function resolveWebNotificationTarget(
  notif: Record<string, any>,
  currentRole: string = "reader"
): WebNotificationTarget | null {
  const rawType = String(notif?.type ?? "").trim().toLowerCase();
  const data = parseWebNotificationData(notif?.data);
  const seriesId = toPositiveInt(data.series_id ?? notif?.series_id);
  const episodeId = toPositiveInt(data.episode_id ?? notif?.episode_id);
  const authorId = toPositiveInt(data.author_id ?? notif?.author_id);
  const userId = toPositiveInt(
    data.follower_id ??
      data.user_id ??
      data.sender_id ??
      notif?.follower_id ??
      notif?.user_id
  );
  const actionUrl = String(data.action_url ?? notif?.action_url ?? "").trim();
  const effectiveType =
    rawType === "announcement"
      ? String(data.category ?? rawType).trim().toLowerCase()
      : rawType;

  switch (effectiveType) {
    case "new_episode":
    case "episode":
    case "publish":
      if (seriesId && episodeId) {
        return { href: `/read/${seriesId}/${episodeId}`, label: "Baca Episode" };
      }
      if (seriesId) {
        return { href: `/series/${seriesId}`, label: "Lihat Series" };
      }
      break;

    case "new_series":
      if (seriesId) {
        return { href: `/series/${seriesId}`, label: "Baca Series" };
      }
      if (authorId) {
        return { href: `/author-profile/${authorId}`, label: "Lihat Author" };
      }
      break;

    case "series_like":
    case "series_like_milestone":
      if (seriesId) {
        return { href: `/series/${seriesId}`, label: "Lihat Series" };
      }
      break;

    case "episode_unlock":
      if (currentRole !== "author" && seriesId && episodeId) {
        return { href: `/read/${seriesId}/${episodeId}`, label: "Baca Episode" };
      }
      if (seriesId) {
        return { href: `/series/${seriesId}`, label: "Lihat Series" };
      }
      break;

    case "episode_like":
    case "new_comment":
    case "comment_reply":
    case "comment_like":
    case "comment":
      if (seriesId && episodeId) {
        return { href: `/read/${seriesId}/${episodeId}`, label: "Buka Episode" };
      }
      if (seriesId) {
        return { href: `/series/${seriesId}`, label: "Lihat Series" };
      }
      break;

    case "new_follower":
    case "follower":
    case "follow":
      if (userId) {
        return { href: `/u/${userId}`, label: "Lihat Profil" };
      }
      return { href: "/activity?tab=followers", label: "Lihat Pengikut" };

    case "tip_received":
      if (userId) {
        return { href: `/u/${userId}`, label: "Lihat Pengirim" };
      }
      return { href: "/wallet", label: "Lihat Dompet" };

    case "badge_earned":
    case "achievement":
      return { href: "/badges", label: "Lihat Lencana" };

    case "mission_complete":
    case "level_up":
    case "season_reward":
    case "gamification":
      return { href: "/missions", label: "Lihat Misi" };

    case "daily_reward":
    case "reward":
    case "topup_approved":
    case "topup_rejected":
    case "coin_adjusted":
      return { href: "/wallet", label: "Lihat Dompet" };

    case "withdrawal_processed":
      return { href: "/author/withdrawals", label: "Lihat Penarikan" };

    case "author_pro_activated":
    case "author_pro_deactivated":
      return { href: "/author/pro", label: "Lihat Author Pro" };

    case "moderation_notice":
      if (seriesId) {
        return { href: `/series/${seriesId}`, label: "Lihat Series" };
      }
      return { href: "/activity?tab=reports", label: "Lihat Laporan" };
  }

  return normalizeWebActionUrl(actionUrl);
}
