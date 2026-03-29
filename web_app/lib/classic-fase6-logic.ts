import JSZip from "jszip";
import {
  CLASSIC_LIMITS,
  clampWatermarkText,
  isBannedClassicSkin,
  type ClassicAspectRatio,
} from "./classic-render-engine.ts";
import {
  cloneClassicDocJson,
  makeClassicUid,
  parseOutlineDialogueLines,
  resolvePanelParticipant,
  type ClassicCastMember,
  type ClassicPanelDocJson,
  type ClassicPanelRecord,
} from "./classic-studio-logic.ts";
import { createStarterPostPanel, normalizePostSkin } from "./classic-post-logic.ts";
import {
  createStarterLockscreenPanel,
  createStarterNarrationPanel,
} from "./classic-fase3-logic.ts";
import { createStarterImagePanel } from "./classic-fase4-logic.ts";

export type ClassicFase6Mode =
  | "profile"
  | "story"
  | "story_notes"
  | "live"
  | "inbox"
  | "corpo";

export interface ClassicFase6ModeMeta {
  id: ClassicFase6Mode;
  label: string;
  shortLabel: string;
  defaultSkin: string;
}

export interface ClassicFase6SkinMeta {
  id: string;
  mode: ClassicFase6Mode;
  label: string;
  defaultAspectRatio: ClassicAspectRatio;
}

export const CLASSIC_FASE6_MODE_META: readonly ClassicFase6ModeMeta[] = [
  { id: "profile", label: "Profil Sosmed", shortLabel: "Profil", defaultSkin: "x_profile" },
  { id: "story", label: "Story & BeReal", shortLabel: "Story", defaultSkin: "ig_story" },
  { id: "story_notes", label: "IG Notes", shortLabel: "Notes", defaultSkin: "ig_note" },
  { id: "live", label: "Live Stream", shortLabel: "Live", defaultSkin: "tiktok_live" },
  { id: "inbox", label: "Kotak Masuk DM", shortLabel: "Inbox", defaultSkin: "imessage_inbox" },
  { id: "corpo", label: "Email & Kantor", shortLabel: "Kantor", defaultSkin: "gmail_thread" },
] as const;

export const CLASSIC_FASE6_SKINS: readonly ClassicFase6SkinMeta[] = [
  { id: "x_profile", mode: "profile", label: "Profil X / Twitter", defaultAspectRatio: "4:5" },
  { id: "ig_profile", mode: "profile", label: "Profil Instagram (Grid & Highlight)", defaultAspectRatio: "4:5" },
  { id: "tiktok_profile", mode: "profile", label: "Profil TikTok", defaultAspectRatio: "4:5" },

  { id: "ig_story", mode: "story", label: "Instagram Story + Music Card", defaultAspectRatio: "9:16" },
  { id: "wa_status", mode: "story", label: "Status WhatsApp", defaultAspectRatio: "9:16" },
  { id: "bereal_dual", mode: "story", label: "BeReal Dual Camera", defaultAspectRatio: "9:16" },
  { id: "story_views", mode: "story", label: "Daftar Penonton Story (Views)", defaultAspectRatio: "9:16" },

  { id: "ig_note", mode: "story_notes", label: "Instagram Notes Strip", defaultAspectRatio: "4:5" },
  { id: "ig_note_reply", mode: "story_notes", label: "Balas Instagram Note (Sheet)", defaultAspectRatio: "4:5" },

  { id: "tiktok_live", mode: "live", label: "TikTok Live (Solo / Co-Host)", defaultAspectRatio: "9:16" },
  { id: "ig_live", mode: "live", label: "Instagram Live", defaultAspectRatio: "9:16" },

  { id: "imessage_inbox", mode: "inbox", label: "Kotak Masuk iMessage", defaultAspectRatio: "4:5" },
  { id: "ig_inbox", mode: "inbox", label: "Kotak Masuk Instagram DM", defaultAspectRatio: "4:5" },
  { id: "x_dm_inbox", mode: "inbox", label: "Kotak Masuk DM X", defaultAspectRatio: "4:5" },

  { id: "gmail_thread", mode: "corpo", label: "Email Thread (Gmail)", defaultAspectRatio: "4:5" },
  { id: "teams_work_chat", mode: "corpo", label: "Work Chat (Microsoft Teams)", defaultAspectRatio: "4:5" },
] as const;

export const CLASSIC_FASE6_LIMITS = {
  maxGridPhotos: 9,
  maxHighlights: 8,
  maxViewers: 12,
  maxNotes: 10,
  maxLiveComments: 14,
  maxInboxRows: 12,
  maxEmails: 8,
} as const;

export const CLASSIC_SERIES_TEMPLATE_MAX = 12;
export const CLASSIC_SERIES_TEMPLATE_MAX_BYTES = 32 * 1024;

const SKIN_MAP = new Map(CLASSIC_FASE6_SKINS.map((s) => [s.id, s]));
const MODE_DEFAULT_SKIN = new Map(CLASSIC_FASE6_MODE_META.map((m) => [m.id, m.defaultSkin]));

export function sanitizeFase6Text(raw: unknown, maxLen: number = CLASSIC_LIMITS.maxTextLen): string {
  if (typeof raw !== "string" && typeof raw !== "number") return "";
  const cleaned = String(raw)
    .replace(/<script[\s\S]*?>[\s\S]*?<\/script>/gi, "")
    .replace(/<style[\s\S]*?>[\s\S]*?<\/style>/gi, "")
    .replace(/<[^>]+>/g, "")
    .replace(/\u2014/g, "-")
    .replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]/g, "")
    .trim();
  return cleaned.length > maxLen ? cleaned.slice(0, maxLen) : cleaned;
}

export function sanitizeFase6MediaUrl(raw: unknown): string {
  if (typeof raw !== "string") return "";
  const trimmed = raw.trim();
  if (!trimmed || trimmed.length > 2048) return "";
  const lower = trimmed.toLowerCase();
  if (
    lower.startsWith("javascript:") ||
    lower.startsWith("vbscript:") ||
    lower.startsWith("file:") ||
    lower.startsWith("data:image/svg") ||
    lower.startsWith("data:text/")
  ) {
    return "";
  }
  if (
    lower.startsWith("https://") ||
    lower.startsWith("http://") ||
    lower.startsWith("/") ||
    /^data:image\/(png|jpeg|jpg|webp|gif);base64,[a-z0-9+/=]+$/i.test(trimmed)
  ) {
    return trimmed;
  }
  return "";
}

export function normalizeFase6Skin(
  rawSkin: string | null | undefined,
  mode: ClassicFase6Mode
): string {
  const candidate = (rawSkin || "").trim().toLowerCase();
  if (!candidate || isBannedClassicSkin(candidate)) {
    return MODE_DEFAULT_SKIN.get(mode) || "x_profile";
  }
  const found = SKIN_MAP.get(candidate);
  if (found && found.mode === mode) {
    return found.id;
  }
  return MODE_DEFAULT_SKIN.get(mode) || "x_profile";
}

export function defaultModeForFase6Skin(rawSkin: string | null | undefined): ClassicFase6Mode | null {
  const candidate = (rawSkin || "").trim().toLowerCase();
  if (!candidate || isBannedClassicSkin(candidate)) return null;
  return SKIN_MAP.get(candidate)?.mode ?? null;
}

export interface Fase6GridPhotoItem {
  id: string;
  url: string;
  caption: string;
  isPinned?: boolean;
  isVideo?: boolean;
  viewsText?: string;
}

export interface Fase6HighlightItem {
  id: string;
  title: string;
  coverUrl: string;
}

export interface ClassicProfileDoc {
  characterId?: number;
  characterKey: string;
  displayName: string;
  handle: string;
  avatarUrl: string;
  bannerUrl: string;
  verifiedTier: "none" | "blue" | "gold" | "grey";
  bio: string;
  locationText: string;
  linkText: string;
  joinedText: string;
  followingCount: string;
  followersCount: string;
  postsOrLikesCount: string;
  isFollowing: boolean;
  highlights: Fase6HighlightItem[];
  gridPhotos: Fase6GridPhotoItem[];
  pinnedText: string;
}

export function extractProfileDoc(docJson: Record<string, any> | undefined): ClassicProfileDoc {
  const d = docJson || {};
  const tierRaw = String(d.verifiedTier || "none").toLowerCase();
  const verifiedTier =
    tierRaw === "blue" || tierRaw === "gold" || tierRaw === "grey" ? tierRaw : "none";

  const highlights: Fase6HighlightItem[] = Array.isArray(d.highlights)
    ? d.highlights.slice(0, CLASSIC_FASE6_LIMITS.maxHighlights).map((h: any, idx: number) => ({
        id: sanitizeFase6Text(h?.id || `hl_${idx}`, 40),
        title: sanitizeFase6Text(h?.title ?? "Moment", 28) || "Moment",
        coverUrl: sanitizeFase6MediaUrl(h?.coverUrl),
      }))
    : [];

  const gridPhotos: Fase6GridPhotoItem[] = Array.isArray(d.gridPhotos)
    ? d.gridPhotos.slice(0, CLASSIC_FASE6_LIMITS.maxGridPhotos).map((g: any, idx: number) => ({
        id: sanitizeFase6Text(g?.id || `gp_${idx}`, 40),
        url: sanitizeFase6MediaUrl(g?.url),
        caption: sanitizeFase6Text(g?.caption, 120),
        isPinned: Boolean(g?.isPinned),
        isVideo: Boolean(g?.isVideo),
        viewsText: sanitizeFase6Text(g?.viewsText ?? "12.4K", 24),
      }))
    : [];

  return {
    characterId: typeof d.characterId === "number" ? d.characterId : undefined,
    characterKey: sanitizeFase6Text(d.characterKey, 64),
    displayName: sanitizeFase6Text(d.displayName ?? "Kai Pratama", 60) || "Kai Pratama",
    handle: sanitizeFase6Text(d.handle ?? "@kaipratama", 48) || "@kaipratama",
    avatarUrl: sanitizeFase6MediaUrl(d.avatarUrl),
    bannerUrl: sanitizeFase6MediaUrl(d.bannerUrl),
    verifiedTier,
    bio: sanitizeFase6Text(d.bio ?? "Jakarta · Kopi & lemburan.\nSemua tokoh di sini fiktif.", 240),
    locationText: sanitizeFase6Text(d.locationText ?? "Jakarta Selatan", 48),
    linkText: sanitizeFase6Text(d.linkText ?? "altverse.web.id/cerita", 64),
    joinedText: sanitizeFase6Text(d.joinedText ?? "Bergabung Mei 2022", 48),
    followingCount: sanitizeFase6Text(d.followingCount ?? "148", 20),
    followersCount: sanitizeFase6Text(d.followersCount ?? "42.8K", 20),
    postsOrLikesCount: sanitizeFase6Text(d.postsOrLikesCount ?? "184K", 20),
    isFollowing: Boolean(d.isFollowing),
    highlights,
    gridPhotos,
    pinnedText: sanitizeFase6Text(d.pinnedText, 300),
  };
}

export type ClassicStoryBgPresetId =
  | "senja"
  | "fajar"
  | "malam"
  | "laut"
  | "mawar"
  | "abu";

export interface ClassicStoryBgPreset {
  id: ClassicStoryBgPresetId;
  label: string;
  labelEn: string;
  gradient: string;
  swatch: string;
}

export const CLASSIC_STORY_BG_PRESETS: readonly ClassicStoryBgPreset[] = [
  {
    id: "senja",
    label: "Senja",
    labelEn: "Dusk",
    gradient: "linear-gradient(155deg, #EA580C 0%, #B91C1C 48%, #3B122C 100%)",
    swatch: "#EA580C",
  },
  {
    id: "fajar",
    label: "Fajar",
    labelEn: "Dawn",
    gradient: "linear-gradient(155deg, #F59E0B 0%, #FB7185 52%, #7C2D12 100%)",
    swatch: "#F59E0B",
  },
  {
    id: "malam",
    label: "Malam",
    labelEn: "Night",
    gradient: "linear-gradient(155deg, #0F172A 0%, #1E293B 55%, #090D16 100%)",
    swatch: "#1E293B",
  },
  {
    id: "laut",
    label: "Laut",
    labelEn: "Ocean",
    gradient: "linear-gradient(155deg, #0E7490 0%, #155E75 50%, #0C2D48 100%)",
    swatch: "#0E7490",
  },
  {
    id: "mawar",
    label: "Mawar",
    labelEn: "Rose",
    gradient: "linear-gradient(155deg, #BE185D 0%, #881337 55%, #3B0A1E 100%)",
    swatch: "#BE185D",
  },
  {
    id: "abu",
    label: "Abu",
    labelEn: "Slate",
    gradient: "linear-gradient(155deg, #52525B 0%, #27272A 55%, #18181B 100%)",
    swatch: "#52525B",
  },
] as const;

export function getStoryBgPreset(raw?: string | null): ClassicStoryBgPreset {
  const key = (raw || "").trim().toLowerCase();
  return (
    CLASSIC_STORY_BG_PRESETS.find((p) => p.id === key) ??
    CLASSIC_STORY_BG_PRESETS[2]
  );
}

export interface Fase6StoryViewerItem {
  id: string;
  name: string;
  handle: string;
  avatarUrl: string;
  likedStory?: boolean;
  repliedText?: string;
}

export interface ClassicStoryDoc {
  characterId?: number;
  characterKey: string;
  displayName: string;
  avatarUrl: string;
  timeAgo: string;
  timeText: string;
  mediaUrl: string;
  frontCameraUrl: string;
  caption: string;
  bgPreset: ClassicStoryBgPresetId;
  stickerText: string;
  musicTitle: string;
  musicArtist: string;
  locationTag: string;
  closeFriends: boolean;
  viewCount: string;
  viewers: Fase6StoryViewerItem[];
}

export function extractStoryDoc(docJson: Record<string, any> | undefined): ClassicStoryDoc {
  const d = docJson || {};
  const viewers: Fase6StoryViewerItem[] = Array.isArray(d.viewers)
    ? d.viewers.slice(0, CLASSIC_FASE6_LIMITS.maxViewers).map((v: any, idx: number) => ({
        id: sanitizeFase6Text(v?.id || `vw_${idx}`, 40),
        name: sanitizeFase6Text(v?.name ?? "Penonton", 48) || "Penonton",
        handle: sanitizeFase6Text(v?.handle ?? "@user", 40),
        avatarUrl: sanitizeFase6MediaUrl(v?.avatarUrl),
        likedStory: Boolean(v?.likedStory),
        repliedText: sanitizeFase6Text(v?.repliedText, 120),
      }))
    : [];

  const resolvedName =
    sanitizeFase6Text(d.displayName ?? d.authorName ?? "kaipratama", 48) ||
    "kaipratama";
  const resolvedTime = sanitizeFase6Text(
    d.timeText ?? d.timeAgo ?? "14m",
    32,
  );
  const resolvedCaption = sanitizeFase6Text(
    d.caption ?? d.text ?? "Hujan di Sudirman, belum bisa pulang.",
    260,
  );
  const resolvedBgPreset = getStoryBgPreset(d.bgPreset).id;

  return {
    characterId: typeof d.characterId === "number" ? d.characterId : undefined,
    characterKey: sanitizeFase6Text(d.characterKey, 64),
    displayName: resolvedName,
    avatarUrl: sanitizeFase6MediaUrl(d.avatarUrl),
    timeAgo: resolvedTime,
    timeText: resolvedTime,
    mediaUrl: sanitizeFase6MediaUrl(d.mediaUrl),
    frontCameraUrl: sanitizeFase6MediaUrl(d.frontCameraUrl),
    caption: resolvedCaption,
    bgPreset: resolvedBgPreset,
    stickerText: sanitizeFase6Text(d.stickerText, 120),
    musicTitle: sanitizeFase6Text(d.musicTitle ?? "Lantas", 64),
    musicArtist: sanitizeFase6Text(d.musicArtist ?? "Juicy Luicy", 64),
    locationTag: sanitizeFase6Text(d.locationTag ?? "SCBD, Jakarta", 48),
    closeFriends: Boolean(d.closeFriends),
    viewCount: sanitizeFase6Text(d.viewCount ?? "128", 16),
    viewers,
  };
}

export interface Fase6NoteItem {
  id: string;
  name: string;
  avatarUrl: string;
  note: string;
  musicTitle?: string;
  isMe?: boolean;
}

export interface ClassicStoryNotesDoc {
  headerHandle: string;
  notes: Fase6NoteItem[];
  targetName: string;
  targetAvatarUrl: string;
  targetNote: string;
  replyText: string;
  replyTime: string;
}

export function extractStoryNotesDoc(docJson: Record<string, any> | undefined): ClassicStoryNotesDoc {
  const d = docJson || {};
  const notes: Fase6NoteItem[] = Array.isArray(d.notes)
    ? d.notes.slice(0, CLASSIC_FASE6_LIMITS.maxNotes).map((n: any, idx: number) => ({
        id: sanitizeFase6Text(n?.id || `nt_${idx}`, 40),
        name: sanitizeFase6Text(n?.name ?? "Kontak", 36) || "Kontak",
        avatarUrl: sanitizeFase6MediaUrl(n?.avatarUrl),
        note: sanitizeFase6Text(n?.note ?? "...", 90),
        musicTitle: sanitizeFase6Text(n?.musicTitle, 48),
        isMe: Boolean(n?.isMe),
      }))
    : [];

  return {
    headerHandle: sanitizeFase6Text(d.headerHandle ?? "senakirana", 48) || "senakirana",
    notes,
    targetName: sanitizeFase6Text(d.targetName ?? "kaipratama", 48) || "kaipratama",
    targetAvatarUrl: sanitizeFase6MediaUrl(d.targetAvatarUrl),
    targetNote: sanitizeFase6Text(d.targetNote ?? "Yang masih melek, sini.", 120),
    replyText: sanitizeFase6Text(d.replyText ?? "Baru aja mau matiin lampu, kenapa?", 240),
    replyTime: sanitizeFase6Text(d.replyTime ?? "23:48", 20),
  };
}

export interface Fase6LiveCommentItem {
  id: string;
  author: string;
  text: string;
  badgeText?: string;
}

export interface ClassicLiveDoc {
  hostName: string;
  hostHandle: string;
  hostAvatarUrl: string;
  coHostName: string;
  coHostAvatarUrl: string;
  mainMediaUrl: string;
  coHostMediaUrl: string;
  viewerCount: string;
  likeCount: string;
  titleText: string;
  pinnedComment: string;
  liveComments: Fase6LiveCommentItem[];
}

export function extractLiveDoc(docJson: Record<string, any> | undefined): ClassicLiveDoc {
  const d = docJson || {};
  const liveComments: Fase6LiveCommentItem[] = Array.isArray(d.liveComments)
    ? d.liveComments.slice(0, CLASSIC_FASE6_LIMITS.maxLiveComments).map((c: any, idx: number) => ({
        id: sanitizeFase6Text(c?.id || `lc_${idx}`, 40),
        author: sanitizeFase6Text(c?.author ?? "penonton", 40) || "penonton",
        text: sanitizeFase6Text(c?.text ?? "", 160),
        badgeText: sanitizeFase6Text(c?.badgeText, 24),
      }))
    : [];

  return {
    hostName: sanitizeFase6Text(d.hostName ?? "Kai Pratama", 48) || "Kai Pratama",
    hostHandle: sanitizeFase6Text(d.hostHandle ?? "@kaipratama", 48) || "@kaipratama",
    hostAvatarUrl: sanitizeFase6MediaUrl(d.hostAvatarUrl),
    coHostName: sanitizeFase6Text(d.coHostName, 48),
    coHostAvatarUrl: sanitizeFase6MediaUrl(d.coHostAvatarUrl),
    mainMediaUrl: sanitizeFase6MediaUrl(d.mainMediaUrl),
    coHostMediaUrl: sanitizeFase6MediaUrl(d.coHostMediaUrl),
    viewerCount: sanitizeFase6Text(d.viewerCount ?? "3.4K", 16),
    likeCount: sanitizeFase6Text(d.likeCount ?? "18.2K", 16),
    titleText: sanitizeFase6Text(d.titleText ?? "Klarifikasi malam ini...", 120),
    pinnedComment: sanitizeFase6Text(d.pinnedComment, 140),
    liveComments,
  };
}

export interface Fase6InboxRowItem {
  id: string;
  name: string;
  handle: string;
  avatarUrl: string;
  preview: string;
  timeText: string;
  unreadCount: number;
  isMuted?: boolean;
  isPinned?: boolean;
  verified?: boolean;
}

export interface ClassicInboxDoc {
  ownerHandle: string;
  unreadTotal: string;
  searchQuery: string;
  inboxRows: Fase6InboxRowItem[];
}

export function extractInboxDoc(docJson: Record<string, any> | undefined): ClassicInboxDoc {
  const d = docJson || {};
  const inboxRows: Fase6InboxRowItem[] = Array.isArray(d.inboxRows)
    ? d.inboxRows.slice(0, CLASSIC_FASE6_LIMITS.maxInboxRows).map((r: any, idx: number) => ({
        id: sanitizeFase6Text(r?.id || `ib_${idx}`, 40),
        name: sanitizeFase6Text(r?.name ?? "Kontak", 48) || "Kontak",
        handle: sanitizeFase6Text(r?.handle, 40),
        avatarUrl: sanitizeFase6MediaUrl(r?.avatarUrl),
        preview: sanitizeFase6Text(r?.preview ?? "", 160),
        timeText: sanitizeFase6Text(r?.timeText ?? "21:14", 24),
        unreadCount: Math.max(0, Math.min(999, Number(r?.unreadCount) || 0)),
        isMuted: Boolean(r?.isMuted),
        isPinned: Boolean(r?.isPinned),
        verified: Boolean(r?.verified),
      }))
    : [];

  return {
    ownerHandle: sanitizeFase6Text(d.ownerHandle ?? "senakirana", 48) || "senakirana",
    unreadTotal: sanitizeFase6Text(d.unreadTotal ?? "4", 12),
    searchQuery: sanitizeFase6Text(d.searchQuery, 60),
    inboxRows,
  };
}

export interface Fase6EmailMessageItem {
  id: string;
  senderName: string;
  senderEmail: string;
  recipientLine: string;
  timeText: string;
  body: string;
  attachmentName?: string;
}

export interface ClassicCorpoDoc {
  subject: string;
  labelTag: string;
  channelTitle: string;
  teamName: string;
  emails: Fase6EmailMessageItem[];
}

export function extractCorpoDoc(docJson: Record<string, any> | undefined): ClassicCorpoDoc {
  const d = docJson || {};
  const emails: Fase6EmailMessageItem[] = Array.isArray(d.emails)
    ? d.emails.slice(0, CLASSIC_FASE6_LIMITS.maxEmails).map((m: any, idx: number) => ({
        id: sanitizeFase6Text(m?.id || `em_${idx}`, 40),
        senderName: sanitizeFase6Text(m?.senderName ?? "Divisi HRD", 60) || "Divisi HRD",
        senderEmail: sanitizeFase6Text(m?.senderEmail ?? "hrd@perusahaan-fiktif.co.id", 80),
        recipientLine: sanitizeFase6Text(m?.recipientLine ?? "kepada saya", 80),
        timeText: sanitizeFase6Text(m?.timeText ?? "09:12", 32),
        body: sanitizeFase6Text(m?.body ?? "", 1600),
        attachmentName: sanitizeFase6Text(m?.attachmentName, 80),
      }))
    : [];

  return {
    subject: sanitizeFase6Text(d.subject ?? "[RAHASIA] Perubahan Susunan Tim Proyek", 140),
    labelTag: sanitizeFase6Text(d.labelTag ?? "Kotak Masuk", 32),
    channelTitle: sanitizeFase6Text(d.channelTitle ?? "# divisi-kreatif", 60),
    teamName: sanitizeFase6Text(d.teamName ?? "PT Niskala Digital Fiktif", 60),
    emails,
  };
}

export type ClassicExtendedPanelRecord = ClassicPanelRecord & {
  id?: number;
  panel_uid?: string;
  rendered_url?: string;
};

export function createStarterFase6Panel(
  mode: ClassicFase6Mode,
  rawSkin: string | undefined,
  cast: ClassicCastMember[],
  theme: "light" | "dark" = "light",
  watermarkText = "Altverse · Cerita Fiksi",
  sortOrder = 1
): ClassicExtendedPanelRecord {
  const skin = normalizeFase6Skin(rawSkin, mode);
  const skinMeta = SKIN_MAP.get(skin);
  const ratio: ClassicAspectRatio = skinMeta?.defaultAspectRatio || "4:5";

  const first = cast[0];
  const second = cast[1] || cast[0];
  const p1Resolved = first ? resolvePanelParticipant(cast, first.char_key) : undefined;
  const p2Resolved = second ? resolvePanelParticipant(cast, second.char_key) : undefined;
  const p1Name = p1Resolved?.display_name || "Kai Pratama";
  const p1Handle = p1Resolved?.handle ? `@${p1Resolved.handle.replace(/^@/, "")}` : "@kaipratama";
  const p1Avatar = sanitizeFase6MediaUrl(p1Resolved?.avatar_url);
  const p2Name = p2Resolved?.display_name || "Sena Kirana";
  const p2Handle = p2Resolved?.handle ? `@${p2Resolved.handle.replace(/^@/, "")}` : "@senakirana";
  const p2Avatar = sanitizeFase6MediaUrl(p2Resolved?.avatar_url);

  let docJson: Record<string, any> = {
    watermarkText: clampWatermarkText(watermarkText),
    showWatermark: true,
    showStatusBar: true,
    statusBar: { time: "21:15", network: "5G", battery: 84 },
  };

  if (mode === "profile") {
    docJson = {
      ...docJson,
      characterId: (first as any)?.id,
      characterKey: first?.char_key || "",
      displayName: p1Name,
      handle: p1Handle,
      avatarUrl: p1Avatar,
      verifiedTier: first?.verified_tier || "none",
      bio: (first as any)?.bio || "Jakarta · Kopi hitam & deadline jam 11 malam.\nSemua tokoh di sini fiktif.",
      locationText: "Jakarta Selatan",
      linkText: "altverse.web.id",
      joinedText: "Bergabung Mei 2021",
      followingCount: "142",
      followersCount: "18.4K",
      postsOrLikesCount: "249K",
      highlights: [
        { id: makeClassicUid("hl"), title: "Jakarta", coverUrl: "" },
        { id: makeClassicUid("hl"), title: "Kantor", coverUrl: "" },
        { id: makeClassicUid("hl"), title: "Malam", coverUrl: "" },
      ],
      gridPhotos: [
        { id: makeClassicUid("gp"), url: "", caption: "Lantai 14 malam ini", isPinned: true, viewsText: "24.1K" },
        { id: makeClassicUid("gp"), url: "", caption: "Kopi kedua", viewsText: "11.8K" },
        { id: makeClassicUid("gp"), url: "", caption: "Pulang telat", viewsText: "9.4K" },
      ],
      pinnedText: "Jangan percaya semua yang kelihatan baik-baik saja di timeline.",
    };
  } else if (mode === "story") {
    const isWaStatus = skin === "wa_status";
    docJson = {
      ...docJson,
      characterId: (first as any)?.id,
      characterKey: first?.char_key || "",
      displayName: p1Name,
      avatarUrl: p1Avatar,
      timeAgo: isWaStatus ? "Hari ini, 23:12" : "14m",
      timeText: isWaStatus ? "Hari ini, 23:12" : "14m",
      bgPreset: isWaStatus ? "senja" : "malam",
      caption:
        skin === "bereal_dual"
          ? "Terjebak lembur bareng orang yang salah."
          : isWaStatus
            ? "Kadang diam jauh lebih jujur daripada menjelaskan."
            : "Hujan belum berhenti dari tadi sore.",
      musicTitle: isWaStatus ? "" : "Lantas",
      musicArtist: isWaStatus ? "" : "Juicy Luicy",
      locationTag: isWaStatus ? "" : "Sudirman, Jakarta",
      closeFriends: skin === "ig_story",
      viewCount: "84",
      viewers: [
        { id: makeClassicUid("vw"), name: p2Name, handle: p2Handle, avatarUrl: p2Avatar, likedStory: true },
        { id: makeClassicUid("vw"), name: "Raka Bagaskara", handle: "@rakabagas", avatarUrl: "", likedStory: false },
      ],
    };
  } else if (mode === "story_notes") {
    docJson = {
      ...docJson,
      headerHandle: p1Handle.replace(/^@/, ""),
      targetName: p1Name,
      targetAvatarUrl: p1Avatar,
      targetNote: "Ada yang masih melek di jam segini?",
      replyText: "Aku baru selesai rapat. Mau ketemu di bawah?",
      replyTime: "23:42",
      notes: [
        { id: makeClassicUid("nt"), name: "Catatan Anda", note: "Jangan chat dulu.", isMe: true, avatarUrl: "" },
        { id: makeClassicUid("nt"), name: p1Name, note: "Butuh kopi.", musicTitle: "Multo - Cup of Joe", avatarUrl: p1Avatar },
        { id: makeClassicUid("nt"), name: p2Name, note: "Pulang duluan ya.", avatarUrl: p2Avatar },
      ],
    };
  } else if (mode === "live") {
    docJson = {
      ...docJson,
      hostName: p1Name,
      hostHandle: p1Handle,
      hostAvatarUrl: p1Avatar,
      coHostName: skin === "tiktok_live" ? p2Name : "",
      coHostAvatarUrl: p2Avatar,
      viewerCount: "4.8K",
      likeCount: "31.2K",
      titleText: "Jawab rumor yang beredar hari ini",
      pinnedComment: "Mohon jaga komentar tetap kondusif ya guys.",
      liveComments: [
        { id: makeClassicUid("lc"), author: "nabila.id", text: "Beneran satu divisi sama dia?!" },
        { id: makeClassicUid("lc"), author: "dimas_k", text: "Spill kronologi yang di parkiran dong" },
        { id: makeClassicUid("lc"), author: "tania.s", text: "Ekspresinya tegang banget woy" },
      ],
    };
  } else if (mode === "inbox") {
    docJson = {
      ...docJson,
      ownerHandle: p2Handle.replace(/^@/, ""),
      unreadTotal: "3",
      searchQuery: "",
      inboxRows: [
        {
          id: makeClassicUid("ib"),
          name: p1Name,
          handle: p1Handle,
          avatarUrl: p1Avatar,
          preview: "Jangan turun ke basement dulu sebelum aku chat.",
          timeText: "23:41",
          unreadCount: 2,
          isPinned: true,
        },
        {
          id: makeClassicUid("ib"),
          name: p2Name,
          handle: p2Handle,
          avatarUrl: p2Avatar,
          preview: "File presentasi udah kupindah ke folder rahasia.",
          timeText: "22:18",
          unreadCount: 1,
        },
        {
          id: makeClassicUid("ib"),
          name: "Grup Divisi Kreatif",
          handle: "",
          avatarUrl: "",
          preview: "Besok pagi jam 08.00 briefing darurat di ruang kaca.",
          timeText: "19:05",
          unreadCount: 0,
          isMuted: true,
        },
      ],
    };
  } else {
    docJson = {
      ...docJson,
      subject: "[PENTING] Pergantian PIC Proyek Q4",
      labelTag: "Kotak Masuk",
      channelTitle: "# tim-eksklusif",
      teamName: "PT Niskala Media Fiktif",
      emails: [
        {
          id: makeClassicUid("em"),
          senderName: p1Name,
          senderEmail: "kai.pratama@niskala-fiktif.id",
          recipientLine: "kepada saya, Direksi",
          timeText: "09:14 (2 jam lalu)",
          body: "Selamat pagi.\n\nMulai hari ini seluruh berkas tender dipindahkan ke akses terbatas. Harap tidak membahas hal ini di luar kanal resmi.\n\nSalam,\n" + p1Name,
          attachmentName: "Draft_Tender_Final_v3.pdf",
        },
        {
          id: makeClassicUid("em"),
          senderName: p2Name,
          senderEmail: "sena.kirana@niskala-fiktif.id",
          recipientLine: "kepada " + p1Name,
          timeText: "09:27",
          body: "Diterima. Aku butuh konfirmasi soal lampiran halaman 4 sebelum jam makan siang.",
        },
      ],
    };
  }

  return {
    client_uid: makeClassicUid(mode),
    sort_order: sortOrder,
    mode,
    skin,
    theme: skin === "tiktok_live" || skin === "ig_live" || skin === "bereal_dual" ? "dark" : theme,
    aspect_ratio: ratio,
    needs_rerender: true,
    doc_json: docJson as ClassicPanelDocJson,
  };
}

function mapLegacyChatSkin(raw: string | undefined): string {
  const s = (raw || "").toLowerCase().trim();
  if (s === "wa" || s === "whatsapp") return "whatsapp";
  if (s === "ig" || s === "ig_dm" || s === "instagram") return "ig_dm";
  if (s === "tele" || s === "telegram") return "telegram";
  if (s === "line") return "line";
  if (s === "discord") return "discord";
  if (s === "kakao" || s === "kakaotalk") return "kakao";
  if (s === "messenger" || s === "fb") return "messenger";
  return "imessage_glass";
}

export function convertLegacyAuScriptToClassicPanels(
  rawScript: unknown,
  cast: ClassicCastMember[],
  options?: { watermarkText?: string }
): ClassicExtendedPanelRecord[] {
  let blocks: any[] = [];
  if (Array.isArray(rawScript)) {
    blocks = rawScript;
  } else if (typeof rawScript === "string") {
    try {
      const parsed = JSON.parse(rawScript);
      if (Array.isArray(parsed)) blocks = parsed;
      else if (Array.isArray(parsed?.blocks)) blocks = parsed.blocks;
    } catch {
      const fallback = parseOutlineDialogueLines(rawScript, cast, {
        watermarkText: options?.watermarkText,
      });
      return fallback;
    }
  } else if (rawScript && typeof rawScript === "object" && Array.isArray((rawScript as any).blocks)) {
    blocks = (rawScript as any).blocks;
  }

  const wm = clampWatermarkText(options?.watermarkText || "Altverse · Cerita Fiksi");
  const out: ClassicExtendedPanelRecord[] = [];

  for (const b of blocks.slice(0, CLASSIC_LIMITS.maxPanelsPerEpisode)) {
    if (!b || typeof b !== "object") continue;
    const rawType = String(b.type || b.mode || "").toLowerCase().trim();
    const theme: "light" | "dark" = b.theme === "dark" ? "dark" : "light";
    const order = out.length + 1;

    if (rawType === "chat" || rawType === "bubble" || Array.isArray(b.messages)) {
      const skin = mapLegacyChatSkin(b.skin ?? b.appStyle);
      const rawMsgs = Array.isArray(b.messages)
        ? b.messages
        : typeof b.text === "string" && b.text.trim().length > 0
          ? [
              {
                sender: b.sender ?? "Tokoh",
                text: b.text,
                time: b.time ?? "21:15",
                isMe: Boolean(b.isMe || b.is_right || b.align === "right" || b.side === "right"),
              },
            ]
          : [];
      const msgs = rawMsgs.slice(0, CLASSIC_LIMITS.maxMessagesPerPanel).map((m: any, i: number) => {
        const isMe = Boolean(m?.isMe || m?.is_right || m?.align === "right" || m?.side === "right");
        return {
          id: makeClassicUid(`lgm_${i}`),
          kind: m?.kind === "separator" ? "separator" : "text",
          senderId: isMe ? "me" : makeClassicUid("lgc"),
          sender: sanitizeFase6Text(m?.sender ?? (isMe ? "Kamu" : "Tokoh"), 48),
          text: sanitizeFase6Text(m?.text ?? "", CLASSIC_LIMITS.maxTextLen),
          time: sanitizeFase6Text(m?.time ?? "21:15", 20),
          isMe,
          status: "read",
        };
      });
      out.push({
        client_uid: makeClassicUid("lg_chat"),
        sort_order: order,
        mode: "chat",
        skin,
        theme,
        aspect_ratio: "4:5",
        needs_rerender: true,
        doc_json: {
          headerTitle: sanitizeFase6Text(b.headerTitle || b.title || "Obrolan", 60),
          headerSubtitle: sanitizeFase6Text(b.headerSubtitle || "online", 60),
          watermarkText: wm,
          showWatermark: true,
          showStatusBar: true,
          statusBar: { time: "21:15", network: "5G", battery: 82 },
          messages: msgs,
        } as ClassicPanelDocJson,
      });
    } else if (rawType === "twt" || rawType === "tweet" || rawType === "x" || rawType === "threads" || rawType === "ig" || rawType === "instagram" || rawType === "post") {
      const targetSkin = normalizePostSkin(
        rawType === "threads" ? "threads_post" : rawType === "ig" || rawType === "instagram" ? "instagram" : b.skin || "twitter"
      );
      const p = createStarterPostPanel(cast, targetSkin, "4:5", wm);
      p.sort_order = order;
      p.theme = theme;
      p.doc_json = {
        ...p.doc_json,
        authorName: sanitizeFase6Text(b.name || b.authorName || p.doc_json.authorName, 60),
        authorHandle: sanitizeFase6Text(b.handle || b.authorHandle || p.doc_json.authorHandle, 48),
        body: sanitizeFase6Text(b.text || b.caption || b.body || "", CLASSIC_LIMITS.maxTextLen),
        likes: String(b.likes ?? p.doc_json.likes ?? "120"),
      };
      out.push(p);
    } else if (rawType === "narration" || rawType === "narrative" || rawType === "paper" || rawType === "prose" || rawType === "quote" || rawType === "lyric") {
      const nSkin = rawType === "quote" || rawType === "lyric" ? "dark" : b.skin || "paper";
      const p = createStarterNarrationPanel(nSkin, "4:5", wm);
      p.sort_order = order;
      p.theme = theme;
      p.doc_json = {
        ...p.doc_json,
        title: sanitizeFase6Text(b.title || "", 120),
        text: sanitizeFase6Text(b.text || b.body || "", CLASSIC_LIMITS.maxTextLen),
      };
      out.push(p);
    } else if (rawType === "lockscreen" || rawType === "notif") {
      const p = createStarterLockscreenPanel(cast, "4:5", wm);
      p.sort_order = order;
      p.theme = theme;
      p.doc_json = {
        ...p.doc_json,
        timeText: sanitizeFase6Text(b.timeText || "21:45", 20),
        notifications: Array.isArray(b.notifications)
          ? b.notifications.slice(0, 8).map((n: any, idx: number) => ({
              id: makeClassicUid(`lgn_${idx}`),
              app: sanitizeFase6Text(n?.app || "WhatsApp", 36),
              title: sanitizeFase6Text(n?.title || "Pesan", 60),
              body: sanitizeFase6Text(n?.body || "", 240),
              time: sanitizeFase6Text(n?.time || "baru saja", 24),
            }))
          : p.doc_json.notifications,
      };
      out.push(p);
    } else if (rawType === "email" || rawType === "gmail" || rawType === "corpo") {
      const p = createStarterFase6Panel("corpo", "gmail_thread", cast, theme, wm, order);
      p.doc_json = {
        ...p.doc_json,
        subject: sanitizeFase6Text(b.subject || p.doc_json.subject, 140),
        emails: [
          {
            id: makeClassicUid("lgem"),
            senderName: sanitizeFase6Text(b.senderName || "Pengirim", 60),
            senderEmail: sanitizeFase6Text(b.senderEmail || "sender@fiktif.id", 80),
            recipientLine: "kepada saya",
            timeText: sanitizeFase6Text(b.timeText || "09:15", 32),
            body: sanitizeFase6Text(b.body || b.text || "", 1600),
          },
        ],
      };
      out.push(p);
    } else if (rawType === "story" || rawType === "ig_story") {
      const p = createStarterFase6Panel("story", "ig_story", cast, theme, wm, order);
      p.doc_json = { ...p.doc_json, caption: sanitizeFase6Text(b.caption || b.text || "", 260) };
      out.push(p);
    } else if (rawType === "profile" || rawType === "x_profile") {
      out.push(createStarterFase6Panel("profile", "x_profile", cast, theme, wm, order));
    } else if (rawType === "image" || rawType === "photo") {
      const url = sanitizeFase6MediaUrl(b.url || b.image_url);
      const p = createStarterImagePanel(url, "4:5", wm);
      p.sort_order = order;
      p.theme = theme;
      p.doc_json = { ...p.doc_json, caption: sanitizeFase6Text(b.caption || "", 200) };
      out.push(p);
    }
  }

  return out;
}

export interface ClassicSeriesPanelTemplate {
  id: string;
  name: string;
  mode: string;
  skin: string;
  theme: "light" | "dark";
  aspect_ratio: ClassicAspectRatio;
  doc_json: ClassicPanelDocJson;
  saved_at: string;
}

export function extractSeriesTemplatesFromSettings(
  settings: Record<string, any> | null | undefined
): ClassicSeriesPanelTemplate[] {
  const raw = settings?.panel_templates;
  if (!Array.isArray(raw)) return [];
  return raw
    .filter((t: any) => t && typeof t === "object" && typeof t.mode === "string" && typeof t.skin === "string")
    .filter((t: any) => !isBannedClassicSkin(t.skin))
    .slice(0, CLASSIC_SERIES_TEMPLATE_MAX)
    .map((t: any, idx: number) => ({
      id: sanitizeFase6Text(t.id || `tpl_${idx}`, 48),
      name: sanitizeFase6Text(t.name || `Template ${idx + 1}`, 48) || `Template ${idx + 1}`,
      mode: sanitizeFase6Text(t.mode, 32),
      skin: sanitizeFase6Text(t.skin, 40),
      theme: t.theme === "dark" ? "dark" : "light",
      aspect_ratio: (t.aspect_ratio === "1:1" || t.aspect_ratio === "3:4" || t.aspect_ratio === "9:16"
        ? t.aspect_ratio
        : "4:5") as ClassicAspectRatio,
      doc_json: cloneClassicDocJson(t.doc_json || {}),
      saved_at: sanitizeFase6Text(t.saved_at || "", 40),
    }));
}

export function savePanelAsSeriesTemplate(
  settings: Record<string, any> | null | undefined,
  templateName: string,
  panel: ClassicExtendedPanelRecord
): Record<string, any> {
  const existing = extractSeriesTemplatesFromSettings(settings);
  const safeSkin = isBannedClassicSkin(panel.skin) ? "imessage_glass" : panel.skin;
  const cleanDoc = cloneClassicDocJson(panel.doc_json || {});
  delete (cleanDoc as any).panel_uid;
  delete (cleanDoc as any).rendered_url;

  const entry: ClassicSeriesPanelTemplate = {
    id: makeClassicUid("tpl"),
    name: sanitizeFase6Text(templateName, 48) || "Template Panel",
    mode: sanitizeFase6Text(panel.mode || "chat", 32),
    skin: safeSkin,
    theme: panel.theme === "dark" ? "dark" : "light",
    aspect_ratio: panel.aspect_ratio || "4:5",
    doc_json: cleanDoc,
    saved_at: new Date().toISOString(),
  };

  let nextList = [entry, ...existing].slice(0, CLASSIC_SERIES_TEMPLATE_MAX);
  while (
    nextList.length > 1 &&
    new TextEncoder().encode(JSON.stringify(nextList)).length > CLASSIC_SERIES_TEMPLATE_MAX_BYTES
  ) {
    nextList = nextList.slice(0, nextList.length - 1);
  }

  return {
    ...(settings || {}),
    panel_templates: nextList,
  };
}

export function deleteSeriesTemplateFromSettings(
  settings: Record<string, any> | null | undefined,
  templateId: string
): Record<string, any> {
  const existing = extractSeriesTemplatesFromSettings(settings).filter((t) => t.id !== templateId);
  return {
    ...(settings || {}),
    panel_templates: existing,
  };
}

export function instantiatePanelFromTemplate(
  template: ClassicSeriesPanelTemplate,
  sortOrder = 1
): ClassicExtendedPanelRecord {
  return {
    client_uid: makeClassicUid("from_tpl"),
    sort_order: sortOrder,
    mode: template.mode,
    skin: isBannedClassicSkin(template.skin) ? "imessage_glass" : template.skin,
    theme: template.theme === "dark" ? "dark" : "light",
    aspect_ratio: template.aspect_ratio || "4:5",
    needs_rerender: true,
    doc_json: cloneClassicDocJson(template.doc_json),
  };
}

export interface PromoCaptionInput {
  seriesTitle: string;
  episodeTitle: string;
  panelCount: number;
  watermarkText?: string;
  hashtags?: string[];
}

export function buildPromoCaption(input: PromoCaptionInput): string {
  const series = sanitizeFase6Text(input.seriesTitle || "AU Classic", 120);
  const episode = sanitizeFase6Text(input.episodeTitle || "Episode Baru", 120);
  const wm = clampWatermarkText(input.watermarkText || "Altverse · Cerita Fiksi");
  const tags = (input.hashtags && input.hashtags.length > 0
    ? input.hashtags
    : ["AUIndonesia", "Altverse", "CeritaFiksi"])
    .slice(0, 8)
    .map((t) => `#${t.replace(/^#+/, "").replace(/[^a-zA-Z0-9_]/g, "")}`)
    .filter((t) => t.length > 1);

  return [
    `${series} - ${episode}`,
    `Total ${input.panelCount} slide siap dibaca penuh di Altverse.`,
    "",
    `Cerita fiksi · Dibuat di Altverse Studio (${wm})`,
    tags.join(" "),
  ].join("\n");
}

import {
  CLASSIC_EXPORT_PRESETS,
  buildClassicExportFilename,
  buildEpisodePromoCopy,
  chunkSlidesForPlatform,
  type ClassicExportFilenameInput,
  type ClassicExportPreset,
  type ClassicExportPresetId,
  type EpisodePromoCopyInput,
} from "./classic-export-helpers.ts";

export {
  CLASSIC_EXPORT_PRESETS,
  buildClassicExportFilename,
  buildEpisodePromoCopy,
  chunkSlidesForPlatform,
  type ClassicExportFilenameInput,
  type ClassicExportPreset,
  type ClassicExportPresetId,
  type EpisodePromoCopyInput,
};

export interface PromoSlideFileInput {
  index: number;
  mimeType: string;
  blob: Blob;
  filename?: string;
}

export async function buildPromoPackZip(options: {
  seriesTitle: string;
  episodeTitle: string;
  episodeNumber?: number | string;
  useCleanFilenames?: boolean;
  watermarkText?: string;
  hashtags?: string[];
  slides: PromoSlideFileInput[];
}): Promise<Blob> {
  const zip = new JSZip();
  const sorted = [...options.slides].sort((a, b) => a.index - b.index);

  for (const slide of sorted) {
    const ext = slide.mimeType.includes("webp")
      ? "webp"
      : slide.mimeType.includes("jpeg") || slide.mimeType.includes("jpg")
        ? "jpg"
        : "png";
    const fileName =
      slide.filename ||
      (options.useCleanFilenames
        ? buildClassicExportFilename({
            slideIndex: slide.index,
            episodeNumber: options.episodeNumber,
            episodeTitle: options.episodeTitle,
            seriesTitle: options.seriesTitle,
            ext,
          })
        : `slide-${String(slide.index).padStart(2, "0")}.${ext}`);
    zip.file(fileName, await slide.blob.arrayBuffer());
  }

  zip.file(
    "caption-promo.txt",
    buildPromoCaption({
      seriesTitle: options.seriesTitle,
      episodeTitle: options.episodeTitle,
      panelCount: sorted.length,
      watermarkText: options.watermarkText,
      hashtags: options.hashtags,
    })
  );

  return zip.generateAsync({ type: "blob" });
}
