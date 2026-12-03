import {
  CLASSIC_LIMITS,
  clampWatermarkText,
  getClassicCanvasDimensions,
  type ClassicAspectRatio,
} from "./classic-render-engine.ts";
import {
  advanceClassicClock,
  cloneClassicDocJson,
  makeClassicUid,
  resolveContactAliasesForViewer,
  STATUS_BAR_PRESETS,
  type ClassicCastMember,
  type ClassicChatHeaderStyle,
  type ClassicChatMessage,
  type ClassicChatWallpaperPreset,
  type ClassicPanelDocJson,
  type ClassicPanelRecord,
} from "./classic-studio-logic.ts";

export type ClassicAutoSplitCarryOver = "repeat_last" | "divider" | "none";

export interface ChatBubbleColorPreset {
  id: string;
  label: string;
  hex: string;
  swatchBg: string;
}

export const CHAT_BUBBLE_COLOR_PRESETS: readonly ChatBubbleColorPreset[] = [
  { id: "hijau", label: "Hijau", hex: "#D9FDD3", swatchBg: "#BBF7D0" },
  { id: "abu", label: "Abu", hex: "#E5E7EB", swatchBg: "#D1D5DB" },
  { id: "putih", label: "Putih", hex: "#FFFFFF", swatchBg: "#F9FAFB" },
  { id: "biru", label: "Biru", hex: "#007AFF", swatchBg: "#BFDBFE" },
  { id: "langit", label: "Langit", hex: "#38BDF8", swatchBg: "#BAE6FD" },
  { id: "navy", label: "Navy", hex: "#1E3A8A", swatchBg: "#C7D2FE" },
  { id: "ungu", label: "Ungu", hex: "#7C3AED", swatchBg: "#DDD6FE" },
  { id: "lavender", label: "Lavender", hex: "#C4B5FD", swatchBg: "#EDE9FE" },
  { id: "pink", label: "Pink", hex: "#F472B6", swatchBg: "#FBCFE8" },
  { id: "magenta", label: "Magenta", hex: "#DB2777", swatchBg: "#F9A8D4" },
  { id: "merah", label: "Merah", hex: "#EF4444", swatchBg: "#FECACA" },
  { id: "oranye", label: "Oranye", hex: "#F97316", swatchBg: "#FED7AA" },
  { id: "senja", label: "Senja", hex: "#FB923C", swatchBg: "#FFEDD5" },
  { id: "kuning", label: "Kuning", hex: "#FDE047", swatchBg: "#FEF08A" },
  { id: "mint", label: "Mint", hex: "#A7F3D0", swatchBg: "#D1FAE5" },
  { id: "tosca", label: "Tosca", hex: "#2DD4BF", swatchBg: "#CCFBF1" },
  { id: "coklat", label: "Coklat", hex: "#D6B78D", swatchBg: "#E7D5BE" },
  { id: "hitam", label: "Hitam", hex: "#18181B", swatchBg: "#27272A" },
] as const;

export const CHAT_WALLPAPER_OPTIONS: readonly {
  id: ClassicChatWallpaperPreset;
  label: string;
}[] = [
  { id: "default_wa", label: "Default WA" },
  { id: "solid", label: "Polos" },
  { id: "gradient", label: "Gradasi" },
  { id: "sunset", label: "Senja" },
  { id: "custom", label: "Foto sendiri" },
] as const;

export interface ClassicQuickSlideCard {
  id: string;
  label: string;
  mode: string;
  skin: string;
  tone: string;
  iconBg: string;
  iconColor: string;
  defaultHeaderStyle?: ClassicChatHeaderStyle;
  defaultWallpaperPreset?: ClassicChatWallpaperPreset;
  supportsMultiImage?: boolean;
}

export const CLASSIC_QUICK_SLIDE_CARDS: readonly ClassicQuickSlideCard[] = [
  {
    id: "narasi",
    label: "Narasi",
    mode: "narration",
    skin: "paper",
    tone: "Teks novel & halaman",
    iconBg: "#FFEDD5",
    iconColor: "#C2410C",
  },
  {
    id: "whatsapp",
    label: "WhatsApp",
    mode: "chat",
    skin: "whatsapp",
    tone: "Chat WA iOS",
    iconBg: "#DCFCE7",
    iconColor: "#15803D",
    defaultHeaderStyle: "glass",
    defaultWallpaperPreset: "default_wa",
  },
  {
    id: "imessage",
    label: "iMessage",
    mode: "chat",
    skin: "imessage_glass",
    tone: "Chat iMessage kaca",
    iconBg: "#DBEAFE",
    iconColor: "#1D4ED8",
    defaultHeaderStyle: "glass",
  },
  {
    id: "ig_dm",
    label: "DM Instagram",
    mode: "chat",
    skin: "ig_dm",
    tone: "Pesan langsung IG",
    iconBg: "#E0E7FF",
    iconColor: "#4338CA",
    defaultHeaderStyle: "classic",
  },
  {
    id: "post_ig",
    label: "Post IG",
    mode: "post",
    skin: "instagram",
    tone: "Feed foto IG",
    iconBg: "#FFEDD5",
    iconColor: "#B45309",
  },
  {
    id: "ig_story",
    label: "IG Story",
    mode: "story",
    skin: "ig_story",
    tone: "Story 9:16 + musik",
    iconBg: "#FCE7F3",
    iconColor: "#BE185D",
  },
  {
    id: "profil_ig",
    label: "Profil IG",
    mode: "profile",
    skin: "ig_profile",
    tone: "Bio & grid IG",
    iconBg: "#F3E8FF",
    iconColor: "#7E22CE",
  },
  {
    id: "notif_ig",
    label: "Notif IG",
    mode: "inbox",
    skin: "ig_inbox",
    tone: "Daftar notif & DM IG",
    iconBg: "#E0F2FE",
    iconColor: "#0369A1",
  },
  {
    id: "post_x",
    label: "Post X",
    mode: "post",
    skin: "twitter",
    tone: "Tweet & thread X",
    iconBg: "#FEF3C7",
    iconColor: "#B45309",
  },
  {
    id: "layar_notif",
    label: "Layar Notif",
    mode: "lockscreen",
    skin: "ios_lockscreen",
    tone: "Notifikasi lockscreen",
    iconBg: "#FFE4E6",
    iconColor: "#BE123C",
  },
  {
    id: "telepon",
    label: "Telepon",
    mode: "call",
    skin: "ios_audio",
    tone: "Panggilan masuk/aktif",
    iconBg: "#EDE9FE",
    iconColor: "#6D28D9",
  },
  {
    id: "gambar_sendiri",
    label: "Gambar sendiri",
    mode: "image",
    skin: "upload_image",
    tone: "Pilih 1 atau banyak foto",
    iconBg: "#E0F2FE",
    iconColor: "#1D4ED8",
    supportsMultiImage: true,
  },
] as const;

export function sanitizeHexColor(raw?: string | null): string | null {
  if (!raw || typeof raw !== "string") return null;
  const trimmed = raw.trim();
  const preset = CHAT_BUBBLE_COLOR_PRESETS.find(
    (p) => p.id === trimmed.toLowerCase(),
  );
  if (preset) return preset.hex;
  if (/^#[0-9a-fA-F]{6}$/.test(trimmed)) return trimmed.toUpperCase();
  if (/^#[0-9a-fA-F]{3}$/.test(trimmed)) {
    const [, r, g, b] = trimmed;
    return `#${r}${r}${g}${g}${b}${b}`.toUpperCase();
  }
  return null;
}

export function getReadableTextOnHex(hex: string): "#111827" | "#FFFFFF" {
  const safe = sanitizeHexColor(hex) ?? "#007AFF";
  const r = parseInt(safe.slice(1, 3), 16) / 255;
  const g = parseInt(safe.slice(3, 5), 16) / 255;
  const b = parseInt(safe.slice(5, 7), 16) / 255;
  const toLin = (c: number) =>
    c <= 0.03928 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
  const lum = 0.2126 * toLin(r) + 0.7152 * toLin(g) + 0.0722 * toLin(b);
  return lum > 0.42 ? "#111827" : "#FFFFFF";
}

function estimateMessageHeightPx(msg: ClassicChatMessage, isGroup?: boolean): number {
  if (msg.kind === "separator") return 34;
  if (msg.kind === "call_pill") return 42;
  if (msg.kind === "typing") return 42;
  if (msg.kind === "voice") return 56;
  const text = (msg.text || "").trim();
  const explicitLines = text ? text.split(/\r?\n/) : [""];
  const wrappedLines = explicitLines.reduce(
    (sum, line) => sum + Math.max(1, Math.ceil(line.length / 29)),
    0,
  );
  let h = 26 + wrappedLines * 21;
  if (msg.replyToText) h += 38;
  if (Array.isArray(msg.photos) && msg.photos.length > 0) {
    h += msg.photos.length > 2 ? 220 : 138;
  }
  if (msg.reaction) h += 16;
  if (isGroup && !msg.isMe) h += 16;
  return h + 8;
}

function availableChatBodyHeightPx(aspectRatio?: ClassicAspectRatio): number {
  const dims = getClassicCanvasDimensions(aspectRatio);
  // Reserve status bar + app header + input composer + safe watermark footer.
  return Math.max(280, dims.logicalHeight - 230);
}

export interface AutoSplitChatOptions {
  aspectRatio?: ClassicAspectRatio;
  isGroup?: boolean;
  carryOverMode?: ClassicAutoSplitCarryOver;
  maxMessagesPerSlide?: number;
}

export function autoSplitChatMessages(
  messages: ClassicChatMessage[],
  options: AutoSplitChatOptions = {},
): ClassicChatMessage[][] {
  if (!Array.isArray(messages) || messages.length === 0) return [[]];
  const budget = availableChatBodyHeightPx(options.aspectRatio);
  const carryOver: ClassicAutoSplitCarryOver =
    options.carryOverMode ?? "repeat_last";
  const maxMsgs = Math.max(
    4,
    Math.min(
      CLASSIC_LIMITS.maxMessagesPerPanel,
      options.maxMessagesPerSlide ?? 18,
    ),
  );

  const chunks: ClassicChatMessage[][] = [];
  let cursor = 0;

  while (cursor < messages.length) {
    const slideMsgs: ClassicChatMessage[] = [];
    let usedHeight = 0;

    if (chunks.length > 0) {
      const prevChunk = chunks[chunks.length - 1];
      if (carryOver === "repeat_last") {
        const carryCandidates = prevChunk.filter(
          (m) => m.kind !== "separator" && m.kind !== "call_pill",
        );
        const picked: ClassicChatMessage[] = [];
        for (let ci = carryCandidates.length - 1; ci >= 0 && picked.length < 2; ci -= 1) {
          const cloned: ClassicChatMessage = {
            ...carryCandidates[ci],
            id: makeClassicUid("ctx"),
          };
          const h = estimateMessageHeightPx(cloned, options.isGroup);
          if (picked.length === 0 || usedHeight + h < budget * 0.45) {
            picked.unshift(cloned);
            usedHeight += h;
          }
        }
        slideMsgs.push(...picked);
      } else if (carryOver === "divider") {
        const div: ClassicChatMessage = {
          id: makeClassicUid("cont"),
          kind: "separator",
          senderId: "system",
          sender: "Sistem",
          text: "Lanjutan percakapan",
          isMe: false,
        };
        slideMsgs.push(div);
        usedHeight += estimateMessageHeightPx(div, options.isGroup);
      }
    }

    let addedFromCursor = 0;
    while (cursor < messages.length) {
      const nextMsg = messages[cursor];
      const msgH = estimateMessageHeightPx(nextMsg, options.isGroup);
      const fitsHeight = usedHeight + msgH <= budget;
      const fitsCount = slideMsgs.length < maxMsgs;
      if (addedFromCursor > 0 && (!fitsHeight || !fitsCount)) {
        break;
      }
      slideMsgs.push(nextMsg);
      usedHeight += msgH;
      cursor += 1;
      addedFromCursor += 1;
    }

    chunks.push(slideMsgs);
  }

  return chunks;
}

export function autoSplitChatPanel(
  panel: ClassicPanelRecord,
  options: { carryOverMode?: ClassicAutoSplitCarryOver } = {},
): ClassicPanelRecord[] {
  const msgs = Array.isArray(panel.doc_json?.messages)
    ? panel.doc_json.messages
    : [];
  const chunks = autoSplitChatMessages(msgs, {
    aspectRatio: panel.aspect_ratio,
    isGroup: Boolean(panel.doc_json?.isGroup),
    carryOverMode: options.carryOverMode ?? "repeat_last",
  });
  if (chunks.length <= 1) return [panel];

  return chunks.map((chunk, idx) => {
    const clonedDoc = cloneClassicDocJson(panel.doc_json);
    const baseTime = clonedDoc.statusBar?.time || "21:15";
    return {
      ...(idx === 0 ? panel : {}),
      id: idx === 0 ? panel.id : undefined,
      panel_uid: idx === 0 ? panel.panel_uid : undefined,
      client_uid: idx === 0 ? panel.client_uid : makeClassicUid(`as_${idx}`),
      sort_order: panel.sort_order + idx,
      mode: panel.mode || "chat",
      skin: panel.skin,
      theme: panel.theme,
      aspect_ratio: panel.aspect_ratio,
      needs_rerender: true,
      doc_json: {
        ...clonedDoc,
        statusBar: {
          ...(clonedDoc.statusBar || STATUS_BAR_PRESETS.malam_2115),
          time: idx === 0 ? baseTime : advanceClassicClock(baseTime, idx),
        },
        messages: chunk,
      },
    };
  });
}

export interface AutoSplitNarrationResult {
  pages: string[];
  cursorPageIndex: number;
  cursorOffsetInPage: number;
}

function narrationCharBudget(aspectRatio?: ClassicAspectRatio): number {
  const ratio = getClassicCanvasDimensions(aspectRatio).ratio;
  if (ratio === "9:16") return 760;
  if (ratio === "3:4") return 560;
  if (ratio === "1:1") return 420;
  return 580; // 4:5 default
}

export function autoSplitNarrationText(
  rawText: string,
  options?: {
    aspectRatio?: ClassicAspectRatio;
    maxCharsPerSlide?: number;
    cursorOffset?: number;
  },
): AutoSplitNarrationResult {
  const text = rawText ?? "";
  const budget = Math.max(
    180,
    options?.maxCharsPerSlide ?? narrationCharBudget(options?.aspectRatio),
  );
  const clampedCursor = Math.max(
    0,
    Math.min(text.length, options?.cursorOffset ?? text.length),
  );

  if (text.length <= budget) {
    return {
      pages: [text],
      cursorPageIndex: 0,
      cursorOffsetInPage: clampedCursor,
    };
  }

  const pages: string[] = [];
  const starts: number[] = [];
  let start = 0;

  while (start < text.length) {
    if (text.length - start <= budget) {
      starts.push(start);
      pages.push(text.slice(start).trimEnd());
      break;
    }

    const windowEnd = start + budget;
    const slice = text.slice(start, windowEnd);
    const minBreak = Math.floor(budget * 0.45);

    let splitRel = -1;
    // 1. Prefer paragraph break
    const paraBreak = slice.lastIndexOf("\n\n");
    if (paraBreak >= minBreak) {
      splitRel = paraBreak + 2;
    }
    // 2. Single newline
    if (splitRel < 0) {
      const nlBreak = slice.lastIndexOf("\n");
      if (nlBreak >= minBreak) splitRel = nlBreak + 1;
    }
    // 3. Sentence punctuation + space
    if (splitRel < 0) {
      const sentMatch = slice.match(/^([\s\S]*[.!?]["')\]]?\s+)/);
      if (sentMatch && sentMatch[1].length >= minBreak) {
        splitRel = sentMatch[1].length;
      }
    }
    // 4. Word space
    if (splitRel < 0) {
      const wsBreak = slice.lastIndexOf(" ");
      if (wsBreak >= minBreak) splitRel = wsBreak + 1;
    }
    // 5. Hard fallback
    if (splitRel <= 0) {
      splitRel = budget;
    }

    starts.push(start);
    pages.push(text.slice(start, start + splitRel).trimEnd());
    start += splitRel;
    while (start < text.length && text[start] === " ") {
      start += 1;
    }
  }

  let cursorPageIndex = pages.length - 1;
  let cursorOffsetInPage = pages[cursorPageIndex]?.length ?? 0;
  for (let i = 0; i < starts.length; i += 1) {
    const pageStart = starts[i];
    const nextStart = i + 1 < starts.length ? starts[i + 1] : text.length + 1;
    if (clampedCursor >= pageStart && clampedCursor < nextStart) {
      cursorPageIndex = i;
      cursorOffsetInPage = Math.min(
        pages[i].length,
        Math.max(0, clampedCursor - pageStart),
      );
      break;
    }
  }

  return { pages, cursorPageIndex, cursorOffsetInPage };
}

const QUICK_ME_ALIASES = new Set(["aku", "kamu", "me", "gw", "gue", "saya"]);

export function parseQuickScriptToPanels(
  rawScript: string,
  options: {
    cast: ClassicCastMember[];
    aspectRatio?: ClassicAspectRatio;
    chatSkin?: string;
    narrationSkin?: string;
    carryOverMode?: ClassicAutoSplitCarryOver;
    watermarkText?: string;
    showWatermark?: boolean;
    defaultTheme?: "light" | "dark";
    headerStyle?: ClassicChatHeaderStyle;
    wallpaperPreset?: ClassicChatWallpaperPreset;
    meBubbleColor?: string;
    startPageNumber?: number;
  },
): ClassicPanelRecord[] {
  const safe = (rawScript || "").slice(0, CLASSIC_LIMITS.maxOutlineLen * 2);
  const rawLines = safe.split(/\r?\n/);
  const cast = options.cast ?? [];
  const povChar = cast.find((c) => c.is_protagonist);
  const resolvedTheme: "light" | "dark" =
    povChar?.default_theme === "dark"
      ? "dark"
      : povChar?.default_theme === "light"
        ? "light"
        : options.defaultTheme === "dark"
          ? "dark"
          : "light";
  const aliasOverrides = povChar
    ? resolveContactAliasesForViewer(cast, povChar.char_key)
    : {};
  const ratio = getClassicCanvasDimensions(options.aspectRatio).ratio;
  const chatSkin = options.chatSkin || "whatsapp";
  const narrationSkin = options.narrationSkin || "paper";
  const carryOver = options.carryOverMode ?? "repeat_last";

  type ScriptBlock =
    | { kind: "narration"; lines: string[] }
    | { kind: "chat"; messages: ClassicChatMessage[] };

  const blocks: ScriptBlock[] = [];
  let modeHint: "auto" | "narration" | "chat" = "auto";
  let msgTime = "21:15";

  const pushNarrationLine = (line: string) => {
    const last = blocks[blocks.length - 1];
    if (last && last.kind === "narration") {
      last.lines.push(line);
    } else {
      blocks.push({ kind: "narration", lines: [line] });
    }
  };

  const pushChatMessage = (msg: ClassicChatMessage) => {
    const last = blocks[blocks.length - 1];
    if (last && last.kind === "chat") {
      last.messages.push(msg);
    } else {
      blocks.push({ kind: "chat", messages: [msg] });
    }
  };

  for (let i = 0; i < rawLines.length; i += 1) {
    const trimmed = rawLines[i].trim();
    if (!trimmed) {
      const last = blocks[blocks.length - 1];
      if (last && last.kind === "narration") {
        last.lines.push("");
      }
      continue;
    }
    if (/^-{3,}$/.test(trimmed)) {
      blocks.push({ kind: "narration", lines: [] });
      blocks.pop();
      modeHint = "auto";
      // Force break between adjacent same-type blocks by inserting sentinel
      blocks.push({ kind: "chat", messages: [] });
      continue;
    }
    if (/^\[narasi\]$/i.test(trimmed)) {
      modeHint = "narration";
      continue;
    }
    if (/^\[chat(?::[^\]]+)?\]$/i.test(trimmed)) {
      modeHint = "chat";
      continue;
    }

    const dialogueMatch =
      modeHint !== "narration"
        ? trimmed.match(/^([A-Za-z0-9_.\s]{1,32}):\s*(.+)$/)
        : null;

    if (dialogueMatch) {
      const speakerRaw = dialogueMatch[1].trim();
      const body = dialogueMatch[2].trim().slice(0, CLASSIC_LIMITS.maxTextLen);
      const speakerLower = speakerRaw.toLowerCase();
      const matchedChar = cast.find(
        (c) =>
          c.display_name.toLowerCase() === speakerLower ||
          (c.full_name || "").toLowerCase() === speakerLower ||
          (c.handle || "").toLowerCase() === speakerLower ||
          c.char_key.toLowerCase() === speakerLower,
      );
      const isMe =
        QUICK_ME_ALIASES.has(speakerLower) ||
        Boolean(matchedChar && matchedChar.is_protagonist);

      if (i > 0 && i % 4 === 0) {
        msgTime = advanceClassicClock(msgTime, 1);
      }

      pushChatMessage({
        id: makeClassicUid(`qs_${i}`),
        kind: "text",
        senderId: isMe
          ? povChar?.char_key || "me"
          : matchedChar?.char_key ||
            `ext_${speakerLower.replace(/[^a-z0-9_]/g, "_")}`,
        sender: isMe
          ? povChar?.display_name || speakerRaw
          : matchedChar?.display_name || speakerRaw,
        text: body,
        time: msgTime,
        isMe,
        status: isMe ? "read" : undefined,
      });
    } else {
      pushNarrationLine(trimmed);
    }
  }

  const out: ClassicPanelRecord[] = [];
  let pageNumber = options.startPageNumber ?? 1;

  for (const block of blocks) {
    if (block.kind === "narration") {
      const joined = block.lines.join("\n").trim();
      if (!joined) continue;
      const split = autoSplitNarrationText(joined, { aspectRatio: ratio });
      for (const pageText of split.pages) {
        if (!pageText.trim()) continue;
        out.push({
          client_uid: makeClassicUid(`qnar_${out.length + 1}`),
          sort_order: out.length + 1,
          mode: "narration",
          skin: narrationSkin,
          theme: resolvedTheme,
          aspect_ratio: ratio,
          needs_rerender: true,
          doc_json: {
            paragraphs: pageText,
            sceneHeader: pageNumber > 1 ? `HALAMAN ${pageNumber}` : "",
            pageNumber: String(pageNumber),
            fontStyle: "serif",
            textAlign: "left",
            statusBar: { ...STATUS_BAR_PRESETS.malam_2115 },
            watermarkText: clampWatermarkText(options.watermarkText),
            showWatermark: options.showWatermark,
          },
        });
        pageNumber += 1;
      }
    } else if (block.kind === "chat" && block.messages.length > 0) {
      const nonMeKeys = Array.from(
        new Set(
          block.messages
            .filter((m) => !m.isMe && m.senderId)
            .map((m) => m.senderId as string),
        ),
      );
      const isGroup = nonMeKeys.length > 1;
      const primaryContact =
        nonMeKeys[0] ||
        cast.find((c) => !c.is_protagonist)?.char_key ||
        cast[0]?.char_key ||
        "c_lead";
      const chunks = autoSplitChatMessages(block.messages, {
        aspectRatio: ratio,
        isGroup,
        carryOverMode: carryOver,
      });
      chunks.forEach((chunk, idx) => {
        out.push({
          client_uid: makeClassicUid(`qchat_${out.length + 1}`),
          sort_order: out.length + 1,
          mode: "chat",
          skin: chatSkin,
          theme: resolvedTheme,
          aspect_ratio: ratio,
          needs_rerender: true,
          doc_json: {
            contactId: primaryContact,
            isGroup,
            groupName: isGroup ? "Grup Chat" : undefined,
            participantKeys: nonMeKeys,
            participantNameOverrides: aliasOverrides,
            headerStyle:
              options.headerStyle ??
              (chatSkin === "whatsapp" || chatSkin === "imessage_glass"
                ? "glass"
                : "classic"),
            wallpaperPreset:
              options.wallpaperPreset ??
              (chatSkin === "whatsapp" ? "default_wa" : undefined),
            meBubbleColor: options.meBubbleColor,
            statusBar: {
              ...STATUS_BAR_PRESETS.malam_2115,
              time: advanceClassicClock("21:15", idx),
            },
            watermarkText: clampWatermarkText(options.watermarkText),
            showWatermark: options.showWatermark,
            messages: chunk,
          },
        });
      });
    }
  }

  return out;
}

export function chunkSlidesForX<T>(items: T[], perPost = 4): T[][] {
  const step = Math.max(1, Math.min(4, Math.floor(perPost)));
  const groups: T[][] = [];
  for (let i = 0; i < items.length; i += step) {
    groups.push(items.slice(i, i + step));
  }
  return groups;
}

export interface PdfJpegPage {
  bytes: Uint8Array;
  width: number;
  height: number;
}

/**
 * Minimal zero-dependency PDF 1.4 builder that embeds JPEG images at exact
 * slide aspect ratios (1 page per slide, scaled to 540pt width).
 */
export function buildPdfBytesFromJpegs(pages: PdfJpegPage[]): Uint8Array {
  const encoder = new TextEncoder();
  const chunks: Uint8Array[] = [];
  const offsets: number[] = [];
  let cursor = 0;

  const pushStr = (s: string) => {
    const b = encoder.encode(s);
    chunks.push(b);
    cursor += b.length;
  };
  const pushBytes = (b: Uint8Array) => {
    chunks.push(b);
    cursor += b.length;
  };

  pushStr("%PDF-1.4\n%\xFF\xFF\xFF\xFF\n");

  const safePages = pages.length > 0 ? pages : [];
  const pageObjIds: number[] = [];

  // Obj 1 = Catalog, Obj 2 = Pages, then for each page:
  //   imgObj = 3 + i*3
  //   contentObj = 4 + i*3
  //   pageObj = 5 + i*3
  const totalObjs = 2 + safePages.length * 3;
  for (let i = 0; i < safePages.length; i += 1) {
    pageObjIds.push(5 + i * 3);
  }

  // Object 1: Catalog
  offsets.push(cursor);
  pushStr("1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n");

  // Object 2: Pages
  offsets.push(cursor);
  pushStr(
    `2 0 obj\n<< /Type /Pages /Kids [${pageObjIds.map((id) => `${id} 0 R`).join(" ")}] /Count ${safePages.length} >>\nendobj\n`,
  );

  for (let i = 0; i < safePages.length; i += 1) {
    const page = safePages[i];
    const imgId = 3 + i * 3;
    const contentId = 4 + i * 3;
    const pageId = 5 + i * 3;
    const wPx = Math.max(1, Math.round(page.width));
    const hPx = Math.max(1, Math.round(page.height));
    const pageW = 540;
    const pageH = Math.round((hPx / wPx) * pageW);

    // Image XObject
    offsets.push(cursor);
    pushStr(
      `${imgId} 0 obj\n<< /Type /XObject /Subtype /Image /Width ${wPx} /Height ${hPx} /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length ${page.bytes.length} >>\nstream\n`,
    );
    pushBytes(page.bytes);
    pushStr("\nendstream\nendobj\n");

    // Page Content Stream
    const streamCmd = `q\n${pageW} 0 0 ${pageH} 0 0 cm\n/Im0 Do\nQ\n`;
    offsets.push(cursor);
    pushStr(
      `${contentId} 0 obj\n<< /Length ${streamCmd.length} >>\nstream\n${streamCmd}endstream\nendobj\n`,
    );

    // Page Object
    offsets.push(cursor);
    pushStr(
      `${pageId} 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ${pageW} ${pageH}] /Resources << /XObject << /Im0 ${imgId} 0 R >> >> /Contents ${contentId} 0 R >>\nendobj\n`,
    );
  }

  const xrefPos = cursor;
  pushStr(`xref\n0 ${totalObjs + 1}\n`);
  pushStr("0000000000 65535 f \n");
  for (const off of offsets) {
    pushStr(`${String(off).padStart(10, "0")} 00000 n \n`);
  }
  pushStr(
    `trailer\n<< /Size ${totalObjs + 1} /Root 1 0 R >>\nstartxref\n${xrefPos}\n%%EOF\n`,
  );

  const out = new Uint8Array(cursor);
  let pos = 0;
  for (const c of chunks) {
    out.set(c, pos);
    pos += c.length;
  }
  return out;
}
