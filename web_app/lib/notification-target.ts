export interface WebNotificationTarget {
  href: string;
  label: string;
}

type NotificationLocale = "en" | "id";

function resolveLocale(explicit?: string): NotificationLocale {
  const raw =
    explicit ??
    ((globalThis as { __altverse_locale?: string }).__altverse_locale || "en");
  return raw.toLowerCase().startsWith("id") ? "id" : "en";
}

function labelFor(enText: string, idText: string, locale: NotificationLocale): string {
  return locale === "id" ? idText : enText;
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

function normalizeWebActionUrl(
  rawUrl: string,
  locale: NotificationLocale
): WebNotificationTarget | null {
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
    return { href: path, label: labelFor("Read Episode", "Baca Episode", locale) };
  }
  const legacyEpMatch = /^\/series\/([^/?#]+)\/episodes\/([^/?#]+)([?#].*)?$/.exec(path);
  if (legacyEpMatch) {
    return {
      href: `/series/${legacyEpMatch[1]}/${legacyEpMatch[2]}${legacyEpMatch[3] || ""}`,
      label: labelFor("Read Episode", "Baca Episode", locale),
    };
  }
  if (/^\/series\/([^/?#]+)\/([^/?#]+)(?:[?#].*)?$/.test(path)) {
    return { href: path, label: labelFor("Read Episode", "Baca Episode", locale) };
  }
  if (/^\/series\/([^/?#]+)(?:[?#].*)?$/.test(path)) {
    return { href: path, label: labelFor("View Series", "Lihat Series", locale) };
  }
  if (/^\/u\/\d+(?:[/?#]|$)/.test(path)) {
    return { href: path, label: labelFor("View Profile", "Lihat Profil", locale) };
  }
  const authorMatch = /^\/author\/(\d+)(?:([/?#].*))?$/.exec(path);
  if (authorMatch) {
    return {
      href: `/author-profile/${authorMatch[1]}${authorMatch[2] || ""}`,
      label: labelFor("View Author", "Lihat Author", locale),
    };
  }
  if (/^\/author-profile\/\d+(?:[/?#]|$)/.test(path)) {
    return { href: path, label: labelFor("View Author", "Lihat Author", locale) };
  }
  if (path.startsWith("/author/withdrawals")) {
    return { href: path, label: labelFor("View Withdrawals", "Lihat Penarikan", locale) };
  }
  if (path.startsWith("/author/pro")) {
    return { href: path, label: labelFor("View Author Pro", "Lihat Author Pro", locale) };
  }
  if (path.startsWith("/wallet")) {
    return { href: path, label: labelFor("View Wallet", "Lihat Dompet", locale) };
  }
  if (path.startsWith("/badges")) {
    return { href: path, label: labelFor("View Badges", "Lihat Lencana", locale) };
  }
  if (path.startsWith("/missions")) {
    return { href: path, label: labelFor("View Missions", "Lihat Misi", locale) };
  }
  if (path.startsWith("/activity")) {
    return { href: path, label: labelFor("Open Activity", "Buka Aktivitas", locale) };
  }
  return { href: path, label: labelFor("Open", "Buka", locale) };
}

export function resolveWebNotificationTarget(
  notif: Record<string, any>,
  currentRole: string = "reader",
  locale?: string
): WebNotificationTarget | null {
  const activeLocale = resolveLocale(locale);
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
        return {
          href: `/read/${seriesId}/${episodeId}`,
          label: labelFor("Read Episode", "Baca Episode", activeLocale),
        };
      }
      if (seriesId) {
        return {
          href: `/series/${seriesId}`,
          label: labelFor("View Series", "Lihat Series", activeLocale),
        };
      }
      break;

    case "new_series":
      if (seriesId) {
        return {
          href: `/series/${seriesId}`,
          label: labelFor("Read Series", "Baca Series", activeLocale),
        };
      }
      if (authorId) {
        return {
          href: `/author-profile/${authorId}`,
          label: labelFor("View Author", "Lihat Author", activeLocale),
        };
      }
      break;

    case "series_like":
    case "series_like_milestone":
      if (seriesId) {
        return {
          href: `/series/${seriesId}`,
          label: labelFor("View Series", "Lihat Series", activeLocale),
        };
      }
      break;

    case "episode_unlock":
      if (currentRole !== "author" && seriesId && episodeId) {
        return {
          href: `/read/${seriesId}/${episodeId}`,
          label: labelFor("Read Episode", "Baca Episode", activeLocale),
        };
      }
      if (seriesId) {
        return {
          href: `/series/${seriesId}`,
          label: labelFor("View Series", "Lihat Series", activeLocale),
        };
      }
      break;

    case "episode_like":
    case "new_comment":
    case "comment_reply":
    case "comment_like":
    case "comment":
      if (seriesId && episodeId) {
        return {
          href: `/read/${seriesId}/${episodeId}`,
          label: labelFor("Open Episode", "Buka Episode", activeLocale),
        };
      }
      if (seriesId) {
        return {
          href: `/series/${seriesId}`,
          label: labelFor("View Series", "Lihat Series", activeLocale),
        };
      }
      break;

    case "new_follower":
    case "follower":
    case "follow":
      if (userId) {
        return {
          href: `/u/${userId}`,
          label: labelFor("View Profile", "Lihat Profil", activeLocale),
        };
      }
      return {
        href: "/activity?tab=followers",
        label: labelFor("View Followers", "Lihat Pengikut", activeLocale),
      };

    case "tip_received":
      if (userId) {
        return {
          href: `/u/${userId}`,
          label: labelFor("View Sender", "Lihat Pengirim", activeLocale),
        };
      }
      return {
        href: "/wallet",
        label: labelFor("View Wallet", "Lihat Dompet", activeLocale),
      };

    case "badge_earned":
    case "achievement":
      return {
        href: "/badges",
        label: labelFor("View Badges", "Lihat Lencana", activeLocale),
      };

    case "mission_complete":
    case "level_up":
    case "season_reward":
    case "gamification":
      return {
        href: "/missions",
        label: labelFor("View Missions", "Lihat Misi", activeLocale),
      };

    case "daily_reward":
    case "reward":
    case "topup_approved":
    case "topup_rejected":
    case "coin_adjusted":
      return {
        href: "/wallet",
        label: labelFor("View Wallet", "Lihat Dompet", activeLocale),
      };

    case "withdrawal_processed":
      return {
        href: "/author/withdrawals",
        label: labelFor("View Withdrawals", "Lihat Penarikan", activeLocale),
      };

    case "author_pro_activated":
    case "author_pro_deactivated":
      return {
        href: "/author/pro",
        label: labelFor("View Author Pro", "Lihat Author Pro", activeLocale),
      };

    case "moderation_notice":
      if (seriesId) {
        return {
          href: `/series/${seriesId}`,
          label: labelFor("View Series", "Lihat Series", activeLocale),
        };
      }
      return {
        href: "/activity?tab=reports",
        label: labelFor("View Reports", "Lihat Laporan", activeLocale),
      };
  }

  return normalizeWebActionUrl(actionUrl, activeLocale);
}
