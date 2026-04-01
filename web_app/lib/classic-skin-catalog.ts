import {
  CLASSIC_CHAT_SKIN_IDS,
  type ClassicChatHeaderStyle,
  type ClassicChatWallpaperPreset,
} from "./classic-studio-logic.ts";
import { CLASSIC_POST_SKINS } from "./classic-post-logic.ts";
import {
  CLASSIC_CALL_SKINS,
  CLASSIC_NARRATION_SKINS,
} from "./classic-fase3-logic.ts";
import { CLASSIC_IMAGE_SKINS } from "./classic-fase4-logic.ts";
import { CLASSIC_FASE6_SKINS } from "./classic-fase6-logic.ts";
import { CLASSIC_DATING_SKINS } from "./classic-dating-logic.ts";
import { CLASSIC_SEARCH_SKINS } from "./classic-search-logic.ts";

export type SkinOption = { id: string; label: string; mode: string };

export type ClassicSkinCategoryId =
  | "quick"
  | "whatsapp"
  | "instagram"
  | "x"
  | "bumble"
  | "other_chat"
  | "call_work"
  | "narration_other";

export interface ClassicSkinCategoryMeta {
  id: ClassicSkinCategoryId;
  labelId: string;
  labelEn: string;
}

export const CLASSIC_SKIN_CATEGORIES: readonly ClassicSkinCategoryMeta[] = [
  { id: "quick", labelId: "Mulai Cepat", labelEn: "Quick Start" },
  { id: "whatsapp", labelId: "WhatsApp", labelEn: "WhatsApp" },
  { id: "instagram", labelId: "Instagram", labelEn: "Instagram" },
  { id: "x", labelId: "X", labelEn: "X" },
  { id: "bumble", labelId: "Bumble", labelEn: "Bumble" },
  { id: "other_chat", labelId: "Chat Lainnya", labelEn: "Other Chat" },
  {
    id: "call_work",
    labelId: "Telepon, Email & Kerja",
    labelEn: "Call, Email & Work",
  },
  {
    id: "narration_other",
    labelId: "Narasi, Layar Kunci & Lainnya",
    labelEn: "Narration, Lockscreen & More",
  },
] as const;

export interface ClassicSkinCatalogEntry {
  id: string;
  mode: string;
  labelId: string;
  labelEn: string;
  subtitleId: string;
  subtitleEn: string;
  category: Exclude<ClassicSkinCategoryId, "quick">;
  quickStart?: boolean;
  quickCardId?: string;
  supportsMultiImage?: boolean;
  defaultHeaderStyle?: ClassicChatHeaderStyle;
  defaultWallpaperPreset?: ClassicChatWallpaperPreset;
  keywords: string[];
}

export interface ClassicSkinGroup {
  id: ClassicSkinCategoryId;
  labelId: string;
  labelEn: string;
  items: ClassicSkinCatalogEntry[];
}

const chatLabels: Record<string, string> = {
  imessage_glass: "iMessage Liquid Glass",
  imessage: "iMessage Classic",
  whatsapp: "WhatsApp iOS",
  ig_dm: "Instagram DM",
  line: "LINE",
  telegram: "Telegram",
  messenger: "Messenger",
  tiktok_dm: "TikTok DM",
  discord: "Discord",
  kakao: "KakaoTalk",
  creative_collage: "Kolase Foto Chat",
  bumble_chat: "Bumble Chat",
  x_dm: "X / Twitter DM",
};

export const classicSkinFallback: readonly SkinOption[] = [
  ...CLASSIC_CHAT_SKIN_IDS.map((id) => ({
    id,
    label: chatLabels[id] ?? id,
    mode: "chat",
  })),
  ...CLASSIC_POST_SKINS.map((option) => ({ ...option, mode: "post" })),
  ...CLASSIC_NARRATION_SKINS.map((option) => ({ ...option, mode: "narration" })),
  ...CLASSIC_CALL_SKINS.map((option) => ({ ...option, mode: "call" })),
  { id: "ios_lockscreen", label: "iOS Lockscreen", mode: "lockscreen" },
  ...CLASSIC_IMAGE_SKINS.map((option) => ({
    ...option,
    mode: option.id === "cover_title" ? "cover" : "image",
  })),
  ...CLASSIC_FASE6_SKINS,
  ...CLASSIC_DATING_SKINS,
  ...CLASSIC_SEARCH_SKINS,
];

interface SkinMetaOverride {
  labelId?: string;
  labelEn: string;
  subtitleId: string;
  subtitleEn: string;
  category: Exclude<ClassicSkinCategoryId, "quick">;
  quickStart?: boolean;
  quickCardId?: string;
  supportsMultiImage?: boolean;
  defaultHeaderStyle?: ClassicChatHeaderStyle;
  defaultWallpaperPreset?: ClassicChatWallpaperPreset;
  keywords: string[];
}

// Structured app metadata covering every skin in classicSkinFallback
// plus extensibility slots for upcoming skins (bumble, google_search).
const SKIN_CATALOG_META: Record<string, SkinMetaOverride> = {
  // WhatsApp
  whatsapp: {
    labelId: "WhatsApp iOS",
    labelEn: "WhatsApp iOS",
    subtitleId: "Chat WA iOS + centang biru",
    subtitleEn: "WA iOS chat + read receipts",
    category: "whatsapp",
    quickStart: true,
    quickCardId: "whatsapp",
    defaultHeaderStyle: "glass",
    defaultWallpaperPreset: "default_wa",
    keywords: ["whatsapp", "wa", "chat", "pesan", "ios", "grup", "group"],
  },
  wa_status: {
    labelId: "Status WhatsApp",
    labelEn: "WhatsApp Status",
    subtitleId: "Status teks gradien atau foto WA",
    subtitleEn: "Gradient text or photo WA status",
    category: "whatsapp",
    keywords: ["whatsapp", "wa", "status", "story", "stories", "gradien", "update"],
  },

  // Instagram
  ig_dm: {
    labelId: "Instagram DM",
    labelEn: "Instagram DM",
    subtitleId: "Pesan langsung Instagram",
    subtitleEn: "Direct message on Instagram",
    category: "instagram",
    quickStart: true,
    quickCardId: "ig_dm",
    defaultHeaderStyle: "classic",
    keywords: ["instagram", "ig", "dm", "chat", "pesan", "direct"],
  },
  instagram: {
    labelId: "Post Instagram",
    labelEn: "Instagram Post",
    subtitleId: "Feed foto & caption IG",
    subtitleEn: "Photo feed post & caption",
    category: "instagram",
    quickStart: true,
    quickCardId: "post_ig",
    keywords: ["instagram", "ig", "post", "feed", "foto", "photo", "caption"],
  },
  ig_story: {
    labelId: "Instagram Story",
    labelEn: "Instagram Story",
    subtitleId: "Story 9:16 + musik & stiker",
    subtitleEn: "9:16 story + music & sticker",
    category: "instagram",
    quickStart: true,
    quickCardId: "ig_story",
    keywords: ["instagram", "ig", "story", "stories", "close friends", "musik"],
  },
  story_views: {
    labelId: "Penonton Story (Views)",
    labelEn: "Story Views List",
    subtitleId: "Daftar akun yang melihat story",
    subtitleEn: "List of accounts who viewed story",
    category: "instagram",
    keywords: ["instagram", "ig", "story", "views", "penonton", "lihat", "stalk"],
  },
  ig_profile: {
    labelId: "Profil Instagram",
    labelEn: "Instagram Profile",
    subtitleId: "Bio, highlight & grid foto IG",
    subtitleEn: "Bio, highlights & IG photo grid",
    category: "instagram",
    quickStart: true,
    quickCardId: "profil_ig",
    keywords: ["instagram", "ig", "profil", "profile", "bio", "grid", "highlight"],
  },
  ig_inbox: {
    labelId: "Kotak Masuk & Notif IG",
    labelEn: "IG Inbox & Activity",
    subtitleId: "Daftar pesan masuk & request IG",
    subtitleEn: "DM inbox & message requests",
    category: "instagram",
    quickStart: true,
    quickCardId: "notif_ig",
    keywords: ["instagram", "ig", "inbox", "notif", "notifikasi", "activity", "dm"],
  },
  ig_note: {
    labelId: "Instagram Notes",
    labelEn: "Instagram Notes",
    subtitleId: "Deretan catatan singkat IG",
    subtitleEn: "Short notes strip on IG",
    category: "instagram",
    keywords: ["instagram", "ig", "notes", "note", "catatan", "musik"],
  },
  ig_note_reply: {
    labelId: "Balas Instagram Note",
    labelEn: "Reply IG Note",
    subtitleId: "Balasan cepat ke note teman",
    subtitleEn: "Quick reply sheet to a note",
    category: "instagram",
    keywords: ["instagram", "ig", "notes", "note", "balas", "reply", "catatan"],
  },
  ig_live: {
    labelId: "Instagram Live",
    labelEn: "Instagram Live",
    subtitleId: "Siaran langsung IG + komentar",
    subtitleEn: "IG live stream + comments",
    category: "instagram",
    keywords: ["instagram", "ig", "live", "stream", "siaran", "komentar"],
  },
  threads_post: {
    labelId: "Post Threads",
    labelEn: "Threads Post",
    subtitleId: "Unggahan teks & balasan Threads",
    subtitleEn: "Threads text post & replies",
    category: "instagram",
    keywords: ["threads", "instagram", "meta", "post", "status", "utasan"],
  },

  // X
  twitter: {
    labelId: "Post X / Twitter",
    labelEn: "X / Twitter Post",
    subtitleId: "Tweet, quote & thread X",
    subtitleEn: "Tweet, quote & X thread",
    category: "x",
    quickStart: true,
    quickCardId: "post_x",
    keywords: ["x", "twitter", "tweet", "post", "thread", "utasan", "fess", "menfess"],
  },
  x_profile: {
    labelId: "Profil X / Twitter",
    labelEn: "X / Twitter Profile",
    subtitleId: "Bio, banner & pinned tweet",
    subtitleEn: "Bio, banner & pinned post",
    category: "x",
    keywords: ["x", "twitter", "profil", "profile", "bio", "banner", "akun"],
  },
  x_home: {
    labelId: "Beranda X (Multi-Post)",
    labelEn: "X Home Timeline",
    subtitleId: "Linimasa Untuk Anda / Mengikuti berisi beberapa post",
    subtitleEn: "For you / Following multi-post X feed",
    category: "x",
    keywords: ["x", "twitter", "home", "beranda", "timeline", "for you", "following", "feed", "linimasa"],
  },
  x_dm: {
    labelId: "DM X / Twitter",
    labelEn: "X / Twitter DM",
    subtitleId: "Pesan langsung (Direct Message) X",
    subtitleEn: "Direct message conversation on X",
    category: "x",
    keywords: ["x", "twitter", "dm", "chat", "pesan", "direct", "message"],
  },
  x_dm_inbox: {
    labelId: "Kotak Masuk DM X",
    labelEn: "X DM Inbox",
    subtitleId: "Daftar pesan masuk DM di X",
    subtitleEn: "Direct message inbox list on X",
    category: "x",
    keywords: ["x", "twitter", "dm", "inbox", "kotak masuk", "messages", "daftar pesan"],
  },

  // Bumble
  bumble_swipe: {
    labelId: "Bumble Kartu Swipe",
    labelEn: "Bumble Swipe Card",
    subtitleId: "Profil kencan + aksi swipe kiri/kanan",
    subtitleEn: "Dating profile card + swipe left/right",
    category: "bumble",
    keywords: ["bumble", "dating", "kencan", "swipe", "kartu", "card", "match", "like", "nope"],
  },
  bumble_match: {
    labelId: "Bumble It's a Match",
    labelEn: "Bumble It's a Match",
    subtitleId: "Layar match kuning Bumble dua tokoh",
    subtitleEn: "Yellow Bumble match screen for two characters",
    category: "bumble",
    keywords: ["bumble", "dating", "kencan", "match", "cocok", "jodoh", "pasangan"],
  },
  bumble_chat: {
    labelId: "Bumble Chat",
    labelEn: "Bumble Chat",
    subtitleId: "Obrolan bubble kuning khas Bumble",
    subtitleEn: "Yellow bubble chat on Bumble",
    category: "bumble",
    keywords: ["bumble", "dating", "kencan", "match", "chat", "pesan", "obrolan"],
  },

  // Other Chat
  imessage_glass: {
    labelId: "iMessage Kaca (iOS 26)",
    labelEn: "iMessage Liquid Glass",
    subtitleId: "Chat iMessage gaya kaca modern",
    subtitleEn: "Modern frosted glass iMessage",
    category: "other_chat",
    quickStart: true,
    quickCardId: "imessage",
    defaultHeaderStyle: "glass",
    keywords: ["imessage", "iphone", "ios", "sms", "chat", "pesan", "glass", "kaca"],
  },
  imessage: {
    labelId: "iMessage Klasik",
    labelEn: "iMessage Classic",
    subtitleId: "Chat iMessage & SMS klasik",
    subtitleEn: "Classic iMessage & SMS chat",
    category: "other_chat",
    keywords: ["imessage", "iphone", "ios", "sms", "chat", "pesan", "klasik"],
  },
  imessage_inbox: {
    labelId: "Kotak Masuk iMessage",
    labelEn: "iMessage Inbox",
    subtitleId: "Daftar obrolan & pesan belum dibaca",
    subtitleEn: "Conversation list & unread badges",
    category: "other_chat",
    keywords: ["imessage", "inbox", "kotak masuk", "daftar chat", "messages"],
  },
  line: {
    labelId: "LINE Chat",
    labelEn: "LINE Chat",
    subtitleId: "Chat LINE dengan tanda Read",
    subtitleEn: "LINE chat with Read marker",
    category: "other_chat",
    keywords: ["line", "chat", "pesan", "read"],
  },
  telegram: {
    labelId: "Telegram",
    labelEn: "Telegram",
    subtitleId: "Chat Telegram & last seen",
    subtitleEn: "Telegram chat & last seen",
    category: "other_chat",
    keywords: ["telegram", "tele", "chat", "pesan", "channel"],
  },
  messenger: {
    labelId: "Messenger",
    labelEn: "Messenger",
    subtitleId: "Chat Facebook Messenger",
    subtitleEn: "Facebook Messenger chat",
    category: "other_chat",
    keywords: ["messenger", "facebook", "fb", "chat", "pesan"],
  },
  tiktok_dm: {
    labelId: "TikTok DM",
    labelEn: "TikTok DM",
    subtitleId: "Pesan langsung TikTok",
    subtitleEn: "Direct message on TikTok",
    category: "other_chat",
    keywords: ["tiktok", "dm", "chat", "pesan"],
  },
  discord: {
    labelId: "Discord",
    labelEn: "Discord",
    subtitleId: "Channel server & tag role Discord",
    subtitleEn: "Server channel & role tags",
    category: "other_chat",
    keywords: ["discord", "server", "channel", "chat", "gaming", "role"],
  },
  kakao: {
    labelId: "KakaoTalk",
    labelEn: "KakaoTalk",
    subtitleId: "Chat KakaoTalk gaya Korea",
    subtitleEn: "Korean KakaoTalk chat style",
    category: "other_chat",
    keywords: ["kakao", "kakaotalk", "chat", "korea", "kpop"],
  },
  creative_collage: {
    labelId: "Kolase Foto Chat",
    labelEn: "Chat Photo Collage",
    subtitleId: "Percakapan dengan latar kolase foto",
    subtitleEn: "Chat over photo collage canvas",
    category: "other_chat",
    keywords: ["kolase", "collage", "foto", "chat", "kreatif"],
  },
  // Bumble legacy alias compatibility:
  bumble: {
    labelId: "Bumble Chat",
    labelEn: "Bumble Chat",
    subtitleId: "Match & chat aplikasi kencan",
    subtitleEn: "Dating app match & chat",
    category: "bumble",
    keywords: ["bumble", "dating", "kencan", "match", "chat"],
  },

  // Call, Email & Work
  ios_audio: {
    labelId: "Telepon iOS",
    labelEn: "iOS Audio Call",
    subtitleId: "Layar panggilan suara masuk/aktif",
    subtitleEn: "Incoming or active audio call",
    category: "call_work",
    quickStart: true,
    quickCardId: "telepon",
    keywords: ["telepon", "telpon", "call", "phone", "audio", "suara", "ios", "panggilan"],
  },
  ios_video: {
    labelId: "FaceTime Video",
    labelEn: "FaceTime Video",
    subtitleId: "Panggilan video + tampilan PIP",
    subtitleEn: "Video call + PIP view",
    category: "call_work",
    keywords: ["facetime", "video", "call", "telepon", "vc", "panggilan"],
  },
  group_facetime: {
    labelId: "Group FaceTime",
    labelEn: "Group FaceTime",
    subtitleId: "Panggilan grup hingga 6 tokoh",
    subtitleEn: "Group call up to 6 characters",
    category: "call_work",
    keywords: ["group", "grup", "facetime", "call", "telepon", "ramai"],
  },
  discord_call: {
    labelId: "Discord Voice Call",
    labelEn: "Discord Voice Channel",
    subtitleId: "Ruang suara Discord bareng teman",
    subtitleEn: "Discord voice channel room",
    category: "call_work",
    keywords: ["discord", "voice", "call", "telepon", "vc", "mabar"],
  },
  gmail_thread: {
    labelId: "Email (Gmail)",
    labelEn: "Email Thread (Gmail)",
    subtitleId: "Utasan email kantor atau kampus",
    subtitleEn: "Work or campus email thread",
    category: "call_work",
    keywords: ["email", "gmail", "surat", "kantor", "kerja", "work", "hrd", "kampus"],
  },
  teams_work_chat: {
    labelId: "Work Chat (Teams)",
    labelEn: "Work Chat (Teams)",
    subtitleId: "Obrolan tim & lampiran kerja",
    subtitleEn: "Team channel & work attachments",
    category: "call_work",
    keywords: ["teams", "slack", "work", "kerja", "kantor", "meeting", "chat"],
  },

  // Narration, Lockscreen & More
  paper: {
    labelId: "Narasi Kertas Novel",
    labelEn: "Novel Paper Narration",
    subtitleId: "Halaman novel hangat & bersih",
    subtitleEn: "Warm novel prose page",
    category: "narration_other",
    quickStart: true,
    quickCardId: "narasi",
    keywords: ["narasi", "narration", "novel", "kertas", "cerita", "teks", "prosa"],
  },
  light: {
    labelId: "Apple Notes Putih",
    labelEn: "Apple Notes Light",
    subtitleId: "Catatan iPhone mode terang",
    subtitleEn: "Light iPhone Notes page",
    category: "narration_other",
    keywords: ["notes", "catatan", "apple", "narasi", "narration", "diary", "putih"],
  },
  dark: {
    labelId: "Narasi Gelap Sinematik",
    labelEn: "Dark Cinematic Narration",
    subtitleId: "Narasi latar gelap & kutipan",
    subtitleEn: "Dark moody narration & quotes",
    category: "narration_other",
    keywords: ["narasi", "narration", "dark", "gelap", "quote", "kutipan", "notes"],
  },
  sticky_yellow: {
    labelId: "Sticky Note Kuning",
    labelEn: "Yellow Sticky Note",
    subtitleId: "Memo tempel singkat kuning",
    subtitleEn: "Short yellow sticky memo",
    category: "narration_other",
    keywords: ["sticky", "note", "notes", "memo", "kuning", "narasi", "catatan"],
  },
  ruled_paper: {
    labelId: "Kertas Buku Bergaris",
    labelEn: "Ruled Notebook Paper",
    subtitleId: "Halaman buku tulis bergaris",
    subtitleEn: "Lined notebook sheet",
    category: "narration_other",
    keywords: ["kertas", "buku", "bergaris", "notebook", "diary", "narasi", "notes"],
  },
  kraft_paper: {
    labelId: "Kertas Cokelat Kraft",
    labelEn: "Kraft Paper",
    subtitleId: "Surat & catatan kertas cokelat",
    subtitleEn: "Vintage brown kraft sheet",
    category: "narration_other",
    keywords: ["kraft", "kertas", "surat", "cokelat", "vintage", "narasi"],
  },
  crumpled_paper: {
    labelId: "Kertas Putih Kusut",
    labelEn: "Crumpled White Paper",
    subtitleId: "Catatan surat bertekstur kusut",
    subtitleEn: "Textured crumpled letter sheet",
    category: "narration_other",
    keywords: ["kusut", "kertas", "surat", "narasi", "paper"],
  },
  creative_bg: {
    labelId: "Narasi Latar Foto",
    labelEn: "Photo Backdrop Narration",
    subtitleId: "Teks narasi di atas foto pilihan",
    subtitleEn: "Narration text over custom photo",
    category: "narration_other",
    keywords: ["narasi", "foto", "estetik", "backdrop", "kanvas", "quote"],
  },
  ios_lockscreen: {
    labelId: "Layar Kunci & Notifikasi",
    labelEn: "iOS Lock Screen",
    subtitleId: "Jam, pemutar musik & tumpukan notif",
    subtitleEn: "Clock, music player & stacked alerts",
    category: "narration_other",
    quickStart: true,
    quickCardId: "layar_notif",
    keywords: ["lockscreen", "layar kunci", "notif", "notifikasi", "notification", "ios", "jam"],
  },
  upload_image: {
    labelId: "Gambar Sendiri",
    labelEn: "Own Images",
    subtitleId: "Unggah 1 atau banyak gambar sekaligus",
    subtitleEn: "Upload 1 or multiple images at once",
    category: "narration_other",
    quickStart: true,
    quickCardId: "gambar_sendiri",
    supportsMultiImage: true,
    keywords: ["gambar", "foto", "image", "upload", "sendiri", "gallery", "galeri"],
  },
  photo_collage: {
    labelId: "Kolase 2-4 Foto",
    labelEn: "2-4 Photo Collage",
    subtitleId: "Gabungkan 2 sampai 4 foto dalam 1 slide",
    subtitleEn: "Combine 2 to 4 photos in 1 slide",
    category: "narration_other",
    keywords: ["kolase", "collage", "foto", "gambar", "grid"],
  },
  cover_title: {
    labelId: "Cover & Judul Part",
    labelEn: "Cover & Part Title",
    subtitleId: "Kartu pembuka bab atau episode",
    subtitleEn: "Opening title card for chapter",
    category: "narration_other",
    keywords: ["cover", "judul", "part", "bab", "opening", "title", "pembuka"],
  },
  bereal_dual: {
    labelId: "BeReal Dual Kamera",
    labelEn: "BeReal Dual Camera",
    subtitleId: "Foto kamera belakang + selfie PiP",
    subtitleEn: "Back camera + front selfie PiP",
    category: "narration_other",
    keywords: ["bereal", "kamera", "camera", "story", "selfie", "dual"],
  },
  tiktok_post: {
    labelId: "Post TikTok",
    labelEn: "TikTok Post",
    subtitleId: "Tampilan video/foto FYP TikTok",
    subtitleEn: "TikTok FYP video/photo card",
    category: "narration_other",
    keywords: ["tiktok", "fyp", "video", "post"],
  },
  tiktok_profile: {
    labelId: "Profil TikTok",
    labelEn: "TikTok Profile",
    subtitleId: "Halaman profil & grid video TikTok",
    subtitleEn: "TikTok profile & video grid",
    category: "narration_other",
    keywords: ["tiktok", "profil", "profile", "akun", "bio"],
  },
  tiktok_live: {
    labelId: "TikTok Live",
    labelEn: "TikTok Live",
    subtitleId: "Siaran live TikTok solo atau co-host",
    subtitleEn: "TikTok live solo or co-host",
    category: "narration_other",
    keywords: ["tiktok", "live", "stream", "co-host", "komentar"],
  },
  facebook: {
    labelId: "Post Facebook",
    labelEn: "Facebook Post",
    subtitleId: "Status dinding & komentar Facebook",
    subtitleEn: "Facebook wall post & comments",
    category: "narration_other",
    keywords: ["facebook", "fb", "post", "status", "wall"],
  },
  // Fase 2 extensibility slot:
  google_search: {
    labelId: "Pencarian Google",
    labelEn: "Google Search",
    subtitleId: "Riwayat atau hasil pencarian Google",
    subtitleEn: "Google search query & results",
    category: "narration_other",
    keywords: ["google", "search", "cari", "pencarian", "browser"],
  },
};

const QUICK_START_ORDER = [
  "narasi",
  "whatsapp",
  "imessage",
  "ig_dm",
  "post_ig",
  "ig_story",
  "profil_ig",
  "notif_ig",
  "post_x",
  "layar_notif",
  "telepon",
  "gambar_sendiri",
];

function inferCategoryForUnknownSkin(
  opt: SkinOption,
): Exclude<ClassicSkinCategoryId, "quick"> {
  const id = opt.id.toLowerCase();
  const mode = opt.mode.toLowerCase();
  if (id.includes("whatsapp") || id.startsWith("wa_")) return "whatsapp";
  if (id.startsWith("ig_") || id === "instagram" || id.includes("story") || id === "threads_post") {
    return "instagram";
  }
  if (id === "twitter" || id.startsWith("x_")) return "x";
  if (mode === "dating" || id.startsWith("bumble")) return "bumble";
  if (mode === "chat" || mode === "inbox") return "other_chat";
  if (mode === "call" || mode === "corpo") return "call_work";
  return "narration_other";
}

function toCatalogEntry(opt: SkinOption): ClassicSkinCatalogEntry {
  const meta = SKIN_CATALOG_META[opt.id];
  if (meta) {
    return {
      id: opt.id,
      mode: opt.mode,
      labelId: meta.labelId || opt.label,
      labelEn: meta.labelEn,
      subtitleId: meta.subtitleId,
      subtitleEn: meta.subtitleEn,
      category: meta.category,
      quickStart: meta.quickStart,
      quickCardId: meta.quickCardId,
      supportsMultiImage: meta.supportsMultiImage,
      defaultHeaderStyle: meta.defaultHeaderStyle,
      defaultWallpaperPreset: meta.defaultWallpaperPreset,
      keywords: meta.keywords,
    };
  }
  const inferred = inferCategoryForUnknownSkin(opt);
  return {
    id: opt.id,
    mode: opt.mode,
    labelId: opt.label,
    labelEn: opt.label,
    subtitleId: opt.mode,
    subtitleEn: opt.mode,
    category: inferred,
    keywords: [opt.id.toLowerCase(), opt.label.toLowerCase(), opt.mode.toLowerCase()],
  };
}

export function groupClassicSkinsByApp(
  skins: readonly SkinOption[] = classicSkinFallback,
): ClassicSkinGroup[] {
  const entries = skins.map(toCatalogEntry);
  const byCategory = new Map<ClassicSkinCategoryId, ClassicSkinCatalogEntry[]>();
  for (const cat of CLASSIC_SKIN_CATEGORIES) {
    byCategory.set(cat.id, []);
  }

  for (const entry of entries) {
    const list = byCategory.get(entry.category);
    if (list) list.push(entry);
    if (entry.quickStart) {
      byCategory.get("quick")?.push(entry);
    }
  }

  // Sort quick start in intentional UX order
  const quickList = byCategory.get("quick");
  if (quickList) {
    quickList.sort((a, b) => {
      const ia = QUICK_START_ORDER.indexOf(a.quickCardId || a.id);
      const ib = QUICK_START_ORDER.indexOf(b.quickCardId || b.id);
      return (ia === -1 ? 999 : ia) - (ib === -1 ? 999 : ib);
    });
  }

  return CLASSIC_SKIN_CATEGORIES.map((cat) => ({
    id: cat.id,
    labelId: cat.labelId,
    labelEn: cat.labelEn,
    items: byCategory.get(cat.id) ?? [],
  })).filter((group) => group.items.length > 0);
}

export function filterClassicSkinCatalog(
  query: string,
  locale: "id" | "en" = "id",
  categoryId: ClassicSkinCategoryId | "all" = "all",
  skins: readonly SkinOption[] = classicSkinFallback,
): ClassicSkinCatalogEntry[] {
  const groups = groupClassicSkinsByApp(skins);
  let pool: ClassicSkinCatalogEntry[];

  if (categoryId !== "all") {
    pool = groups.find((g) => g.id === categoryId)?.items ?? [];
  } else {
    const seen = new Set<string>();
    pool = [];
    for (const g of groups) {
      for (const item of g.items) {
        const key = `${item.mode}:${item.id}`;
        if (!seen.has(key)) {
          seen.add(key);
          pool.push(item);
        }
      }
    }
  }

  const trimmed = (query || "").trim().toLowerCase();
  if (!trimmed) return pool;

  const tokens = trimmed.split(/\s+/).filter(Boolean);
  const catMap = new Map(CLASSIC_SKIN_CATEGORIES.map((c) => [c.id, c]));

  return pool.filter((item) => {
    const cat = catMap.get(item.category);
    const haystack = [
      item.id,
      item.mode,
      item.labelId,
      item.labelEn,
      item.subtitleId,
      item.subtitleEn,
      cat?.labelId || "",
      cat?.labelEn || "",
      locale === "id" ? item.labelId : item.labelEn,
      ...item.keywords,
    ]
      .join(" ")
      .toLowerCase();
    return tokens.every((tok) => haystack.includes(tok));
  });
}

export function classicSkinOptions(mode: string, source: unknown = []) {
  const modes = mode === "image" ? ["image", "cover"] : [mode];
  const supplied = new Map<string, SkinOption>();
  if (Array.isArray(source)) {
    for (const option of source) {
      if (
        typeof option?.id === "string" &&
        typeof option.label === "string" &&
        modes.includes(option.mode)
      ) {
        supplied.set(option.id, option);
      }
    }
  }
  // Only advertise skins supported by this client. A newer API can ship before
  // its matching renderer, and a temporary API failure still leaves the editor usable.
  return classicSkinFallback
    .filter((option) => modes.includes(option.mode))
    .map((option) => ({
      ...option,
      label: supplied.get(option.id)?.label || option.label,
    }));
}
