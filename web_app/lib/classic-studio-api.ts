"use client";

import {
  apiDelete,
  apiGet,
  apiPatch,
  apiPost,
  apiPut,
  buildProxyUrl,
} from "./api-client";
import {
  ClassicRenderQueue,
  captureClassicSlideNode,
  clampWatermarkText,
  type ClassicAspectRatio,
} from "./classic-render-engine";
import {
  fromServerClassicCharacter,
  fromServerClassicPanel,
  type ClassicCastMember,
  type ClassicPanelRecord,
  type ClassicStatusBarConfig,
} from "./classic-studio-logic";

export interface ClassicStudioSessionData {
  episodeId: number;
  seriesId: number;
  aspectRatio: ClassicAspectRatio;
  watermarkText: string;
  defaultStatusBar?: ClassicStatusBarConfig;
  classicSettings?: Record<string, any>;
  characters: ClassicCastMember[];
  panels: ClassicPanelRecord[];
}

export async function fetchClassicStudioSession(
  episodeId: number,
  options?: { allowStaleFallback?: boolean },
): Promise<ClassicStudioSessionData | null> {
  const res = await apiGet<any>(`author/episodes/${episodeId}/classic-studio`, undefined, {
    forceRefresh: true,
    allowStaleFallback: options?.allowStaleFallback,
  });
  if (!res.success || !res.data) return null;

  const data = res.data;
  const settings =
    data.classic_settings && typeof data.classic_settings === "object"
      ? data.classic_settings
      : {};
  const ratio: ClassicAspectRatio =
    data.classic_aspect_ratio === "1:1" ||
    data.classic_aspect_ratio === "3:4" ||
    data.classic_aspect_ratio === "9:16"
      ? data.classic_aspect_ratio
      : "4:5";

  const chars = Array.isArray(data.characters)
    ? data.characters.map(fromServerClassicCharacter)
    : [];
  const panels = Array.isArray(data.panels)
    ? data.panels.map((p: any) => fromServerClassicPanel(p, ratio))
    : [];

  return {
    episodeId: Number(data.episode_id || episodeId),
    seriesId: Number(data.series_id || 0),
    aspectRatio: ratio,
    watermarkText: clampWatermarkText(settings.watermark_text),
    defaultStatusBar: settings.default_status_bar,
    classicSettings: settings,
    characters: chars,
    panels,
  };
}

function extractAvatarR2Key(raw?: string | null): string | null {
  if (!raw || !raw.trim()) return null;
  let val = raw.trim();
  if (val.startsWith("http://") || val.startsWith("https://")) {
    try {
      val = new URL(val).pathname;
    } catch {
      return null;
    }
  }
  val = val.replace(/^\/+/, "").replace(/^(?:api\/(?:v1\/)?images\/+|images\/+)/i, "");
  return val || null;
}

export async function upsertClassicCastCharacter(
  seriesId: number,
  char: ClassicCastMember,
  sortOrder = 0
) {
  return apiPost<{ character: any }>(
    `author/series/${seriesId}/classic-characters`,
    {
      char_key: char.char_key,
      display_name: char.display_name,
      handle: char.handle || "",
      avatar_r2_key: extractAvatarR2Key(char.avatar_url),
      avatar_color: char.avatar_color || "#6366F1",
      role_color: char.role_color || "#38BDF8",
      role_tag: char.role_tag || null,
      verified_tier: char.verified_tier || "none",
      is_protagonist: Boolean(char.is_protagonist),
      sort_order: sortOrder,
    }
  );
}

export async function updateClassicCastCharacter(
  seriesId: number,
  charKey: string,
  char: ClassicCastMember,
  sortOrder = 0
) {
  return apiPut<{ stale_panel_uids: string[] }>(
    `author/series/${seriesId}/classic-characters/${encodeURIComponent(charKey)}`,
    {
      char_key: char.char_key,
      display_name: char.display_name,
      handle: char.handle || "",
      avatar_r2_key: extractAvatarR2Key(char.avatar_url),
      avatar_color: char.avatar_color || "#6366F1",
      role_color: char.role_color || "#38BDF8",
      role_tag: char.role_tag || null,
      verified_tier: char.verified_tier || "none",
      is_protagonist: Boolean(char.is_protagonist),
      sort_order: sortOrder,
    }
  );
}

export async function deleteClassicCastCharacter(
  seriesId: number,
  charKey: string
) {
  return apiDelete<{ stale_panel_uids: string[] }>(
    `author/series/${seriesId}/classic-characters/${encodeURIComponent(charKey)}`
  );
}

export async function saveClassicEpisodeSettings(
  episodeId: number,
  aspectRatio: ClassicAspectRatio,
  settings: {
    watermark_text?: string;
    default_status_bar?: ClassicStatusBarConfig;
    default_skin?: string;
    theme?: "light" | "dark";
    [key: string]: any;
  }
) {
  return apiPut(`author/episodes/${episodeId}/classic-settings`, {
    classic_aspect_ratio: aspectRatio,
    classic_settings: {
      ...settings,
      watermark_text: clampWatermarkText(settings.watermark_text),
    },
  });
}

export async function saveClassicPanelToServer(
  episodeId: number,
  panel: ClassicPanelRecord
): Promise<ClassicPanelRecord | null> {
  const docWithMeta = {
    ...panel.doc_json,
    theme: panel.theme,
    aspectRatio: panel.aspect_ratio,
  };
  const body = {
    client_uid: panel.client_uid,
    mode: panel.mode,
    skin: panel.skin,
    source_kind: panel.source_kind || "studio",
    doc_json: docWithMeta,
  };

  if (panel.panel_uid) {
    const res = await apiPut<{ panel: any }>(
      `author/panels/${encodeURIComponent(panel.panel_uid)}`,
      body
    );
    if (res.success && res.data?.panel) {
      return fromServerClassicPanel(res.data.panel, panel.aspect_ratio);
    }
    return null;
  }

  const res = await apiPost<{ panel: any }>(
    `author/episodes/${episodeId}/panels`,
    body
  );
  if (res.success && res.data?.panel) {
    return fromServerClassicPanel(res.data.panel, panel.aspect_ratio);
  }
  return null;
}

export async function duplicateClassicPanelOnServer(panelUid: string) {
  const res = await apiPost<{ panel: any }>(
    `author/panels/${encodeURIComponent(panelUid)}/duplicate`,
    {}
  );
  return res.success && res.data?.panel
    ? fromServerClassicPanel(res.data.panel)
    : null;
}

export async function deleteClassicPanelOnServer(panelUid: string) {
  return apiDelete(`author/panels/${encodeURIComponent(panelUid)}`);
}

export async function reorderClassicPanelsOnServer(
  episodeId: number,
  panelUids: string[]
) {
  return apiPatch<{ panels: any[] }>(
    `author/episodes/${episodeId}/panels/reorder`,
    { panel_uids: panelUids }
  );
}

const sharedRenderQueue = new ClassicRenderQueue(2);

export async function uploadRenderedPanelSlide(
  panel: ClassicPanelRecord,
  node: HTMLElement
): Promise<ClassicPanelRecord | null> {
  if (!panel.panel_uid) return null;
  return sharedRenderQueue.run(async () => {
    const captured = await captureClassicSlideNode(node, panel.aspect_ratio);
    const ext =
      captured.mimeType === "image/webp"
        ? "webp"
        : captured.mimeType === "image/jpeg"
          ? "jpg"
          : "png";
    const form = new FormData();
    form.append("file", captured.blob, `${panel.panel_uid}.${ext}`);
    if (panel.doc_hash) {
      form.append("doc_hash", panel.doc_hash);
    }
    const res = await apiPost<{ panel: any }>(
      `author/panels/${encodeURIComponent(panel.panel_uid!)}/render-upload`,
      form
    );
    if (res.success && res.data?.panel) {
      return fromServerClassicPanel(res.data.panel, panel.aspect_ratio);
    }
    throw new Error(res.message || "Gagal mengunggah render slide.");
  });
}

export function getClassicEpisodeZipUrl(episodeId: number): string {
  return buildProxyUrl(`author/episodes/${episodeId}/export-zip`);
}


export async function loadClassicSeriesTemplates(seriesId:number) { return apiGet<any>("author/series/"+seriesId+"/classic-templates",undefined,{forceRefresh:true}); }
export async function saveClassicSeriesTemplates(seriesId:number,templates:unknown[]) { return apiPut<any>("author/series/"+seriesId+"/classic-templates",{templates}); }
