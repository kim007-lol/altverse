import {
  CLASSIC_DEFAULT_WATERMARK,
  clampWatermarkText,
  getClassicCanvasDimensions,
  isBannedClassicSkin,
  rewriteMediaForSameOriginCapture,
  type ClassicAspectRatio,
} from "./classic-render-engine.ts";
import {
  makeClassicUid,
  resolvePanelParticipant,
  STATUS_BAR_PRESETS,
  type ClassicCastMember,
  type ClassicPanelDocJson,
  type ClassicPanelRecord,
} from "./classic-studio-logic.ts";

export type ClassicDatingSkinId = "bumble_swipe" | "bumble_match";
export type ClassicSwipeState = "none" | "left" | "right";

export interface ClassicDatingSkinMeta {
  id: ClassicDatingSkinId;
  mode: "dating";
  label: string;
  defaultAspectRatio: ClassicAspectRatio;
}

export const CLASSIC_DATING_SKINS: readonly ClassicDatingSkinMeta[] = [
  {
    id: "bumble_swipe",
    mode: "dating",
    label: "Bumble Kartu Swipe",
    defaultAspectRatio: "4:5",
  },
  {
    id: "bumble_match",
    mode: "dating",
    label: "Bumble It's a Match",
    defaultAspectRatio: "4:5",
  },
] as const;

export function normalizeDatingSkin(
  raw?: string | null,
): ClassicDatingSkinId {
  if (!raw || typeof raw !== "string" || isBannedClassicSkin(raw)) {
    return "bumble_swipe";
  }
  const key = raw.trim().toLowerCase();
  if (key === "bumble_match") return "bumble_match";
  return "bumble_swipe";
}

function sanitizeDatingText(raw: unknown, maxLen: number): string {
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

export function normalizeSwipeState(raw: unknown): ClassicSwipeState {
  const s = typeof raw === "string" ? raw.trim().toLowerCase() : "";
  if (s === "left" || s === "nope") return "left";
  if (s === "right" || s === "like") return "right";
  return "none";
}

export interface ClassicBumbleSwipeDoc {
  characterKey: string;
  name: string;
  age: string;
  verified: boolean;
  cardPhotoUrl: string;
  photoCount: number;
  activePhotoIndex: number;
  job: string;
  school: string;
  distance: string;
  bio: string;
  swipeState: ClassicSwipeState;
}

export function extractBumbleSwipeDoc(
  docJson: Record<string, any> | undefined,
): ClassicBumbleSwipeDoc {
  const d = docJson || {};
  const rawPhotoCount = Number(d.photoCount);
  const photoCount = Number.isFinite(rawPhotoCount)
    ? Math.max(1, Math.min(6, Math.round(rawPhotoCount)))
    : 4;
  const rawActiveIdx = Number(d.activePhotoIndex);
  const activePhotoIndex = Number.isFinite(rawActiveIdx)
    ? Math.max(1, Math.min(photoCount, Math.round(rawActiveIdx)))
    : 1;

  return {
    characterKey: sanitizeDatingText(d.characterKey, 64),
    name: sanitizeDatingText(d.name ?? "Kai", 48) || "Kai",
    age: sanitizeDatingText(d.age ?? "24", 6),
    verified: d.verified !== false,
    cardPhotoUrl: rewriteMediaForSameOriginCapture(
      typeof d.cardPhotoUrl === "string" ? d.cardPhotoUrl : "",
    ),
    photoCount,
    activePhotoIndex,
    job: sanitizeDatingText(d.job ?? "Product Designer di Jakarta", 80),
    school: sanitizeDatingText(d.school ?? "Universitas Indonesia", 80),
    distance: sanitizeDatingText(d.distance ?? "3 km darimu", 40),
    bio: sanitizeDatingText(
      d.bio ??
        "Cari teman ngopi sore yang gak keberatan dengerin playlist lama.",
      320,
    ),
    swipeState: normalizeSwipeState(d.swipeState),
  };
}

export interface ClassicBumbleMatchDoc {
  matchCharacterKey: string;
  secondCharacterKey: string;
  matchName: string;
  secondName: string;
  matchAvatarUrl: string;
  secondAvatarUrl: string;
  headline: string;
  subtitle: string;
  ctaText: string;
  expiryText: string;
}

export function extractBumbleMatchDoc(
  docJson: Record<string, any> | undefined,
): ClassicBumbleMatchDoc {
  const d = docJson || {};
  return {
    matchCharacterKey: sanitizeDatingText(d.matchCharacterKey, 64),
    secondCharacterKey: sanitizeDatingText(d.secondCharacterKey, 64),
    matchName: sanitizeDatingText(d.matchName ?? "Sena", 48) || "Sena",
    secondName: sanitizeDatingText(d.secondName ?? "Kai", 48) || "Kai",
    matchAvatarUrl: rewriteMediaForSameOriginCapture(
      typeof d.matchAvatarUrl === "string" ? d.matchAvatarUrl : "",
    ),
    secondAvatarUrl: rewriteMediaForSameOriginCapture(
      typeof d.secondAvatarUrl === "string" ? d.secondAvatarUrl : "",
    ),
    headline: sanitizeDatingText(d.headline ?? "It's a Match!", 60) || "It's a Match!",
    subtitle: sanitizeDatingText(
      d.subtitle ?? "Kalian berdua saling menyukai. Mulai obrolan sebelum 24 jam habis.",
      180,
    ),
    ctaText: sanitizeDatingText(d.ctaText ?? "Kirim Pesan", 40) || "Kirim Pesan",
    expiryText: sanitizeDatingText(d.expiryText ?? "24 jam tersisa", 40),
  };
}

export function createStarterDatingPanel(
  skin: string | undefined,
  cast: ClassicCastMember[],
  aspectRatio: ClassicAspectRatio = "4:5",
  watermarkText: string = CLASSIC_DEFAULT_WATERMARK,
  theme: "light" | "dark" = "light",
): ClassicPanelRecord {
  const safeSkin = normalizeDatingSkin(skin);
  const ratio = getClassicCanvasDimensions(aspectRatio).ratio;
  const first = cast[0];
  const second = cast[1] || cast[0];
  const p1 = first ? resolvePanelParticipant(cast, first.char_key) : undefined;
  const p2 = second ? resolvePanelParticipant(cast, second.char_key) : undefined;

  const baseDoc: ClassicPanelDocJson = {
    statusBar: { ...STATUS_BAR_PRESETS.malam_2115 },
    watermarkText: clampWatermarkText(watermarkText),
    showWatermark: true,
  };

  if (safeSkin === "bumble_match") {
    return {
      client_uid: makeClassicUid("dating"),
      sort_order: 1,
      mode: "dating",
      skin: "bumble_match",
      theme,
      aspect_ratio: ratio,
      needs_rerender: true,
      doc_json: {
        ...baseDoc,
        matchCharacterKey: first?.char_key || "",
        secondCharacterKey: second?.char_key || "",
        matchName: p1?.display_name || "Sena",
        secondName: p2?.display_name || "Kai",
        matchAvatarUrl: p1?.avatar_url || "",
        secondAvatarUrl: p2?.avatar_url || "",
        headline: "It's a Match!",
        subtitle: `Kamu dan ${p2?.display_name || "Kai"} saling tertarik. Jangan tunggu lama!`,
        ctaText: "Kirim Pesan",
        expiryText: "24 jam tersisa",
      },
    };
  }

  return {
    client_uid: makeClassicUid("dating"),
    sort_order: 1,
    mode: "dating",
    skin: "bumble_swipe",
    theme,
    aspect_ratio: ratio,
    needs_rerender: true,
    doc_json: {
      ...baseDoc,
      characterKey: first?.char_key || "",
      name: p1?.display_name || "Kai",
      age: "24",
      verified: true,
      cardPhotoUrl: p1?.avatar_url || "",
      photoCount: 4,
      activePhotoIndex: 1,
      job: "Arsitek di Jakarta Selatan",
      school: "Universitas Indonesia",
      distance: "3 km darimu",
      bio: "Suka kopi manual brew, hujan sore, dan ngobrol panjang sampai lupa waktu.",
      swipeState: "none",
    },
  };
}
