export const CLASSIC_OUTLINE_MAX_ITEMS = 30;
export const CLASSIC_BACKUP_MAX_BYTES = 5 * 1024 * 1024;
export const SERIES_PEN_NAME_MAX_LENGTH = 120;

export interface ClassicOutlineItem {
  id: string;
  title: string;
  summary: string;
  target_skin: string;
  done: boolean;
}

export interface ClassicOutlineSkinOption {
  id: string;
  labelId: string;
  labelEn: string;
  isNarration?: boolean;
}

export const CLASSIC_OUTLINE_SKIN_OPTIONS: ClassicOutlineSkinOption[] = [
  { id: "whatsapp", labelId: "Chat: WhatsApp", labelEn: "Chat: WhatsApp" },
  { id: "ig_dm", labelId: "Chat: DM Instagram", labelEn: "Chat: Instagram DM" },
  { id: "paper", labelId: "Narasi: Kertas / Novel", labelEn: "Narration: Paper / Novel", isNarration: true },
  { id: "bumble_swipe", labelId: "Dating: Bumble Swipe", labelEn: "Dating: Bumble Swipe" },
  { id: "x_home", labelId: "Sosmed: Post X / Twitter", labelEn: "Social: X / Twitter Post" },
  { id: "google_search", labelId: "Pencarian: Google Search", labelEn: "Search: Google Search" },
  { id: "wa_status", labelId: "Status: WhatsApp Status", labelEn: "Status: WhatsApp Status" },
];

export interface MinimalCastLike {
  char_key?: string;
  display_name?: string;
  is_protagonist?: boolean;
}

export function normalizeOutlineItems(raw: unknown): ClassicOutlineItem[] {
  if (!Array.isArray(raw)) return [];
  const out: ClassicOutlineItem[] = [];
  const seenIds = new Set<string>();

  for (let i = 0; i < raw.length && out.length < CLASSIC_OUTLINE_MAX_ITEMS; i++) {
    const entry = raw[i];
    if (!entry || typeof entry !== "object") continue;
    const obj = entry as Record<string, unknown>;
    let id = typeof obj.id === "string" ? obj.id.trim().slice(0, 64) : "";
    if (!id || seenIds.has(id)) {
      id = `out_${out.length + 1}`;
      while (seenIds.has(id)) {
        id = `${id}_${i + 1}`;
      }
    }
    seenIds.add(id);

    const title = typeof obj.title === "string" ? obj.title.slice(0, 140) : "";
    const summary = typeof obj.summary === "string" ? obj.summary.slice(0, 600) : "";
    const targetSkin =
      typeof obj.target_skin === "string" && obj.target_skin.trim()
        ? obj.target_skin.trim().slice(0, 48)
        : "whatsapp";
    const done = Boolean(obj.done);

    out.push({
      id,
      title,
      summary,
      target_skin: targetSkin,
      done,
    });
  }

  return out;
}

export function computeOutlineProgress(items: ClassicOutlineItem[]): {
  done: number;
  total: number;
  percent: number;
} {
  const safe = Array.isArray(items) ? items : [];
  const total = safe.length;
  if (total === 0) return { done: 0, total: 0, percent: 0 };
  const done = safe.filter((item) => Boolean(item?.done)).length;
  const percent = Math.round((done / total) * 100);
  return { done, total, percent };
}

export function buildScriptSkeletonFromOutline(
  items: ClassicOutlineItem[],
  cast: MinimalCastLike[],
  locale: "id" | "en" = "id",
): string {
  const safeItems = normalizeOutlineItems(items).filter(
    (item) => item.title.trim().length > 0 || item.summary.trim().length > 0,
  );
  if (safeItems.length === 0) return "";

  const protag =
    cast.find((c) => c.is_protagonist && c.display_name?.trim()) ||
    cast.find((c) => c.display_name?.trim());
  const partner =
    cast.find(
      (c) =>
        c.display_name?.trim() &&
        c.char_key !== protag?.char_key &&
        c.display_name?.trim() !== protag?.display_name?.trim(),
    ) || null;

  const povName = protag?.display_name?.trim() || (locale === "id" ? "Aku" : "Me");
  const partnerName =
    partner?.display_name?.trim() || (locale === "id" ? "LawanBicara" : "Partner");

  const blocks = safeItems.map((item, idx) => {
    const title = item.title.trim() || (locale === "id" ? `Adegan ${idx + 1}` : `Scene ${idx + 1}`);
    const summary = item.summary.trim();
    const skin = item.target_skin || "whatsapp";
    const isNarration = skin === "paper" || skin === "narration";

    if (isNarration) {
      const lines = ["[narasi]"];
      if (summary) {
        lines.push(`${title}: ${summary}`);
      } else {
        lines.push(
          locale === "id"
            ? `${title}. Tulis narasi adegan ini di sini.`
            : `${title}. Write the narration for this scene here.`,
        );
      }
      return lines.join("\n");
    }

    const lines: string[] = [];
    if (summary) {
      lines.push("[narasi]");
      lines.push(`${title}: ${summary}`);
      lines.push("");
    }
    lines.push(`[chat:${skin}]`);
    lines.push(
      `${partnerName}: ${
        locale === "id"
          ? `(${title}) Tulis dialog pembuka di sini.`
          : `(${title}) Write the opening line here.`
      }`,
    );
    lines.push(
      `${povName}: ${
        locale === "id"
          ? "Tulis balasan tokoh POV di sini."
          : "Write the POV character reply here."
      }`,
    );
    return lines.join("\n");
  });

  return blocks.join("\n\n---\n\n");
}

export function validatePenName(raw: string): {
  valid: boolean;
  value: string;
  errorId?: string;
  errorEn?: string;
} {
  const trimmed = raw.trim();
  if (trimmed.length > SERIES_PEN_NAME_MAX_LENGTH) {
    return {
      valid: false,
      value: trimmed,
      errorId: `Nama pena maksimal ${SERIES_PEN_NAME_MAX_LENGTH} karakter.`,
      errorEn: `Pen name must be at most ${SERIES_PEN_NAME_MAX_LENGTH} characters.`,
    };
  }
  return { valid: true, value: trimmed };
}

export function filterSeriesByUniverseAndStatus<
  T extends { universe_id?: number | null; status?: string | null },
>(
  list: T[],
  universeFilter: number | "all" | "none",
  statusFilter: string,
): T[] {
  return list.filter((s) => {
    if (universeFilter === "none") {
      if (s.universe_id !== null && s.universe_id !== undefined && Number(s.universe_id) > 0) {
        return false;
      }
    } else if (typeof universeFilter === "number") {
      if (Number(s.universe_id || 0) !== universeFilter) return false;
    }

    const normalizedStatus = String(s.status || "draft").toLowerCase();
    const isPublished = normalizedStatus !== "draft";
    if (statusFilter === "all") return true;
    if (statusFilter === "published") return isPublished;
    if (statusFilter === "draft") return !isPublished;
    return normalizedStatus === statusFilter;
  });
}

export function mergeModernCharactersFromImport(
  existing: Record<string, any>[],
  incomingFromApi: Record<string, any>[],
): Record<string, any>[] {
  const safeExisting = Array.isArray(existing) ? existing : [];
  const safeIncoming = Array.isArray(incomingFromApi) ? incomingFromApi : [];

  const result: Record<string, any>[] = safeExisting.map((item) => ({ ...item }));
  const seenIds = new Set<string>(
    result
      .map((item) => String(item?.id || item?.char_key || "").trim().toLowerCase())
      .filter(Boolean),
  );
  let hasOwner = result.some((item) => item?.role === "owner");

  for (const raw of safeIncoming) {
    if (!raw || typeof raw !== "object") continue;
    const rawId = String(raw.id || raw.char_key || "").trim();
    const normId = rawId.toLowerCase();
    if (normId && seenIds.has(normId)) continue;

    const existingRole = typeof raw.role === "string" ? raw.role.trim().toLowerCase() : "";
    let resolvedRole = "person";
    if (existingRole === "owner" || existingRole === "companion" || existingRole === "person" || existingRole === "group") {
      resolvedRole = existingRole === "owner" && hasOwner ? "person" : existingRole;
    } else if (Boolean(raw.is_owner || raw.is_protagonist) && !hasOwner) {
      resolvedRole = "owner";
    }
    if (resolvedRole === "owner") hasOwner = true;

    const name = String(raw.name || raw.display_name || "Tokoh").trim() || "Tokoh";
    const id = rawId || `character_${result.length + 1}`;
    seenIds.add(id.toLowerCase());

    const avatar = String(raw.avatar || raw.avatar_url || raw.avatar_r2_key || "").trim();
    const handle = String(raw.handle || "").trim().replace(/^@/, "");
    const contactName = String(raw.contact_name || raw.full_name || "").trim();
    const bio = String(raw.bio || "").trim();

    const mapped: Record<string, any> = {
      ...raw,
      id,
      name,
      role: resolvedRole,
      ...(handle ? { handle } : {}),
      ...(avatar ? { avatar } : {}),
      ...(contactName ? { contact_name: contactName } : {}),
      ...(bio ? { bio } : {}),
    };
    result.push(mapped);
  }

  return result;
}

export interface ClassicBackupPreviewSummary {
  backupVersion: number;
  exportedAt: string;
  seriesTitle: string;
  episodeTitle: string;
  episodeNumber: number;
  aspectRatio: string;
  panelCount: number;
  characterCount: number;
}

export type ClassicBackupParseResult =
  | {
      ok: true;
      backup: Record<string, any>;
      summary: ClassicBackupPreviewSummary;
    }
  | {
      ok: false;
      errorCode: "too_large" | "invalid_json" | "unsupported_version" | "invalid_structure";
      messageId: string;
      messageEn: string;
    };

export function validateAndParseClassicBackupJson(
  rawText: string,
  byteSize?: number,
): ClassicBackupParseResult {
  const effectiveBytes =
    typeof byteSize === "number"
      ? byteSize
      : typeof TextEncoder !== "undefined"
        ? new TextEncoder().encode(rawText).length
        : rawText.length;

  if (effectiveBytes > CLASSIC_BACKUP_MAX_BYTES) {
    return {
      ok: false,
      errorCode: "too_large",
      messageId: "Ukuran file cadangan melebihi batas maksimal 5 MB.",
      messageEn: "Backup file exceeds the 5 MB maximum limit.",
    };
  }

  let parsed: any;
  try {
    parsed = JSON.parse(rawText);
  } catch {
    return {
      ok: false,
      errorCode: "invalid_json",
      messageId: "File bukan JSON yang valid. Pilih file .altverse.json hasil cadangan.",
      messageEn: "File is not valid JSON. Choose an exported .altverse.json backup file.",
    };
  }

  if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
    return {
      ok: false,
      errorCode: "invalid_structure",
      messageId: "Struktur file cadangan tidak dikenali.",
      messageEn: "Unrecognized backup file structure.",
    };
  }

  const backupObj =
    parsed.backup && typeof parsed.backup === "object" && !Array.isArray(parsed.backup)
      ? parsed.backup
      : parsed;

  const version = Number(backupObj.backup_version);
  if (version !== 1) {
    return {
      ok: false,
      errorCode: "unsupported_version",
      messageId: `Versi cadangan (${String(backupObj.backup_version ?? "kosong")}) tidak didukung. Hanya versi 1 yang dapat dipulihkan.`,
      messageEn: `Backup version (${String(backupObj.backup_version ?? "empty")}) is not supported. Only version 1 can be restored.`,
    };
  }

  if (!Array.isArray(backupObj.panels)) {
    return {
      ok: false,
      errorCode: "invalid_structure",
      messageId: "File cadangan tidak memiliki daftar slide (panels) yang valid.",
      messageEn: "Backup file does not contain a valid panels array.",
    };
  }

  const characters = Array.isArray(backupObj.characters) ? backupObj.characters : [];

  return {
    ok: true,
    backup: backupObj,
    summary: {
      backupVersion: version,
      exportedAt: typeof backupObj.exported_at === "string" ? backupObj.exported_at : "",
      seriesTitle: typeof backupObj.series_title === "string" ? backupObj.series_title : "",
      episodeTitle: typeof backupObj.episode_title === "string" ? backupObj.episode_title : "",
      episodeNumber: Number(backupObj.episode_number || 0),
      aspectRatio:
        typeof backupObj.classic_aspect_ratio === "string" && backupObj.classic_aspect_ratio
          ? backupObj.classic_aspect_ratio
          : "4:5",
      panelCount: backupObj.panels.length,
      characterCount: characters.length,
    },
  };
}
