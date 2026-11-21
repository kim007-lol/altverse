import {
  CLASSIC_LIMITS,
  clampWatermarkText,
  getClassicCanvasDimensions,
  isBannedClassicSkin,
  rewriteMediaForSameOriginCapture,
  type ClassicAspectRatio,
} from "./classic-render-engine.ts";

export interface ClassicCastMember {
  char_key: string;
  display_name: string;
  handle?: string;
  avatar_url?: string;
  avatar_color?: string;
  verified_tier?: "none" | "blue" | "gold" | "grey";
  role_color?: string;
  role_tag?: string;
  is_protagonist?: boolean;
}

export interface ClassicStatusBarConfig {
  time: string;
  network: "5G" | "LTE" | "Wi-Fi";
  battery: number;
  carrier?: string;
  showBatteryPercent?: boolean;
  signalBars?: number;
  airplaneMode?: boolean;
  bluetooth?: boolean;
}

export const STATUS_BAR_PRESETS: Record<
  "pagi_0941" | "malam_2115" | "tengah_malam_2359" | "lowbat_07",
  ClassicStatusBarConfig
> = {
  pagi_0941: { time: "09:41", network: "5G", battery: 100, carrier: "" },
  malam_2115: { time: "21:15", network: "Wi-Fi", battery: 78, carrier: "" },
  tengah_malam_2359: {
    time: "23:59",
    network: "LTE",
    battery: 34,
    carrier: "",
  },
  lowbat_07: {
    time: "01:42",
    network: "5G",
    battery: 7,
    carrier: "Hemat Daya",
  },
};

export type ClassicChatBubbleKind =
  "text" | "photo" | "voice" | "typing" | "separator" | "call_pill" | "unsent";

export interface ClassicChatMessage {
  id: string;
  kind?: ClassicChatBubbleKind;
  senderId?: string;
  sender?: string;
  text: string;
  time?: string;
  isMe: boolean;
  bubbleColor?: "auto" | "blue" | "green" | "gray";
  status?: "sending" | "sent" | "delivered" | "read";
  edited?: boolean;
  photos?: string[];
  voiceDuration?: string;
  replyToSender?: string;
  replyToText?: string;
  reaction?: string;
}

export interface ClassicPanelDocJson {
  contactId?: string;
  groupName?: string;
  isGroup?: boolean;
  messageArea?: "imessage" | "sms";
  date?: string;
  participantKeys?: string[];
  participantNameOverrides?: Record<string, string>;
  statusBar?: ClassicStatusBarConfig;
  watermarkText?: string;
  messages?: ClassicChatMessage[];
  [key: string]: unknown;
}

export interface ClassicPanelRecord {
  id?: number;
  panel_uid?: string;
  client_uid: string;
  sort_order: number;
  position?: number;
  source_kind?: string;
  mode: string;
  skin: string;
  theme: "light" | "dark";
  aspect_ratio: ClassicAspectRatio;
  doc_hash?: string;
  rendered_hash?: string;
  rendered_doc_hash?: string;
  render_r2_key?: string;
  render_status?: string;
  render_width?: number;
  render_height?: number;
  rendered_image_url?: string;
  needs_rerender?: boolean;
  doc_json: ClassicPanelDocJson;
}

export const CLASSIC_CHAT_SKIN_IDS = [
  "imessage_glass",
  "imessage",
  "whatsapp",
  "ig_dm",
  "line",
  "telegram",
  "messenger",
  "tiktok_dm",
  "discord",
  "kakao",
  "creative_collage",
] as const;

export const REACTION_CHOICES = ["❤️", "😂", "👍", "😭", "😮", "!!"] as const;

export function makeClassicUid(prefix = "uid"): string {
  return `${prefix}_${Date.now().toString(36)}_${Math.random().toString(36).slice(2, 7)}`;
}

export function resolvePanelParticipant(
  cast: ClassicCastMember[],
  charKey?: string,
  overrides?: Record<string, string>,
): ClassicCastMember {
  const cleanKey = (charKey || "").trim();
  const matched =
    cast.find((c) => c.char_key === cleanKey) ||
    cast.find(
      (c) =>
        cleanKey !== "" &&
        c.display_name.toLowerCase() === cleanKey.toLowerCase(),
    );

  const override =
    (matched && overrides?.[matched.char_key]?.trim()) ||
    (cleanKey && overrides?.[cleanKey]?.trim()) ||
    "";

  if (!matched) {
    return {
      char_key: cleanKey || "c_unknown",
      display_name: override || cleanKey || "Karakter",
      handle: (cleanKey || "karakter").toLowerCase().replace(/[^a-z0-9_]/g, ""),
      avatar_url: "",
      avatar_color: "#6366F1",
      verified_tier: "none",
    };
  }

  return {
    ...matched,
    display_name: override || matched.display_name,
    handle: (matched.handle || matched.display_name || "user").replace(
      /^@/,
      "",
    ),
    avatar_url: rewriteMediaForSameOriginCapture(matched.avatar_url),
  };
}

export interface BubbleBurstShape {
  isFirstInBurst: boolean;
  isLastInBurst: boolean;
  showTail: boolean;
  showSenderName: boolean;
  isBreakItem: boolean;
}

function messageSenderKey(msg: ClassicChatMessage): string {
  if (msg.kind === "separator" || msg.kind === "call_pill") {
    return "__break__";
  }
  return msg.isMe
    ? "__me__"
    : `other:${(msg.senderId || msg.sender || "other").toLowerCase()}`;
}

export function computeGroupedBubbleShapes(
  messages: ClassicChatMessage[],
): BubbleBurstShape[] {
  return messages.map((msg, idx) => {
    const key = messageSenderKey(msg);
    if (key === "__break__") {
      return {
        isFirstInBurst: false,
        isLastInBurst: false,
        showTail: false,
        showSenderName: false,
        isBreakItem: true,
      };
    }

    const prevKey = idx > 0 ? messageSenderKey(messages[idx - 1]) : "";
    const nextKey =
      idx < messages.length - 1 ? messageSenderKey(messages[idx + 1]) : "";

    const isFirstInBurst = prevKey !== key;
    const isLastInBurst = nextKey !== key;
    const showTail = isLastInBurst && msg.kind !== "typing";
    const showSenderName = !msg.isMe && isFirstInBurst;

    return {
      isFirstInBurst,
      isLastInBurst,
      showTail,
      showSenderName,
      isBreakItem: false,
    };
  });
}

export function cloneClassicDocJson(
  doc: ClassicPanelDocJson,
): ClassicPanelDocJson {
  return JSON.parse(JSON.stringify(doc ?? {})) as ClassicPanelDocJson;
}

export function duplicateClassicPanel(
  panel: ClassicPanelRecord,
): ClassicPanelRecord {
  const safeSkin = isBannedClassicSkin(panel.skin)
    ? "imessage_glass"
    : panel.skin;
  return {
    ...panel,
    id: undefined,
    panel_uid: undefined,
    client_uid: makeClassicUid("dup"),
    skin: safeSkin,
    doc_hash: undefined,
    rendered_hash: undefined,
    rendered_doc_hash: undefined,
    render_r2_key: undefined,
    render_status: undefined,
    render_width: undefined,
    render_height: undefined,
    rendered_image_url: undefined,
    needs_rerender: true,
    doc_json: cloneClassicDocJson(panel.doc_json),
  };
}

/** Explicit members plus speakers in older documents, counted once per identity. */
export function classicGroupMemberCount(doc: ClassicPanelDocJson): number {
  const keys = new Set((doc.participantKeys ?? []).map(key => key.trim()).filter(Boolean));
  const contact = doc.contactId?.trim();
  if (contact) keys.add(contact);
  for (const message of doc.messages ?? []) {
    if (["separator", "call_pill"].includes(message.kind ?? "")) continue;
    const key = message.senderId?.trim() || (message.isMe ? "me" : message.sender?.trim());
    if (key) keys.add(key);
  }
  return keys.size;
}

export function advanceClassicClock(time?: string, minutes = 1): string {
  const parts = /^(\d{1,2}):(\d{2})$/.exec(time || "");
  if (!parts) return time || "00:00";
  const total =
    (Number(parts[1]) * 60 + Number(parts[2]) + minutes + 1440) % 1440;
  return (
    String(Math.floor(total / 60)).padStart(2, "0") +
    ":" +
    String(total % 60).padStart(2, "0")
  );
}

export function splitMessagesToNewSlide(
  panel: ClassicPanelRecord,
  splitAtIndex: number,
  options?: { carryLastContext?: boolean },
): {
  currentUpdated: ClassicPanelRecord;
  nextSlide: ClassicPanelRecord;
} {
  const msgs = Array.isArray(panel.doc_json?.messages)
    ? panel.doc_json.messages
    : [];
  const boundedIdx = Math.max(
    1,
    Math.min(Math.max(1, msgs.length - 1), splitAtIndex),
  );
  const head = msgs.slice(0, boundedIdx);
  const tail = msgs.slice(boundedIdx);

  const carried =
    options?.carryLastContext && head.length > 0
      ? [
          {
            ...(cloneClassicDocJson(
              head[head.length - 1] as unknown as ClassicPanelDocJson,
            ) as unknown as ClassicChatMessage),
            id: makeClassicUid("ctx"),
          },
        ]
      : [];

  const clonedDoc = cloneClassicDocJson(panel.doc_json);

  const currentUpdated: ClassicPanelRecord = {
    ...panel,
    needs_rerender: true,
    doc_json: {
      ...clonedDoc,
      messages: head,
    },
  };

  const nextSlide: ClassicPanelRecord = {
    id: undefined,
    client_uid: makeClassicUid("split"),
    sort_order: panel.sort_order + 1,
    mode: panel.mode || "chat",
    skin: isBannedClassicSkin(panel.skin) ? "imessage_glass" : panel.skin,
    theme: panel.theme === "dark" ? "dark" : "light",
    aspect_ratio: panel.aspect_ratio || "4:5",
    needs_rerender: true,
    doc_json: {
      ...cloneClassicDocJson(clonedDoc),
      statusBar: {
        ...(clonedDoc.statusBar || STATUS_BAR_PRESETS.malam_2115),
        time: advanceClassicClock(clonedDoc.statusBar?.time),
      },
      messages: [...carried, ...tail],
    },
  };

  return { currentUpdated, nextSlide };
}

const ME_ALIASES = new Set(["kamu", "aku", "me", "gw", "gue", "saya", "anda"]);

export function parseOutlineDialogueLines(
  rawOutline: string,
  cast: ClassicCastMember[],
  options?: {
    messagesPerSlide?: number;
    defaultSkin?: string;
    theme?: "light" | "dark";
    aspectRatio?: ClassicAspectRatio;
    defaultTime?: string;
    watermarkText?: string;
  },
): ClassicPanelRecord[] {
  const safeRaw = (rawOutline || "").slice(0, CLASSIC_LIMITS.maxOutlineLen);
  const lines = safeRaw
    .split(/\r?\n/)
    .map((l) => l.trim())
    .filter(Boolean);

  if (lines.length === 0) return [];

  const chunkSize = Math.max(
    1,
    Math.min(
      CLASSIC_LIMITS.maxMessagesPerPanel,
      options?.messagesPerSlide ?? 6,
    ),
  );
  const skin = isBannedClassicSkin(options?.defaultSkin)
    ? "imessage_glass"
    : options?.defaultSkin || "imessage_glass";
  const ratio = getClassicCanvasDimensions(options?.aspectRatio).ratio;
  const baseTime = options?.defaultTime || "21:15";

  const parsed: ClassicChatMessage[] = lines.map((line, idx) => {
    const colonMatch = line.match(/^\[?([^:\]]{1,40})\]?:\s*(.+)$/);
    if (!colonMatch) {
      return {
        id: makeClassicUid(`ol_${idx}`),
        kind: "separator",
        senderId: "system",
        sender: "Narasi",
        text: line.slice(0, CLASSIC_LIMITS.maxTextLen),
        isMe: false,
      };
    }

    const rawSpeaker = colonMatch[1].trim().replace(/^@/, "");
    const messageText = colonMatch[2]
      .trim()
      .slice(0, CLASSIC_LIMITS.maxTextLen);
    const isMe = ME_ALIASES.has(rawSpeaker.toLowerCase());
    if (isMe) {
      return {
        id: makeClassicUid(`ol_${idx}`),
        kind: "text",
        senderId: "me",
        sender: rawSpeaker,
        text: messageText,
        time: baseTime,
        isMe: true,
        status: "read",
      };
    }

    const matched = cast.find(
      (c) =>
        c.display_name.toLowerCase() === rawSpeaker.toLowerCase() ||
        (c.handle || "").toLowerCase() === rawSpeaker.toLowerCase() ||
        c.char_key.toLowerCase() === rawSpeaker.toLowerCase(),
    );

    return {
      id: makeClassicUid(`ol_${idx}`),
      kind: "text",
      senderId:
        matched?.char_key ||
        `ext_${rawSpeaker.toLowerCase().replace(/[^a-z0-9_]/g, "_")}`,
      sender: matched?.display_name || rawSpeaker,
      text: messageText,
      time: baseTime,
      isMe: false,
    };
  });

  const nonMeSpeakers = Array.from(
    new Set(
      parsed
        .filter((m) => !m.isMe && m.kind !== "separator" && m.senderId)
        .map((m) => m.senderId as string),
    ),
  );
  const primaryContact = nonMeSpeakers[0] || cast[0]?.char_key || "c_lead";
  const isGroup = nonMeSpeakers.length > 1;

  const slides: ClassicPanelRecord[] = [];
  for (let i = 0; i < parsed.length; i += chunkSize) {
    const slice = parsed.slice(i, i + chunkSize);
    slides.push({
      client_uid: makeClassicUid(`slide_${slides.length + 1}`),
      sort_order: slides.length + 1,
      mode: "chat",
      skin,
      theme: options?.theme === "dark" ? "dark" : "light",
      aspect_ratio: ratio,
      needs_rerender: true,
      doc_json: {
        contactId: primaryContact,
        isGroup,
        groupName: isGroup ? "Grup Chat" : undefined,
        participantKeys: nonMeSpeakers,
        statusBar: { ...STATUS_BAR_PRESETS.malam_2115 },
        watermarkText: clampWatermarkText(options?.watermarkText),
        messages: slice,
      },
    });
  }
  return slides;
}

export interface ClassicUndoHistory<T> {
  past: T[];
  present: T;
  future: T[];
  push(next: T): ClassicUndoHistory<T>;
  undo(): ClassicUndoHistory<T>;
  redo(): ClassicUndoHistory<T>;
}

export function createClassicUndoHistory<T>(
  initial: T,
  maxSteps = 25,
  pastInit: T[] = [],
  futureInit: T[] = [],
): ClassicUndoHistory<T> {
  const cap = Math.max(20, maxSteps);
  return {
    past: pastInit,
    present: initial,
    future: futureInit,
    push(next: T) {
      const nextPast = [...this.past, this.present].slice(-cap);
      return createClassicUndoHistory(next, cap, nextPast, []);
    },
    undo() {
      if (this.past.length === 0) return this;
      const previous = this.past[this.past.length - 1];
      return createClassicUndoHistory(
        previous,
        cap,
        this.past.slice(0, -1),
        [this.present, ...this.future].slice(0, cap),
      );
    },
    redo() {
      if (this.future.length === 0) return this;
      const next = this.future[0];
      return createClassicUndoHistory(
        next,
        cap,
        [...this.past, this.present].slice(-cap),
        this.future.slice(1),
      );
    },
  };
}

export function findDirtyPanels(
  panels: ClassicPanelRecord[],
): ClassicPanelRecord[] {
  return panels.filter((p) => {
    if (p.needs_rerender) return true;
    if (p.render_status && p.render_status !== "rendered") return true;
    const key = p.render_r2_key || p.rendered_image_url;
    const rHash = p.rendered_doc_hash || p.rendered_hash;
    if (!key || !rHash) return true;
    if (p.doc_hash && p.doc_hash !== rHash) return true;
    return false;
  });
}

export function fromServerClassicCharacter(raw: any): ClassicCastMember {
  return {
    char_key: String(raw?.char_key || raw?.id || makeClassicUid("c")),
    display_name: String(raw?.display_name || raw?.name || "Karakter"),
    handle: raw?.handle ? String(raw.handle).replace(/^@/, "") : "",
    avatar_url: rewriteMediaForSameOriginCapture(
      raw?.avatar_r2_key || raw?.avatar_url || raw?.avatarUrl,
    ),
    avatar_color: String(raw?.avatar_color || raw?.avatarColor || "#6366F1"),
    verified_tier:
      raw?.verified_tier === "blue" ||
      raw?.verified_tier === "gold" ||
      raw?.verified_tier === "grey"
        ? raw.verified_tier
        : "none",
    role_color: raw?.role_color ? String(raw.role_color) : "#38BDF8",
    role_tag: raw?.role_tag ? String(raw.role_tag) : "",
    is_protagonist: Boolean(raw?.is_protagonist),
  };
}

export function fromServerClassicPanel(
  raw: any,
  fallbackAspectRatio: ClassicAspectRatio = "4:5",
): ClassicPanelRecord {
  let docObj: ClassicPanelDocJson = {};
  if (raw?.doc_json && typeof raw.doc_json === "object") {
    docObj = raw.doc_json as ClassicPanelDocJson;
  } else if (typeof raw?.doc_json === "string") {
    try {
      docObj = JSON.parse(raw.doc_json) as ClassicPanelDocJson;
    } catch {
      docObj = {};
    }
  }
  const uid = String(raw?.panel_uid || raw?.client_uid || makeClassicUid("p"));
  const ratio =
    (typeof docObj.aspectRatio === "string" ? docObj.aspectRatio : undefined) ||
    raw?.aspect_ratio ||
    fallbackAspectRatio;
  const normalizedRatio = getClassicCanvasDimensions(ratio).ratio;
  const r2Key = raw?.render_r2_key ? String(raw.render_r2_key) : "";
  const status = raw?.render_status ? String(raw.render_status) : "pending";
  return {
    id: typeof raw?.id === "number" ? raw.id : undefined,
    panel_uid: uid,
    client_uid: uid,
    sort_order: Number(raw?.position || raw?.sort_order || 1),
    position: Number(raw?.position || raw?.sort_order || 1),
    source_kind: raw?.source_kind ? String(raw.source_kind) : "studio",
    mode: String(raw?.mode || "chat"),
    skin: String(raw?.skin || "imessage_glass"),
    theme: docObj.theme === "dark" || raw?.theme === "dark" ? "dark" : "light",
    aspect_ratio: normalizedRatio,
    doc_hash: raw?.doc_hash ? String(raw.doc_hash) : undefined,
    rendered_doc_hash: raw?.rendered_doc_hash
      ? String(raw.rendered_doc_hash)
      : undefined,
    rendered_hash: raw?.rendered_doc_hash
      ? String(raw.rendered_doc_hash)
      : undefined,
    render_r2_key: r2Key || undefined,
    rendered_image_url: r2Key
      ? rewriteMediaForSameOriginCapture(r2Key)
      : undefined,
    render_status: status,
    render_width: Number(raw?.render_width || 0),
    render_height: Number(raw?.render_height || 0),
    needs_rerender: status !== "rendered" || !r2Key,
    doc_json: {
      ...docObj,
      aspectRatio: normalizedRatio,
      theme:
        docObj.theme === "dark" || raw?.theme === "dark" ? "dark" : "light",
    },
  };
}

export function buildSettingsClonePatch(source: ClassicPanelRecord): Pick<
  ClassicPanelRecord,
  "skin" | "theme" | "aspect_ratio"
> & {
  statusBar: ClassicStatusBarConfig;
  watermarkText: string;
} {
  return {
    skin: isBannedClassicSkin(source.skin) ? "imessage_glass" : source.skin,
    theme: source.theme === "dark" ? "dark" : "light",
    aspect_ratio: source.aspect_ratio || "4:5",
    statusBar: source.doc_json?.statusBar
      ? { ...source.doc_json.statusBar }
      : { ...STATUS_BAR_PRESETS.malam_2115 },
    watermarkText: clampWatermarkText(source.doc_json?.watermarkText),
  };
}
