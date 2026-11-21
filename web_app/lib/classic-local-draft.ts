import {
  CLASSIC_DEFAULT_WATERMARK,
  clampWatermarkText,
  isBannedClassicSkin,
  type ClassicAspectRatio,
} from "./classic-render-engine.ts";

export const CLASSIC_LOCAL_DRAFT_STORAGE_KEY =
  "altverse_classic_playground_draft_v2";
export const CLASSIC_LOCAL_DRAFT_CHANGED = "altverse:classic-draft-changed";

function notifyDraftChanged(customStorage?: StorageLike) {
  if (!customStorage && typeof window !== "undefined") window.dispatchEvent(new Event(CLASSIC_LOCAL_DRAFT_CHANGED));
}

export interface StorageLike {
  getItem(key: string): string | null;
  setItem(key: string, value: string): void;
  removeItem(key: string): void;
}

export interface LocalClassicCharacter {
  char_key: string;
  display_name: string;
  handle?: string;
  avatar_url?: string;
  avatar_color?: string;
  verified_tier?: "none" | "blue" | "gold" | "grey";
}

export interface LocalClassicPanel {
  local_id: string;
  mode: string;
  skin: string;
  theme?: "light" | "dark";
  aspect_ratio?: ClassicAspectRatio;
  doc_json: Record<string, unknown>;
}

export interface LocalClassicDraft {
  version: number;
  title: string;
  aspectRatio: ClassicAspectRatio;
  watermarkText: string;
  characters: LocalClassicCharacter[];
  panels: LocalClassicPanel[];
  updatedAt: string;
  cloudTarget?: { accountId?: string; seriesId: number; episodeId: number; ready?: boolean; episodeNumber?: number };
}

export interface CloudSyncPlan {
  seriesPayload: {
    title: string;
    au_type: "classic";
    aspect_ratio: ClassicAspectRatio;
    watermark_text: string;
  };
  charactersPayloads: Array<{
    char_key: string;
    display_name: string;
    handle: string;
    avatar_url: string;
    avatar_color: string;
    verified_tier: "none" | "blue" | "gold" | "grey";
  }>;
  panelPayloads: Array<{
    client_uid: string;
    sort_order: number;
    mode: string;
    skin: string;
    theme: "light" | "dark";
    aspect_ratio: ClassicAspectRatio;
    doc_json: Record<string, unknown>;
  }>;
}

export function createEmptyLocalClassicDraft(
  title = "AU Classic Tanpa Judul"
): LocalClassicDraft {
  return {
    version: 2,
    title: title.trim() || "AU Classic Tanpa Judul",
    aspectRatio: "4:5",
    watermarkText: CLASSIC_DEFAULT_WATERMARK,
    characters: [],
    panels: [],
    updatedAt: new Date().toISOString(),
  };
}

function resolveStorage(custom?: StorageLike): StorageLike | null {
  if (custom) return custom;
  if (typeof window !== "undefined" && window.localStorage) {
    return window.localStorage;
  }
  return null;
}

export function saveLocalClassicDraft(
  draft: LocalClassicDraft,
  customStorage?: StorageLike
): boolean {
  const storage = resolveStorage(customStorage);
  if (!storage) return false;

  const sanitized: LocalClassicDraft = {
    version: 2,
    title: (draft.title || "AU Classic Tanpa Judul").slice(0, 120),
    aspectRatio:
      draft.aspectRatio === "1:1" ||
      draft.aspectRatio === "3:4" ||
      draft.aspectRatio === "9:16"
        ? draft.aspectRatio
        : "4:5",
    watermarkText: clampWatermarkText(draft.watermarkText),
    characters: Array.isArray(draft.characters)
      ? draft.characters.slice(0, 40)
      : [],
    panels: Array.isArray(draft.panels)
      ? draft.panels
          .filter((p) => p && !isBannedClassicSkin(p.skin))
          .slice(0, 100)
      : [],
    updatedAt: new Date().toISOString(),
    ...(draft.cloudTarget ? { cloudTarget: draft.cloudTarget } : {}),
  };

  try {
    storage.setItem(CLASSIC_LOCAL_DRAFT_STORAGE_KEY, JSON.stringify(sanitized));
    notifyDraftChanged(customStorage);
    return true;
  } catch {
    return false;
  }
}

export function loadLocalClassicDraft(
  customStorage?: StorageLike
): LocalClassicDraft | null {
  const storage = resolveStorage(customStorage);
  if (!storage) return null;

  try {
    const raw = storage.getItem(CLASSIC_LOCAL_DRAFT_STORAGE_KEY);
    if (!raw) return null;
    const parsed = JSON.parse(raw) as Partial<LocalClassicDraft>;
    if (!parsed || typeof parsed !== "object" || typeof parsed.title !== "string") {
      return null;
    }

    return {
      version: 2,
      title: parsed.title,
      aspectRatio:
        parsed.aspectRatio === "1:1" ||
        parsed.aspectRatio === "3:4" ||
        parsed.aspectRatio === "9:16"
          ? parsed.aspectRatio
          : "4:5",
      watermarkText: clampWatermarkText(parsed.watermarkText),
      characters: Array.isArray(parsed.characters) ? parsed.characters : [],
      panels: Array.isArray(parsed.panels)
        ? parsed.panels.filter((p) => p && !isBannedClassicSkin(p.skin))
        : [],
      ...(parsed.cloudTarget && Number.isFinite(parsed.cloudTarget.seriesId) && Number.isFinite(parsed.cloudTarget.episodeId) ? {cloudTarget:parsed.cloudTarget} : {}),
      updatedAt:
        typeof parsed.updatedAt === "string"
          ? parsed.updatedAt
          : new Date().toISOString(),
    };
  } catch {
    return null;
  }
}

export function clearLocalClassicDraft(customStorage?: StorageLike): void {
  const storage = resolveStorage(customStorage);
  storage?.removeItem(CLASSIC_LOCAL_DRAFT_STORAGE_KEY);
  notifyDraftChanged(customStorage);
}

export function playgroundTargetsEpisode(
  draft: LocalClassicDraft,
  accountId: string | number,
  seriesId: number,
  episodeId: number,
): boolean {
  const target = draft.cloudTarget;
  return target?.ready === true && target.accountId === String(accountId) &&
    target.seriesId === seriesId &&
    target.episodeId === episodeId &&
    seriesId > 0 && episodeId > 0;
}

/** Older playground drafts kept raw rows even when previewing a post or note. */
function playgroundPanelDoc(panel: LocalClassicPanel, title: string) {
  const doc = panel.doc_json;
  const lines = (Array.isArray(doc.messages) ? doc.messages : [])
    .filter((line) => line && typeof line.text === "string");
  if (panel.mode === "narration") {
    return { ...doc, title: doc.title ?? title, paragraphs: doc.paragraphs ?? lines.map((line) => line.text) };
  }
  if (panel.mode === "post") {
    return {
      ...doc,
      postText: doc.postText ?? lines[0]?.text ?? "",
      time: doc.time ?? lines[0]?.time ?? "21:15",
      replies: doc.replies ?? lines.slice(1).map((line, index) => ({
        id: "playground_reply_" + (index + 1),
        authorId: line.senderId || doc.contactId || "c_lead",
        authorName: line.sender,
        text: line.text,
        time: line.time,
      })),
    };
  }
  return doc;
}

export function buildCloudSyncPlan(draft: LocalClassicDraft): CloudSyncPlan {
  return {
    seriesPayload: {
      title: draft.title.trim() || "AU Classic Tanpa Judul",
      au_type: "classic",
      aspect_ratio: draft.aspectRatio,
      watermark_text: clampWatermarkText(draft.watermarkText),
    },
    charactersPayloads: draft.characters.map((ch) => ({
      char_key: ch.char_key,
      display_name: ch.display_name,
      handle: ch.handle ?? "",
      avatar_url: ch.avatar_url ?? "",
      avatar_color: ch.avatar_color ?? "#6366F1",
      verified_tier: ch.verified_tier ?? "none",
    })),
    panelPayloads: draft.panels
      .filter((p) => !isBannedClassicSkin(p.skin))
      .map((p, index) => ({
        client_uid: p.local_id,
        sort_order: index + 1,
        mode: p.mode,
        skin: p.skin,
        theme: p.theme ?? "light",
        aspect_ratio: p.aspect_ratio ?? draft.aspectRatio,
        doc_json: playgroundPanelDoc(p, draft.title),
      })),
  };
}
