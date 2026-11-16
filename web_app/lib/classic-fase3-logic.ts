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

export interface ClassicNarrationSkinMeta {
  id:
    | "light"
    | "dark"
    | "sticky_yellow"
    | "paper"
    | "ruled_paper"
    | "kraft_paper"
    | "crumpled_paper"
    | "creative_bg";
  label: string;
}

export const CLASSIC_NARRATION_SKINS: readonly ClassicNarrationSkinMeta[] = [
  { id: "light", label: "Apple Notes Putih" },
  { id: "dark", label: "Dark Cinematic" },
  { id: "sticky_yellow", label: "Sticky Note Kuning" },
  { id: "paper", label: "Kertas Novel Hangat" },
  { id: "ruled_paper", label: "Kertas Buku Bergaris" },
  { id: "kraft_paper", label: "Kertas Cokelat Kraft" },
  { id: "crumpled_paper", label: "Kertas Putih Kusut" },
  { id: "creative_bg", label: "Kanvas Foto Estetik" },
] as const;

export const CLASSIC_NARRATION_PALETTES: Record<
  ClassicNarrationSkinMeta["id"],
  { bg: string; text: string; accent: string; line: string }
> = {
  light: { bg: "#FFFDF7", text: "#1C1917", accent: "#EAB308", line: "#E7E5E4" },
  dark: { bg: "#18181B", text: "#F4F4F5", accent: "#FBBF24", line: "#27272A" },
  sticky_yellow: { bg: "#FEF08A", text: "#422006", accent: "#CA8A04", line: "#FDE047" },
  paper: { bg: "#FBF7F0", text: "#292524", accent: "#9A3412", line: "#E7DEC8" },
  ruled_paper: { bg: "#FFFFFF", text: "#1E293B", accent: "#EF4444", line: "#BFDBFE" },
  kraft_paper: { bg: "#D6B78D", text: "#2E1E0F", accent: "#78350F", line: "#C09A6B" },
  crumpled_paper: { bg: "#F8FAFC", text: "#1E293B", accent: "#475569", line: "#CBD5E1" },
  creative_bg: { bg: "#111827", text: "#F8FAFC", accent: "#38BDF8", line: "#334155" },
};

export const CLASSIC_CALL_SKINS = [
  { id: "ios_audio", label: "iOS Audio Call" },
  { id: "ios_video", label: "FaceTime Video" },
  { id: "group_facetime", label: "Group FaceTime (<=6)" },
  { id: "discord_call", label: "Discord Voice Channel" },
] as const;

export const CLASSIC_WALLPAPER_PRESETS: Record<string, string> = {
  midnight: "linear-gradient(160deg, #0F172A 0%, #312E81 52%, #020617 100%)",
  sunset: "linear-gradient(160deg, #4C1D95 0%, #BE185D 55%, #FB923C 100%)",
  lavender: "linear-gradient(160deg, #1E1B4B 0%, #4338CA 50%, #A855F7 100%)",
  noir: "linear-gradient(180deg, #18181B 0%, #09090B 100%)",
};

const NARRATION_ALIAS: Record<string, ClassicNarrationSkinMeta["id"]> = {
  light: "light",
  notes_light: "light",
  dark: "dark",
  notes_dark: "dark",
  sticky_yellow: "sticky_yellow",
  paper: "paper",
  novel_paper: "paper",
  ruled_paper: "ruled_paper",
  kraft_paper: "kraft_paper",
  crumpled_paper: "crumpled_paper",
  creative_bg: "creative_bg",
  photo_canvas: "creative_bg",
};

const CALL_ALIAS: Record<string, (typeof CLASSIC_CALL_SKINS)[number]["id"]> = {
  ios_audio: "ios_audio",
  ios_video: "ios_video",
  group_facetime: "group_facetime",
  group_call: "group_facetime",
  discord_call: "discord_call",
};

export function normalizeNarrationSkin(
  raw?: string | null
): ClassicNarrationSkinMeta["id"] {
  if (!raw || typeof raw !== "string") return "paper";
  if (isBannedClassicSkin(raw)) return "paper";
  const key = raw.trim().toLowerCase();
  return NARRATION_ALIAS[key] ?? "paper";
}

export function normalizeCallSkin(
  raw?: string | null
): (typeof CLASSIC_CALL_SKINS)[number]["id"] {
  if (!raw || typeof raw !== "string") return "ios_audio";
  if (isBannedClassicSkin(raw)) return "ios_audio";
  const key = raw.trim().toLowerCase();
  return CALL_ALIAS[key] ?? "ios_audio";
}

export type ClassicFontStyle = "sans" | "serif" | "mono";
export type ClassicFontSizeTier = "sm" | "md" | "lg" | "xl";

const FONT_SIZE_PX: Record<ClassicFontSizeTier, number> = {
  sm: 14,
  md: 17,
  lg: 20,
  xl: 24,
};

export function extractNarrationDoc(
  docJson: ClassicPanelDocJson | Record<string, any> | undefined
) {
  const d = docJson ?? {};
  const fontStyle: ClassicFontStyle =
    d.fontStyle === "serif" || d.fontStyle === "mono" ? d.fontStyle : "sans";
  const fontSizeTier: ClassicFontSizeTier =
    d.fontSize === "sm" || d.fontSize === "lg" || d.fontSize === "xl"
      ? d.fontSize
      : "md";
  const textAlign: "left" | "center" | "right" =
    d.textAlign === "left" || d.textAlign === "right" ? d.textAlign : "center";
  const rawParas = Array.isArray(d.paragraphs)
    ? d.paragraphs.map((p: unknown) => String(p ?? "")).join("\n\n")
    : String(d.paragraphs ?? d.text ?? d.body ?? "");
  const photosRaw = Array.isArray(d.photos) ? d.photos : [];
  const photos = photosRaw
    .map((u: unknown) => rewriteMediaForSameOriginCapture(typeof u === "string" ? u : ""))
    .filter(Boolean)
    .slice(0, CLASSIC_LIMITS.maxPhotosPerPanel);

  return {
    sceneHeader: String(d.sceneHeader ?? "").slice(0, 120),
    title: String(d.title ?? "").slice(0, 140),
    text: rawParas.slice(0, CLASSIC_LIMITS.maxTextLen),
    fontStyle,
    fontSizeTier,
    fontSizePx: FONT_SIZE_PX[fontSizeTier],
    textAlign,
    bold: Boolean(d.bold),
    italic: d.italic !== undefined ? Boolean(d.italic) : false,
    highlightColor: String(d.highlightColor ?? "none"),
    backgroundImage: rewriteMediaForSameOriginCapture(
      typeof d.backgroundImage === "string" ? d.backgroundImage : ""
    ),
    photos,
  };
}

export interface ClassicLockscreenNotif {
  id: string;
  app: "imessage" | "whatsapp" | "instagram" | "x" | "tiktok";
  senderId: string;
  text: string;
  time: string;
}

export function extractLockscreenDoc(
  docJson: ClassicPanelDocJson | Record<string, any> | undefined
) {
  const d = docJson ?? {};
  const rawNotifs = Array.isArray(d.notifications) ? d.notifications : [];
  const notifications: ClassicLockscreenNotif[] = rawNotifs
    .filter((n: unknown): n is Record<string, any> => Boolean(n && typeof n === "object"))
    .slice(0, CLASSIC_LIMITS.maxNotificationsPerPanel)
    .map((n, idx) => {
      const appRaw = String(n.app || "imessage").toLowerCase();
      const app: ClassicLockscreenNotif["app"] =
        appRaw === "whatsapp" ||
        appRaw === "instagram" ||
        appRaw === "x" ||
        appRaw === "tiktok"
          ? appRaw
          : "imessage";
      return {
        id: String(n.id || `n_${idx + 1}`),
        app,
        senderId: String(n.senderId || n.sender || d.contactId || "c_lead"),
        text: String(n.text || "").slice(0, CLASSIC_LIMITS.maxTextLen),
        time: String(n.time || "sekarang"),
      };
    });

  const mpRaw = (d.musicPlayer as Record<string, any> | undefined) ?? {};
  return {
    wallpaperPreset: String(d.wallpaperPreset || "midnight"),
    wallpaperUrl: rewriteMediaForSameOriginCapture(
      typeof d.wallpaperUrl === "string" ? d.wallpaperUrl : ""
    ),
    lockTime: String(d.lockTime || "09:41"),
    lockDate: String(d.lockDate || "Sabtu, 9 November"),
    showDynamicIsland: d.showDynamicIsland !== false,
    showLockIcon: d.showLockIcon !== false,
    musicPlayer: {
      enabled: Boolean(mpRaw.enabled),
      title: String(mpRaw.title || "Midnight Rain"),
      artist: String(mpRaw.artist || "Cast Soundtrack"),
      progress: Math.max(0.1, Math.min(1, Number(mpRaw.progress ?? 0.65))),
    },
    notifications,
  };
}

export function extractCallDoc(
  docJson: ClassicPanelDocJson | Record<string, any> | undefined
) {
  const d = docJson ?? {};
  const rawKeys = Array.isArray(d.participantKeys) ? d.participantKeys : [];
  const participantKeys = rawKeys
    .map((k: unknown) => String(k || "").trim())
    .filter(Boolean)
    .slice(0, 6);
  return {
    contactId: String(d.contactId || participantKeys[0] || "c_lead"),
    participantKeys,
    callStatus: String(d.callStatus || "Terhubung"),
    callDuration: String(d.callDuration || "04:12"),
    channelName: String(d.channelName || "#voice-lounge"),
    caption: String(d.caption || d.text || "").slice(0, CLASSIC_LIMITS.maxTextLen),
    micMuted: Boolean(d.micMuted),
    speakerOn: d.speakerOn !== false,
  };
}

export function createStarterNarrationPanel(
  skin: string = "paper",
  aspectRatio: ClassicAspectRatio = "4:5",
  watermarkText: string = CLASSIC_DEFAULT_WATERMARK
): ClassicPanelRecord {
  const safeSkin = normalizeNarrationSkin(skin);
  return {
    client_uid: makeClassicUid("nar"),
    sort_order: 1,
    mode: "narration",
    skin: safeSkin,
    theme: safeSkin === "dark" || safeSkin === "creative_bg" ? "dark" : "light",
    aspect_ratio: getClassicCanvasDimensions(aspectRatio).ratio,
    needs_rerender: true,
    doc_json: {
      statusBar: { ...STATUS_BAR_PRESETS.malam_2115 },
      watermarkText: clampWatermarkText(watermarkText),
      sceneHeader: "BAGIAN 01 · MALAM HUJAN",
      paragraphs:
        "Di stasiun yang mulai sepi, hanya bunyi rintik hujan yang menemani langkah mereka.",
      fontStyle: "serif",
      fontSize: "lg",
      textAlign: "center",
      highlightColor: "none",
    },
  };
}

export function createStarterLockscreenPanel(
  cast: ClassicCastMember[],
  aspectRatio: ClassicAspectRatio = "4:5",
  watermarkText: string = CLASSIC_DEFAULT_WATERMARK
): ClassicPanelRecord {
  const first = cast[0] || { char_key: "c_lead", display_name: "Jeno" };
  return {
    client_uid: makeClassicUid("lock"),
    sort_order: 1,
    mode: "lockscreen",
    skin: "ios_lockscreen",
    theme: "dark",
    aspect_ratio: getClassicCanvasDimensions(aspectRatio).ratio,
    needs_rerender: true,
    doc_json: {
      contactId: first.char_key,
      statusBar: { ...STATUS_BAR_PRESETS.malam_2115 },
      watermarkText: clampWatermarkText(watermarkText),
      wallpaperPreset: "midnight",
      lockTime: "23:59",
      lockDate: "Sabtu, 9 November",
      showDynamicIsland: true,
      musicPlayer: {
        enabled: true,
        title: "Hujan di Stasiun",
        artist: "Altverse OST",
        progress: 0.62,
      },
      notifications: [
        {
          id: makeClassicUid("notif"),
          app: "imessage",
          senderId: first.char_key,
          text: "Aku sudah di depan gerbang selatan ya.",
          time: "Baru saja",
        },
      ],
    },
  };
}

export function createStarterCallPanel(
  cast: ClassicCastMember[],
  skin: string = "ios_audio",
  aspectRatio: ClassicAspectRatio = "4:5",
  watermarkText: string = CLASSIC_DEFAULT_WATERMARK
): ClassicPanelRecord {
  const safeSkin = normalizeCallSkin(skin);
  const keys = cast.slice(0, 6).map((c) => c.char_key);
  return {
    client_uid: makeClassicUid("call"),
    sort_order: 1,
    mode: "call",
    skin: safeSkin,
    theme: "dark",
    aspect_ratio: getClassicCanvasDimensions(aspectRatio).ratio,
    needs_rerender: true,
    doc_json: {
      contactId: keys[0] || "c_lead",
      participantKeys: keys.length > 0 ? keys : ["c_lead"],
      statusBar: { ...STATUS_BAR_PRESETS.malam_2115 },
      watermarkText: clampWatermarkText(watermarkText),
      callStatus: "Terhubung",
      callDuration: "04:12",
      channelName: "#voice-lounge",
      caption: "",
      speakerOn: true,
    },
  };
}

export function upsertLockscreenNotification(
  docJson: ClassicPanelDocJson | Record<string, any>,
  notif: ClassicLockscreenNotif
): ClassicPanelDocJson {
  const existing = Array.isArray((docJson as Record<string, any>)?.notifications)
    ? ([...(docJson as Record<string, any>).notifications] as ClassicLockscreenNotif[])
    : [];
  const nextItem: ClassicLockscreenNotif = {
    ...notif,
    id: notif.id || makeClassicUid("notif"),
    text: String(notif.text || "").slice(0, CLASSIC_LIMITS.maxTextLen),
  };
  const idx = existing.findIndex((n) => n && n.id === nextItem.id);
  if (idx >= 0) {
    existing[idx] = nextItem;
  } else if (existing.length < CLASSIC_LIMITS.maxNotificationsPerPanel) {
    existing.push(nextItem);
  }
  return {
    ...cloneClassicDocJson(docJson as ClassicPanelDocJson),
    notifications: existing,
  };
}

export function reorderLockscreenNotification(
  docJson: ClassicPanelDocJson | Record<string, any>,
  fromIdx: number,
  toIdx: number
): ClassicPanelDocJson {
  const list = Array.isArray((docJson as Record<string, any>)?.notifications)
    ? [...(docJson as Record<string, any>).notifications]
    : [];
  if (
    fromIdx < 0 ||
    toIdx < 0 ||
    fromIdx >= list.length ||
    toIdx >= list.length ||
    fromIdx === toIdx
  ) {
    return cloneClassicDocJson(docJson as ClassicPanelDocJson);
  }
  const [item] = list.splice(fromIdx, 1);
  list.splice(toIdx, 0, item);
  return {
    ...cloneClassicDocJson(docJson as ClassicPanelDocJson),
    notifications: list,
  };
}

