import {
  CLASSIC_DEFAULT_WATERMARK,
  CLASSIC_LIMITS,
  clampWatermarkText,
  getClassicCanvasDimensions,
  isBannedClassicSkin,
  rewriteMediaForSameOriginCapture,
  type ClassicAspectRatio,
} from "./classic-render-engine.ts";
import {
  cloneClassicDocJson,
  makeClassicUid,
  STATUS_BAR_PRESETS,
  type ClassicCastMember,
  type ClassicPanelDocJson,
  type ClassicPanelRecord,
} from "./classic-studio-logic.ts";

export interface ClassicPostSkinMeta {
  id:
    | "twitter"
    | "threads_post"
    | "instagram"
    | "facebook"
    | "tiktok_post"
    | "x_home";
  label: string;
  badge: string;
}

export const CLASSIC_MAX_FEED_POSTS = 6;

export const CLASSIC_POST_SKINS: readonly ClassicPostSkinMeta[] = [
  { id: "twitter", label: "X / Twitter", badge: "X" },
  { id: "threads_post", label: "Threads", badge: "Threads" },
  { id: "instagram", label: "Instagram Feed", badge: "IG" },
  { id: "facebook", label: "Facebook Wall", badge: "FB" },
  { id: "tiktok_post", label: "TikTok Video", badge: "TikTok" },
  { id: "x_home", label: "Beranda X (Multi-Post)", badge: "X Home" },
] as const;

export interface ClassicPostPalette {
  bg: string;
  cardBg: string;
  text: string;
  subText: string;
  accent: string;
  border: string;
}

export const CLASSIC_POST_PALETTES: Record<
  ClassicPostSkinMeta["id"],
  { light: ClassicPostPalette; dark: ClassicPostPalette }
> = {
  twitter: {
    light: { bg: "#FFFFFF", cardBg: "#FFFFFF", text: "#0F1419", subText: "#536471", accent: "#1D9BF0", border: "#EFF3F4" },
    dark: { bg: "#000000", cardBg: "#16181C", text: "#E7E9EA", subText: "#71767B", accent: "#1D9BF0", border: "#2F3336" },
  },
  threads_post: {
    light: { bg: "#FFFFFF", cardBg: "#FFFFFF", text: "#101010", subText: "#777777", accent: "#101010", border: "#E5E7EB" },
    dark: { bg: "#101010", cardBg: "#181818", text: "#F5F5F5", subText: "#777777", accent: "#FFFFFF", border: "#2D2D2D" },
  },
  instagram: {
    light: { bg: "#FFFFFF", cardBg: "#FFFFFF", text: "#000000", subText: "#737373", accent: "#E1306C", border: "#DBDBDB" },
    dark: { bg: "#000000", cardBg: "#121212", text: "#FAFAFA", subText: "#A8A8A8", accent: "#E1306C", border: "#262626" },
  },
  facebook: {
    light: { bg: "#F0F2F5", cardBg: "#FFFFFF", text: "#050505", subText: "#65676B", accent: "#1877F2", border: "#CED0D4" },
    dark: { bg: "#18191A", cardBg: "#242526", text: "#E4E6EB", subText: "#B0B3B8", accent: "#2D88FF", border: "#3A3B3C" },
  },
  tiktok_post: {
    light: { bg: "#0F0F12", cardBg: "#16161A", text: "#FFFFFF", subText: "#CBD5E1", accent: "#FE2C55", border: "#27272A" },
    dark: { bg: "#0F0F12", cardBg: "#16161A", text: "#FFFFFF", subText: "#CBD5E1", accent: "#FE2C55", border: "#27272A" },
  },
  x_home: {
    light: { bg: "#FFFFFF", cardBg: "#FFFFFF", text: "#0F1419", subText: "#536471", accent: "#1D9BF0", border: "#EFF3F4" },
    dark: { bg: "#000000", cardBg: "#16181C", text: "#E7E9EA", subText: "#71767B", accent: "#1D9BF0", border: "#2F3336" },
  },
};

export interface ClassicSocialTextToken {
  text: string;
  highlight: boolean;
}

export interface ClassicPostReplyDoc {
  id: string;
  authorId: string;
  authorName?: string;
  handle?: string;
  text: string;
  time?: string;
  likes?: string | number;
  photo?: string;
}

export interface ClassicQuotePostDoc {
  enabled: boolean;
  authorId: string;
  authorName?: string;
  handle?: string;
  body: string;
  time?: string;
}

export interface ClassicPostMetrics {
  likes: string;
  reposts: string;
  comments: string;
  views: string;
  bookmarks: string;
}

export type ClassicXHomeTab = "for_you" | "following";

export interface ClassicXHomeFeedPost {
  id: string;
  authorId: string;
  authorName?: string;
  handle?: string;
  text: string;
  time: string;
  imageUrl?: string;
  likes: string;
  reposts: string;
  comments: string;
  views: string;
}

export interface ClassicNormalizedPostDoc {
  contactId: string;
  text: string;
  time: string;
  date: string;
  location: string;
  musicTitle: string;
  likedByText: string;
  photos: string[];
  carouselIndex: number;
  metrics: ClassicPostMetrics;
  quotePost?: ClassicQuotePostDoc;
  replies: ClassicPostReplyDoc[];
  repliesOnly: boolean;
  tab: ClassicXHomeTab;
  feedPosts: ClassicXHomeFeedPost[];
}

const POST_SKIN_ALIAS: Record<string, ClassicPostSkinMeta["id"]> = {
  twitter: "twitter",
  twitter_x: "twitter",
  x: "twitter",
  threads_post: "threads_post",
  threads: "threads_post",
  instagram: "instagram",
  ig_post: "instagram",
  facebook: "facebook",
  tiktok_post: "tiktok_post",
  x_home: "x_home",
};

export function normalizePostSkin(raw?: string | null): ClassicPostSkinMeta["id"] {
  if (!raw || typeof raw !== "string") return "twitter";
  if (isBannedClassicSkin(raw)) return "twitter";
  const key = raw.trim().toLowerCase();
  return POST_SKIN_ALIAS[key] ?? "twitter";
}

export function formatCompactMetric(raw: string | number | undefined | null): string {
  if (raw === undefined || raw === null) return "0";
  if (typeof raw === "number" && Number.isFinite(raw)) {
    const val = Math.max(0, raw);
    if (val >= 1_000_000) {
      const m = (val / 1_000_000).toFixed(1).replace(/\.0$/, "");
      return `${m}M`;
    }
    if (val >= 1_000) {
      const k = (val / 1_000).toFixed(1).replace(/\.0$/, "");
      return `${k}K`;
    }
    return String(Math.round(val));
  }
  const str = String(raw).trim();
  if (!str) return "0";
  if (/^\d+$/.test(str)) {
    return formatCompactMetric(Number(str));
  }
  if (/^\d+(?:[.,]\d+)?\s*[kmbKMB]$/.test(str)) {
    return str.replace(/\s+/g, "").toUpperCase();
  }
  return "0";
}

export function parseSocialTextTokens(text: string): ClassicSocialTextToken[] {
  if (!text) return [];
  const regex = /(#[A-Za-z0-9_\u00C0-\u024F]+|@[A-Za-z0-9_.]+)/g;
  const tokens: ClassicSocialTextToken[] = [];
  let cursor = 0;
  let match: RegExpExecArray | null;
  while ((match = regex.exec(text)) !== null) {
    if (match.index > cursor) {
      tokens.push({ text: text.slice(cursor, match.index), highlight: false });
    }
    tokens.push({ text: match[0], highlight: true });
    cursor = match.index + match[0].length;
  }
  if (cursor < text.length) {
    tokens.push({ text: text.slice(cursor), highlight: false });
  }
  return tokens;
}

export function extractPostDoc(docJson: ClassicPanelDocJson | Record<string, any> | undefined): ClassicNormalizedPostDoc {
  const d = docJson ?? {};
  const rawPhotos = Array.isArray(d.photos) ? d.photos : typeof d.imageUrl === "string" ? [d.imageUrl] : [];
  const photos = rawPhotos
    .map((p: unknown) => rewriteMediaForSameOriginCapture(typeof p === "string" ? p : ""))
    .filter(Boolean)
    .slice(0, CLASSIC_LIMITS.maxPhotosPerPanel);

  const rawReplies = Array.isArray(d.replies)
    ? d.replies
    : Array.isArray(d.threadReplies)
    ? d.threadReplies
    : [];
  const replies: ClassicPostReplyDoc[] = rawReplies
    .filter((r: unknown): r is Record<string, any> => Boolean(r && typeof r === "object"))
    .slice(0, CLASSIC_LIMITS.maxRepliesPerPanel)
    .map((r, idx) => ({
      id: String(r.id || `rep_${idx + 1}`),
      authorId: String(r.authorId || r.characterId || r.authorName || d.contactId || "c_lead"),
      authorName: typeof r.authorName === "string" ? r.authorName : undefined,
      handle: typeof r.handle === "string" ? r.handle : undefined,
      text: String(r.text || "").slice(0, CLASSIC_LIMITS.maxTextLen),
      time: typeof r.time === "string" ? r.time : "2m",
      likes: r.likes !== undefined ? formatCompactMetric(r.likes) : "12",
      photo: typeof r.photo === "string" ? rewriteMediaForSameOriginCapture(r.photo) : undefined,
    }));

  const rawQuote = d.quotePost as Record<string, any> | undefined;
  const quotePost: ClassicQuotePostDoc | undefined =
    rawQuote && rawQuote.enabled
      ? {
          enabled: true,
          authorId: String(rawQuote.authorId || rawQuote.authorName || "c_lead"),
          authorName: typeof rawQuote.authorName === "string" ? rawQuote.authorName : undefined,
          handle: typeof rawQuote.handle === "string" ? rawQuote.handle : undefined,
          body: String(rawQuote.body || "").slice(0, CLASSIC_LIMITS.maxTextLen),
          time: typeof rawQuote.time === "string" ? rawQuote.time : "18m",
        }
      : undefined;

  const rawMetrics = (d.metrics as Record<string, any> | undefined) ?? {};
  const text = String(d.postText ?? d.text ?? d.body ?? "").slice(0, CLASSIC_LIMITS.maxTextLen);
  const carouselIdxRaw = Number(d.carouselIndex ?? 0);
  const carouselIndex =
    photos.length > 0 && Number.isFinite(carouselIdxRaw)
      ? Math.max(0, Math.min(photos.length - 1, Math.floor(carouselIdxRaw)))
      : 0;

  const rawTab = typeof d.tab === "string" ? d.tab.trim().toLowerCase() : "";
  const tab: ClassicXHomeTab = rawTab === "following" ? "following" : "for_you";

  const rawFeedPosts = Array.isArray(d.feedPosts) ? d.feedPosts : [];
  const feedPosts: ClassicXHomeFeedPost[] = rawFeedPosts
    .filter((fp: unknown): fp is Record<string, any> =>
      Boolean(fp && typeof fp === "object"),
    )
    .slice(0, CLASSIC_MAX_FEED_POSTS)
    .map((fp, idx) => ({
      id: String(fp.id || `fp_${idx + 1}`),
      authorId: String(
        fp.authorId || fp.characterId || fp.authorName || d.contactId || "c_lead",
      ),
      authorName: typeof fp.authorName === "string" ? fp.authorName : undefined,
      handle: typeof fp.handle === "string" ? fp.handle : undefined,
      text: String(fp.text || "").slice(0, CLASSIC_LIMITS.maxTextLen),
      time: typeof fp.time === "string" && fp.time.trim() ? fp.time.trim() : "12m",
      imageUrl:
        typeof fp.imageUrl === "string"
          ? rewriteMediaForSameOriginCapture(fp.imageUrl) || undefined
          : undefined,
      likes: formatCompactMetric(fp.likes ?? "412"),
      reposts: formatCompactMetric(fp.reposts ?? "68"),
      comments: formatCompactMetric(fp.comments ?? "19"),
      views: formatCompactMetric(fp.views ?? "14.2K"),
    }));

  return {
    contactId: String(d.contactId || d.characterId || "c_lead"),
    text,
    time: String(d.time || "21:15"),
    date: String(d.date ?? ""),
    location: String(d.location || ""),
    musicTitle: String(d.musicTitle || d.songTitle || ""),
    likedByText: String(d.likedByText || ""),
    photos,
    carouselIndex,
    metrics: {
      likes: formatCompactMetric(rawMetrics.likes ?? (d.likes as string | number | undefined) ?? 2480),
      reposts: formatCompactMetric(rawMetrics.reposts ?? (d.retweets as string | number | undefined) ?? 642),
      comments: formatCompactMetric(rawMetrics.comments ?? (replies.length || 19)),
      views: formatCompactMetric(rawMetrics.views ?? "48.2K"),
      bookmarks: formatCompactMetric(rawMetrics.bookmarks ?? 315),
    },
    quotePost,
    replies,
    repliesOnly: Boolean(d.repliesOnly),
    tab,
    feedPosts,
  };
}

export function createStarterPostPanel(
  cast: ClassicCastMember[],
  skin: string = "twitter",
  aspectRatio: ClassicAspectRatio = "4:5",
  watermarkText: string = CLASSIC_DEFAULT_WATERMARK
): ClassicPanelRecord {
  const safeSkin = normalizePostSkin(skin);
  const first = cast[0] || { char_key: "c_lead", display_name: "Mahesa" };
  const second = cast[1] || first;
  const third = cast[2] || first;

  const starterFeedPosts: ClassicXHomeFeedPost[] | undefined =
    safeSkin === "x_home"
      ? [
          {
            id: makeClassicUid("fp"),
            authorId: first.char_key,
            text: "Baru turun dari lobi dan langsung hujan deras. Ada yang masih di gedung?",
            time: "4m",
            likes: "328",
            reposts: "42",
            comments: "19",
            views: "8.4K",
          },
          {
            id: makeClassicUid("fp"),
            authorId: second.char_key,
            text: "Lucu aja orang yang paling lantang bilang gak peduli ternyata masih nonton story dalam 30 detik #AULokal",
            time: "18m",
            likes: "2.1K",
            reposts: "418",
            comments: "64",
            views: "49.5K",
          },
          {
            id: makeClassicUid("fp"),
            authorId: third.char_key,
            text: "Kopi ketiga hari ini. Tolong jangan ada revisi dadakan lagi jam 10 malam.",
            time: "1h",
            likes: "194",
            reposts: "15",
            comments: "11",
            views: "5.2K",
          },
        ]
      : undefined;

  return {
    client_uid: makeClassicUid("post"),
    sort_order: 1,
    mode: "post",
    skin: safeSkin,
    theme: safeSkin === "tiktok_post" ? "dark" : "light",
    aspect_ratio: getClassicCanvasDimensions(aspectRatio).ratio,
    needs_rerender: true,
    doc_json: {
      contactId: first.char_key,
      statusBar: { ...STATUS_BAR_PRESETS.malam_2115 },
      watermarkText: clampWatermarkText(watermarkText),
      postText: "Ada yang lihat dia jalan sendirian tadi malam? #AULokal",
      time: "21:15",
      date: "Hari ini",
      location: safeSkin === "instagram" ? "Senopati, Jakarta Selatan" : "",
      musicTitle: safeSkin === "tiktok_post" ? "Original Sound - Altverse Cast" : "",
      metrics: {
        likes: 12400,
        reposts: 3200,
        comments: 42,
        views: 185000,
        bookmarks: 890,
      },
      replies: [],
      ...(safeSkin === "x_home"
        ? { tab: "for_you", feedPosts: starterFeedPosts }
        : {}),
    },
  };
}

export function upsertPostReply(
  docJson: ClassicPanelDocJson | Record<string, any>,
  reply: ClassicPostReplyDoc
): ClassicPanelDocJson {
  const existing = Array.isArray((docJson as Record<string, any>)?.replies)
    ? ([...(docJson as Record<string, any>).replies] as ClassicPostReplyDoc[])
    : [];
  const nextReply: ClassicPostReplyDoc = {
    ...reply,
    id: reply.id || makeClassicUid("rep"),
    text: String(reply.text || "").slice(0, CLASSIC_LIMITS.maxTextLen),
    likes: reply.likes !== undefined ? formatCompactMetric(reply.likes) : "14",
  };
  const idx = existing.findIndex((r) => r && r.id === nextReply.id);
  if (idx >= 0) {
    existing[idx] = nextReply;
  } else if (existing.length < CLASSIC_LIMITS.maxRepliesPerPanel) {
    existing.push(nextReply);
  }
  return {
    ...cloneClassicDocJson(docJson as ClassicPanelDocJson),
    replies: existing,
  };
}

export function switchPanelModeOrSkin(
  panel: ClassicPanelRecord,
  nextMode: "chat" | "post",
  nextSkin: string
): ClassicPanelRecord {
  const clonedDoc = cloneClassicDocJson(panel.doc_json);
  const safeSkin =
    nextMode === "post"
      ? normalizePostSkin(nextSkin)
      : isBannedClassicSkin(nextSkin)
      ? "imessage_glass"
      : nextSkin;

  if (nextMode === "post" && !clonedDoc.postText && Array.isArray(clonedDoc.messages) && clonedDoc.messages.length > 0) {
    clonedDoc.postText = String(clonedDoc.messages[0]?.text || "");
  } else if (
    nextMode === "chat" &&
    (!Array.isArray(clonedDoc.messages) || clonedDoc.messages.length === 0)
  ) {
    clonedDoc.messages = [
      {
        id: makeClassicUid("m"),
        kind: "text",
        senderId: String(clonedDoc.contactId || "c_lead"),
        sender: "Karakter",
        text: String(clonedDoc.postText || "Pesan baru..."),
        time: "21:15",
        isMe: false,
      },
    ];
  }

  return {
    ...panel,
    mode: nextMode,
    skin: safeSkin,
    needs_rerender: true,
    doc_json: clonedDoc,
  };
}

