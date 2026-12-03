/**
 * Skema dan normalizer AU Classic v2 (Web & Studio).
 *
 * Mengadopsi arsitektur terbaik referensi studio AU Classic:
 * 1. Live-Linked Cast Roster: setiap panel merujuk `characterId` / `senderId`
 *    sehingga perubahan nama, @handle, avatar, role Discord, atau centang
 *    verified otomatis memperbarui seluruh panel di semua episode, ditambah
 *    dukungan `participantNameOverrides` (nama kontak khusus per panel).
 * 2. 11 kategori dan katalog skin yang diuji terhadap kontrak bersama dengan
 *    Non-Destructive Skin Switching (ganti skin tidak menghapus isi pesan/post).
 * 3. Universal Top Notification Banner, Visual Effect Overlay (Flashback Sepia,
 *    Film Grain, Cold Memory), dan Watermark penulis.
 */

export const AU_CLASSIC_FORMAT_VERSION = 2;

export type ClassicVerifiedTier = "none" | "blue" | "gold" | "grey";

export interface ClassicCharacter {
  id: string;
  name: string;
  fullName?: string;
  handle?: string;
  avatarUrl?: string;
  avatarColor?: string;
  verifiedTier?: ClassicVerifiedTier;
  roleColor?: string;
  roleTag?: string;
  isProtagonist?: boolean;
}

export type ClassicCategoryId =
  | "chat"
  | "post"
  | "narration"
  | "profile"
  | "story"
  | "story_notes"
  | "call"
  | "lockscreen"
  | "live"
  | "inbox"
  | "corpo"
  | "dating"
  | "search"
  | "image";

export interface ClassicSkinDefinition {
  id: string;
  label: string;
  category: ClassicCategoryId;
  legacyType: "chat" | "tweet" | "narasi" | "call" | "image";
  badge: string;
}

export const CLASSIC_PANEL_CATEGORIES: {
  id: ClassicCategoryId;
  label: string;
  description: string;
}[] = [
  { id: "chat", label: "Chat & DM", description: "iMessage iOS 26 Glass, WhatsApp, IG DM, LINE, Discord, TikTok DM, Collage" },
  { id: "post", label: "Post Medsos", description: "X/Twitter (Quote & Threaded Replies), IG Carousel, Facebook, TikTok" },
  { id: "narration", label: "Narasi & Kertas", description: "Notes, Dark, Sticky, Scene Card, Kertas Garis, Kraft, Kusut, Kanvas Foto" },
  { id: "profile", label: "Profil Akun", description: "Profil X/Twitter, Instagram Grid & Highlights, TikTok Profile" },
  { id: "story", label: "Story & Views", description: "IG Story (Stiker & Music Card), BeReal Dual Cam, Daftar Views Story" },
  { id: "story_notes", label: "Story Notes", description: "Gelembung IG Note + Musik & Bottom Sheet Balasan Note" },
  { id: "call", label: "Panggilan", description: "iOS Audio/FaceTime, Group FaceTime 6 Orang, Discord Voice Call" },
  { id: "lockscreen", label: "Lockscreen", description: "Layar Kunci iOS Terbaru + Tumpukan Notifikasi Kaca + Music Player" },
  { id: "live", label: "Live Stream", description: "TikTok Live (Solo / PK Co-Host + Gift) & Instagram Live" },
  { id: "inbox", label: "Daftar Inbox", description: "Daftar Pesan Masuk iMessage, IG DM Ring, TikTok Inbox" },
  { id: "corpo", label: "Kantor / Corpo", description: "Thread Email Gmail & Obrolan Kerja Microsoft Teams" },
  { id: "dating", label: "Kencan / Bumble", description: "Bumble Kartu Swipe & Match" },
  { id: "search", label: "Pencarian Web", description: "Halaman Pencarian Google & Autocomplete" },
];

export const CLASSIC_SKINS: ClassicSkinDefinition[] = [
  // 1. Chat
  { id: "imessage_glass", label: "iMessage (iOS Liquid Glass)", category: "chat", legacyType: "chat", badge: "iOS 26 Glass" },
  { id: "imessage", label: "iMessage (iOS Classic)", category: "chat", legacyType: "chat", badge: "iOS" },
  { id: "whatsapp", label: "WhatsApp iOS", category: "chat", legacyType: "chat", badge: "WA" },
  { id: "ig_dm", label: "Instagram DM", category: "chat", legacyType: "chat", badge: "IG DM" },
  { id: "line", label: "LINE Messenger", category: "chat", legacyType: "chat", badge: "LINE" },
  { id: "telegram", label: "Telegram", category: "chat", legacyType: "chat", badge: "Telegram" },
  { id: "messenger", label: "Messenger", category: "chat", legacyType: "chat", badge: "Messenger" },
  { id: "kakao", label: "KakaoTalk", category: "chat", legacyType: "chat", badge: "KakaoTalk" },
  { id: "discord", label: "Discord Channel", category: "chat", legacyType: "chat", badge: "Discord" },
  { id: "tiktok_dm", label: "TikTok DM (Streak)", category: "chat", legacyType: "chat", badge: "TikTok" },
  { id: "creative_collage", label: "Creative Photo Collage Chat", category: "chat", legacyType: "chat", badge: "Collage" },
  // 2. Post
  { id: "twitter", label: "X / Twitter Post & Thread", category: "post", legacyType: "tweet", badge: "X" },
  { id: "threads_post", label: "Threads Post", category: "post", legacyType: "tweet", badge: "Threads" },
  { id: "instagram", label: "Instagram Feed Carousel", category: "post", legacyType: "tweet", badge: "IG Post" },
  { id: "facebook", label: "Facebook Wall Post", category: "post", legacyType: "tweet", badge: "FB" },
  { id: "tiktok_post", label: "TikTok Video Post", category: "post", legacyType: "tweet", badge: "TikTok" },
  // 3. Narration (8 skins)
  { id: "dark", label: "Dark Cinematic", category: "narration", legacyType: "narasi", badge: "Dark" },
  { id: "light", label: "Apple Notes Putih", category: "narration", legacyType: "narasi", badge: "Notes" },
  { id: "sticky_yellow", label: "Sticky Note Kuning", category: "narration", legacyType: "narasi", badge: "Sticky" },
  { id: "paper", label: "Kertas Novel Hangat", category: "narration", legacyType: "narasi", badge: "Novel" },
  { id: "ruled_paper", label: "Kertas Buku Bergaris", category: "narration", legacyType: "narasi", badge: "Ruled" },
  { id: "kraft_paper", label: "Kertas Cokelat Kraft", category: "narration", legacyType: "narasi", badge: "Kraft" },
  { id: "crumpled_paper", label: "Kertas Putih Kusut", category: "narration", legacyType: "narasi", badge: "Crumpled" },
  { id: "creative_bg", label: "Kanvas Foto Estetik", category: "narration", legacyType: "narasi", badge: "Canvas" },
  // 4. Profile (3 skins)
  { id: "x_profile", label: "Profil X / Twitter", category: "profile", legacyType: "tweet", badge: "X Profile" },
  { id: "ig_profile", label: "Profil Instagram (Grid & Highlight)", category: "profile", legacyType: "tweet", badge: "IG Profile" },
  { id: "tiktok_profile", label: "Profil TikTok", category: "profile", legacyType: "tweet", badge: "TT Profile" },
  // 5. Story (3 skins)
  { id: "ig_story", label: "Instagram Story + Music Card", category: "story", legacyType: "tweet", badge: "IG Story" },
  { id: "bereal_dual", label: "BeReal Dual Camera", category: "story", legacyType: "tweet", badge: "BeReal" },
  { id: "story_views", label: "Daftar Penonton Story (Views)", category: "story", legacyType: "tweet", badge: "Views" },
  // 6. Story Notes (2 skins)
  { id: "ig_note", label: "Instagram Notes Strip", category: "story_notes", legacyType: "tweet", badge: "IG Note" },
  { id: "ig_note_reply", label: "Balas Instagram Note (Sheet)", category: "story_notes", legacyType: "tweet", badge: "Note Reply" },
  // 7. Calls (4 skins)
  { id: "ios_audio", label: "Panggilan Suara iOS Terbaru", category: "call", legacyType: "call", badge: "iOS Call" },
  { id: "ios_video", label: "FaceTime Video Call", category: "call", legacyType: "call", badge: "FaceTime" },
  { id: "group_facetime", label: "Group FaceTime (Grid)", category: "call", legacyType: "call", badge: "Group Call" },
  { id: "discord_call", label: "Discord Voice Channel", category: "call", legacyType: "call", badge: "Discord VC" },
  // 8. Lockscreen (1 skin)
  { id: "ios_lockscreen", label: "iOS Lockscreen + Music & Notif", category: "lockscreen", legacyType: "call", badge: "Lockscreen" },
  // 9. Live (2 skins)
  { id: "tiktok_live", label: "TikTok Live (Solo / Co-Host)", category: "live", legacyType: "tweet", badge: "TT Live" },
  { id: "ig_live", label: "Instagram Live", category: "live", legacyType: "tweet", badge: "IG Live" },
  // 10. Inbox (2 skins)
  { id: "imessage_inbox", label: "Kotak Masuk iMessage", category: "inbox", legacyType: "chat", badge: "Inbox" },
  { id: "ig_inbox", label: "Kotak Masuk Instagram DM", category: "inbox", legacyType: "chat", badge: "IG Inbox" },
  // 11. Corpo (2 skins)
  { id: "gmail_thread", label: "Email Thread (Gmail)", category: "corpo", legacyType: "narasi", badge: "Email" },
  { id: "teams_work_chat", label: "Work Chat (Microsoft Teams)", category: "corpo", legacyType: "chat", badge: "Teams" },
  { id: "upload_image", label: "Upload Foto Langsung", category: "narration", legacyType: "image", badge: "Foto" },
  { id: "photo_collage", label: "Kolase Foto (2-4 Grid)", category: "narration", legacyType: "image", badge: "Kolase" },
  { id: "cover_title", label: "Kartu Judul / Cover Part", category: "narration", legacyType: "image", badge: "Cover" },
  // 12. Phase 7 skins (WhatsApp Status, Bumble suite, X suite, Google Search)
  { id: "wa_status", label: "Status WhatsApp", category: "story", legacyType: "tweet", badge: "WA Status" },
  { id: "bumble_swipe", label: "Bumble Kartu Swipe", category: "dating", legacyType: "tweet", badge: "Bumble" },
  { id: "bumble_match", label: "Bumble It's a Match", category: "dating", legacyType: "tweet", badge: "Match" },
  { id: "bumble_chat", label: "Bumble Chat", category: "chat", legacyType: "chat", badge: "Bumble" },
  { id: "x_dm", label: "X / Twitter DM", category: "chat", legacyType: "chat", badge: "X DM" },
  { id: "x_dm_inbox", label: "Kotak Masuk DM X", category: "inbox", legacyType: "chat", badge: "X Inbox" },
  { id: "x_home", label: "Beranda X (Multi-Post)", category: "post", legacyType: "tweet", badge: "X Home" },
  { id: "google_search", label: "Pencarian Google", category: "search", legacyType: "narasi", badge: "Google" },
];

export interface ClassicNotificationBanner {
  enabled: boolean;
  app: "imessage" | "whatsapp" | "instagram" | "x";
  senderId?: string;
  senderName?: string;
  title?: string;
  body: string;
  time?: string;
}

export type ClassicVisualEffect = "none" | "flashback_sepia" | "film_grain" | "cold_blue";

export interface ClassicWatermark {
  enabled: boolean;
  text: string;
  position: "bottom-right" | "bottom-left" | "top-right" | "top-left";
  opacity?: number;
}

export interface ClassicChatMessage {
  id?: string;
  senderId?: string;
  sender: string;
  text: string;
  time: string;
  isMe: boolean;
  status?: "sent" | "delivered" | "read";
  // Fitur pesan kaya (rich chat features)
  timeSeparatorBefore?: string;
  replyToSender?: string;
  replyToText?: string;
  reaction?: string;
  imageUrl?: string;
  voiceDuration?: string;
  fileName?: string;
  fileSize?: string;
  isEdited?: boolean;
  isUnsent?: boolean;
  eventLabel?: string; // misal: "Panggilan suara berakhir · 12m 04d"
}

export interface ClassicSocialReply {
  id: string;
  authorId?: string;
  authorName: string;
  handle: string;
  text: string;
  time?: string;
  likes?: string;
  replyToHandle?: string;
  imageUrl?: string;
  verifiedTier?: ClassicVerifiedTier;
}

export interface ClassicQuotePost {
  enabled: boolean;
  authorId?: string;
  authorName: string;
  handle: string;
  body: string;
  imageUrl?: string;
}

/**
 * Me-resolve identitas karakter secara live dari daftar `characters` proyek.
 * Mendukung `participantNameOverrides` agar nama kontak di header chat bisa
 * diganti khusus untuk satu panel tanpa merusak data master di Cast.
 */
export function resolveClassicCharacter(
  characters: ClassicCharacter[],
  characterIdOrName?: string,
  panelOverrides?: Record<string, string>
): ClassicCharacter {
  const key = (characterIdOrName ?? "").trim();
  const found =
    characters.find((c) => c.id === key) ??
    characters.find((c) => c.name.toLowerCase() === key.toLowerCase()) ??
    characters.find((c) => (c.handle ?? "").toLowerCase() === key.replace(/^@/, "").toLowerCase());

  if (!found) {
    const fallbackName = key || "Karakter";
    const override = panelOverrides?.[fallbackName];
    return {
      id: fallbackName,
      name: override && override.trim() ? override.trim() : fallbackName,
      handle: fallbackName.toLowerCase().replace(/\s+/g, "_"),
      avatarColor: "#38BDF8",
      verifiedTier: "none",
    };
  }

  const override = panelOverrides?.[found.id] ?? panelOverrides?.[found.name];
  return {
    ...found,
    name: override && override.trim() ? override.trim() : found.name,
    handle: (found.handle || found.name.toLowerCase().replace(/\s+/g, "_")).replace(/^@/, ""),
    avatarColor: found.avatarColor || "#38BDF8",
    verifiedTier: found.verifiedTier || "none",
  };
}

/**
 * Mengganti skin panel secara non-destruktif (mempertahankan seluruh isi
 * pesan, komentar, kutipan, dan pengaturan banner).
 */
export function switchClassicPanelSkin(
  block: Record<string, any>,
  nextSkinId: string
): Record<string, any> {
  const def = CLASSIC_SKINS.find((s) => s.id === nextSkinId);
  if (!def) return { ...block };

  const next: Record<string, any> = {
    ...block,
    category: def.category,
    skin: def.id,
    type: def.legacyType,
  };

  if (def.legacyType === "chat") {
    next.appStyle = def.id;
    if (!next.text && Array.isArray(next.messages) && next.messages.length > 0) {
      next.text = next.messages[0].text || "";
    }
  } else if (def.legacyType === "tweet") {
    next.socialType = def.id;
  } else if (def.legacyType === "narasi") {
    next.style = def.id;
  } else if (def.legacyType === "call") {
    next.callStyle = def.id;
  }

  return next;
}

/**
 * Menduplikasi satu panel untuk "Duplicate-First Workflow" (membuat beat
 * adegan berikutnya tepat setelah panel saat ini).
 */
export function duplicateClassicBlock(block: Record<string, any>): Record<string, any> {
  const cloned = JSON.parse(JSON.stringify(block));
  cloned.id = `blk_${Date.now()}_${Math.random().toString(36).slice(2, 7)}`;
  return cloned;
}

