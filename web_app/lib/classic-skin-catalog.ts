import { CLASSIC_CHAT_SKIN_IDS } from "./classic-studio-logic.ts";
import { CLASSIC_POST_SKINS } from "./classic-post-logic.ts";
import { CLASSIC_CALL_SKINS, CLASSIC_NARRATION_SKINS } from "./classic-fase3-logic.ts";
import { CLASSIC_IMAGE_SKINS } from "./classic-fase4-logic.ts";
import { CLASSIC_FASE6_SKINS } from "./classic-fase6-logic.ts";

type SkinOption = { id: string; label: string; mode: string };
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
};
export const classicSkinFallback: readonly SkinOption[] = [
  ...CLASSIC_CHAT_SKIN_IDS.map((id) => ({ id, label: chatLabels[id] ?? id, mode: "chat" })),
  ...CLASSIC_POST_SKINS.map((option) => ({ ...option, mode: "post" })),
  ...CLASSIC_NARRATION_SKINS.map((option) => ({ ...option, mode: "narration" })),
  ...CLASSIC_CALL_SKINS.map((option) => ({ ...option, mode: "call" })),
  { id: "ios_lockscreen", label: "iOS Lockscreen", mode: "lockscreen" },
  ...CLASSIC_IMAGE_SKINS.map((option) => ({
    ...option,
    mode: option.id === "cover_title" ? "cover" : "image",
  })),
  ...CLASSIC_FASE6_SKINS,
];

export function classicSkinOptions(mode: string, source: unknown = []) {
  const modes = mode === "image" ? ["image", "cover"] : [mode];
  const supplied = new Map<string, SkinOption>();
  if (Array.isArray(source)) {
    for (const option of source) {
      if (typeof option?.id === "string" && typeof option.label === "string" &&
          modes.includes(option.mode)) {
        supplied.set(option.id, option);
      }
    }
  }
  // Only advertise skins supported by this client. A newer API can ship before
  // its matching renderer, and a temporary API failure still leaves the editor usable.
  return classicSkinFallback
    .filter((option) => modes.includes(option.mode))
    .map((option) => ({ ...option, label: supplied.get(option.id)?.label || option.label }));
}
