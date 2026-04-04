import {
  characterList,
  record,
  type ModernDocument,
  type ModernRecord,
} from "./modern-document.ts";

export interface ModernFlowState {
  scene_id: string;
  message_index: number;
  points: number;
  finished: boolean;
  ending_id: string;
  pending_target: string | null;
  responses: ModernRecord[];
  history: ModernRecord[];
  choices: Record<string, number>;
  gate_accepted: string[];
}
const sceneList = (doc: ModernDocument): ModernRecord[] =>
  doc.script.flow?.scenes || [];
export function activeModernScene(
  doc: ModernDocument,
  state: ModernFlowState,
): ModernRecord | undefined {
  return sceneList(doc).find((s) => s.id === state.scene_id);
}
export function initialModernFlow(doc: ModernDocument): ModernFlowState {
  return {
    scene_id: doc.script.flow?.start || sceneList(doc)[0]?.id || "",
    message_index: 0,
    points: 0,
    finished: false,
    ending_id: "",
    pending_target: null,
    responses: [],
    history: [],
    choices: {},
    gate_accepted: [],
  };
}
export function restoreModernFlow(
  doc: ModernDocument,
  raw: any,
): ModernFlowState {
  const initial = initialModernFlow(doc);
  const r = record(raw);
  if (!sceneList(doc).some((s) => s.id === r.scene_id)) return initial;
  return {
    ...initial,
    ...r,
    points: Number.isFinite(r.points) ? r.points : 0,
    history: Array.isArray(r.history) ? r.history : [],
    choices: record(r.choices),
    responses: Array.isArray(r.responses) ? r.responses : [],
    gate_accepted: Array.isArray(r.gate_accepted) ? r.gate_accepted : [],
  };
}
export const hasModernText = (value: unknown): value is string =>
  typeof value === "string" && value.trim().length > 0;

const appAliases = {
  chat: "messages",
  social: "x",
  browser: "safari",
} as const;

export function modernAppStatusKeys(phone: ModernRecord, app: string): string[] {
  const primary = phone.device?.chat_app || "whatsapp";
  if (["chat", "messages", primary].includes(app)) return ["chat", appAliases.chat, primary];
  for (const [canonical, alias] of Object.entries(appAliases)) {
    if (app === canonical || app === alias) return [canonical, alias];
  }
  return [app];
}

export function modernAppStatus(phone: ModernRecord, app: string) {
  const keys = modernAppStatusKeys(phone, app);
  if (keys.some((key) => phone.device?.home_screen?.hidden?.includes(key))) return "hidden";
  const statuses = record(phone.app_status);
  return keys.map((key) => statuses[key]).find((status) => ["active", "hidden", "locked"].includes(status)) || "active";
}

export function withModernAppStatus(phone: ModernRecord, app: string, status: string): ModernRecord {
  if (!["active", "hidden", "locked"].includes(status)) return phone;
  const keys = modernAppStatusKeys(phone, app);
  const home = record(phone.device?.home_screen);
  const statuses = { ...record(phone.app_status) };
  for (const key of keys) delete statuses[key];
  statuses[keys[0]] = status;
  return {
    ...phone,
    app_status: statuses,
    device: {
      ...phone.device,
      home_screen: {
        ...home,
        hidden: (home.hidden || []).filter((id: string) => !keys.includes(id)),
      },
    },
  };
}

export function modernScenePhoto(scene: ModernRecord) {
  return [scene.photo, scene.image_url].find(hasModernText)?.trim() ?? "";
}

export function modernPhotoUrl(photo: ModernRecord) {
  return [photo.image_url, photo.url, photo.src, photo.photo].find(hasModernText)?.trim() ?? "";
}

export function modernPhotoChoices(doc: ModernDocument, scene?: ModernRecord): ModernRecord[] {
  const photos = doc.phone.apps?.photos;
  const sections = Array.isArray(photos) ? photos : photos?.sections;
  const items = (value: unknown): unknown[] => Array.isArray(value) ? value : [];
  const result = new Map<string, ModernRecord>();
  for (const entry of [
    ...items(sections).flatMap((section) => {
      const album = record(section);
      const entries = album.photos || album.items || album.images;
      return Array.isArray(entries) ? entries : [section];
    }),
    ...items(doc.script.photos),
    ...(scene ? [modernScenePhoto(scene)] : []),
  ]) {
    const photo = typeof entry === "string" ? { url: entry } : record(entry);
    const url = modernPhotoUrl(photo);
    if (url && !result.has(url)) result.set(url, photo);
  }
  return [...result.values()];
}

export function sceneMessages(scene?: ModernRecord): ModernRecord[] {
  if (!scene) return [];
  if (Array.isArray(scene.messages) && scene.messages.some((line: ModernRecord) => [line?.text, line?.media_url].some(hasModernText)))
    return scene.messages;
  const text = [scene.text, scene.dialogue, scene.content].find(hasModernText);
  return text
    ? [
        {
          text,
          sender:
            scene.is_me || scene.side === "right"
              ? "me"
              : scene.sender || scene.contact || "them",
          drafts: scene.drafts,
        },
      ]
    : [];
}
export function modernSpeaker(
  doc: ModernDocument,
  sender: string,
  scene?: ModernRecord,
): string {
  const key =
    sender === "me"
      ? doc.phone.characters?.owner?.id
      : sender === "them"
        ? scene?.contact || doc.phone.characters?.companion?.id
        : sender;
  return (
    characterList(doc.phone).find((c) => c.id === key || c.name === key)
      ?.name ||
    (sender === "me" ? doc.phone.device?.owner || "Kamu" : key || "Karakter")
  );
}
export function resolvedModernEnding(
  doc: ModernDocument,
  state: ModernFlowState,
): ModernRecord | null {
  const endings = record(doc.script.flow?.endings || doc.script.endings);
  if (state.ending_id && endings[state.ending_id])
    return endings[state.ending_id];
  if (!state.finished) return null;
  const entries = Object.entries(endings).sort((a, b) =>
    a[0].localeCompare(b[0]),
  );
  const ranged = entries.filter(
    ([, e]) => e.min_points !== undefined || e.max_points !== undefined,
  );
  if (ranged.length) {
    return (
      ranged
        .filter(
          ([, e]) =>
            (e.min_points === undefined ||
              state.points >= Number(e.min_points)) &&
            (e.max_points === undefined ||
              state.points <= Number(e.max_points)),
        )
        .sort(
          (a, b) =>
            Number(b[1].min_points || 0) - Number(a[1].min_points || 0) ||
            a[0].localeCompare(b[0]),
        )[0]?.[1] || null
    );
  }
  if (doc.script.flow?.single_ending) return entries[0]?.[1] || null;
  const threshold = Number(doc.script.flow?.ending_threshold || 0);
  return (
    (threshold > 0 && state.points < threshold
      ? entries.at(-1)?.[1]
      : entries[0]?.[1]) || null
  );
}
function enterScene(
  doc: ModernDocument,
  state: ModernFlowState,
  target: string,
): ModernFlowState {
  const next = sceneList(doc).find((s) => s.id === target);
  if (!next)
    return {
      ...state,
      finished: true,
      pending_target: null,
      ending_id:
        doc.script.flow?.endings?.[target] || doc.script.endings?.[target]
          ? target
          : "",
    };
  const terminal = ["ending", "blackout"].includes(next.type);
  return {
    ...state,
    scene_id: next.id,
    message_index: 0,
    pending_target: null,
    responses: [],
    finished: terminal,
    ending_id: terminal ? next.ending_id || next.target || next.id : "",
  };
}
export function isModernOwnerSender(
  doc: ModernDocument,
  sender: unknown,
): boolean {
  if (typeof sender !== "string") return false;
  const s = sender.trim();
  if (!s) return false;
  if (s === "me" || s === "self" || s === "owner") return true;
  const ownerId = doc.phone?.characters?.owner?.id;
  return Boolean(ownerId && s === ownerId);
}
function isDuplicateChoiceEcho(
  doc: ModernDocument,
  history: ModernRecord[],
  candidate: ModernRecord | undefined,
): boolean {
  if (!candidate || hasModernText(candidate.media_url)) return false;
  const prev = history.at(-1);
  if (!prev || typeof prev.id !== "string" || !prev.id.endsWith(":choice")) {
    return false;
  }
  if (!isModernOwnerSender(doc, candidate.sender)) return false;
  const prevText = String(prev.text ?? "").trim().toLowerCase();
  const nextText = String(candidate.text ?? "").trim().toLowerCase();
  return Boolean(prevText && nextText && prevText === nextText);
}
export function stepModernFlow(
  doc: ModernDocument,
  state: ModernFlowState,
): ModernFlowState {
  if (state.finished) return state;
  const scene = activeModernScene(doc, state);
  if (!scene) return { ...state, finished: true };
  if (state.pending_target !== null) {
    if (state.responses.length) {
      let remaining = state.responses;
      while (
        remaining.length > 0 &&
        isDuplicateChoiceEcho(doc, state.history, remaining[0])
      ) {
        remaining = remaining.slice(1);
      }
      if (!remaining.length) {
        return enterScene(doc, { ...state, responses: [] }, state.pending_target);
      }
      const [line, ...rest] = remaining;
      return {
        ...state,
        responses: rest,
        history: [
          ...state.history,
          {
            ...line,
            id: scene.id + ":response:" + state.history.length,
            scene_id: scene.id,
            contact: scene.contact,
          },
        ],
      };
    }
    return enterScene(doc, state, state.pending_target);
  }
  const messages = sceneMessages(scene);
  if (state.message_index < messages.length) {
    let idx = state.message_index;
    if (idx === 0 && isDuplicateChoiceEcho(doc, state.history, messages[0])) {
      idx += 1;
      if (idx >= messages.length) {
        return stepModernFlow(doc, { ...state, message_index: idx });
      }
    }
    const line = messages[idx];
    return {
      ...state,
      message_index: idx + 1,
      history: [
        ...state.history,
        {
          ...line,
          scene_id: scene.id,
          contact: scene.contact,
          id: scene.id + ":" + idx,
        },
      ],
    };
  }
  if (
    (scene.choices?.length ||
      ["choice", "reply_choices"].includes(scene.type)) &&
    state.choices[scene.id] === undefined
  )
    return state;
  if (
    [
      "send_photo",
      "post_on_x",
      "write_note",
      "note_unlock",
      "mail",
      "call",
      "incoming_call",
      "facetime",
    ].includes(scene.type) &&
    !state.gate_accepted.includes(scene.id)
  )
    return state;
  if (["ending", "blackout"].includes(scene.type))
    return {
      ...state,
      finished: true,
      ending_id: scene.ending_id || scene.target || scene.id,
    };
  return enterScene(doc, state, scene.next || "");
}
export function chooseModernFlow(
  doc: ModernDocument,
  state: ModernFlowState,
  index: number,
  replyText?: string,
): ModernFlowState {
  const scene = activeModernScene(doc, state);
  const option = scene?.choices?.[index];
  if (
    state.finished ||
    !scene ||
    !option ||
    state.choices[scene.id] !== undefined ||
    state.message_index < sceneMessages(scene).length
  )
    return state;
  const sentText = replyText?.trim() || option.text;
  const rawResponses = Array.isArray(option.responses)
    ? option.responses.map((line: ModernRecord, i: number) =>
        i === 0 && line.delay_ms === undefined && option.delay_ms
          ? { ...line, delay_ms: option.delay_ms }
          : line,
      )
    : [];
  const nextHistory = [
    ...state.history,
    {
      text: sentText,
      sender: "me",
      id: scene.id + ":choice",
      scene_id: scene.id,
    },
  ];
  const responses =
    rawResponses.length > 0 &&
    isDuplicateChoiceEcho(doc, nextHistory, rawResponses[0])
      ? rawResponses.slice(1)
      : rawResponses;
  return {
    ...state,
    points: state.points + Number(option.point || 0),
    choices: { ...state.choices, [scene.id]: index },
    pending_target: option.to || "",
    responses,
    history: nextHistory,
  };
}
export function resolveUnlockedNoteContent(
  doc: ModernDocument,
  scene: ModernRecord | null | undefined,
): { title: string; body: string } {
  if (!scene) return { title: "Catatan terbuka", body: "" };
  const rawNotes = doc.phone?.apps?.notes;
  const noteList: ModernRecord[] = Array.isArray(rawNotes) ? rawNotes : [];
  const noteKey = String(scene.note_id ?? "").trim();
  const linked = noteKey
    ? noteList.find((item) => String(item?.id ?? "").trim() === noteKey)
    : undefined;
  const title =
    [scene.title, linked?.title].find(hasModernText)?.trim() ||
    "Catatan terbuka";
  const body =
    [
      scene.note_text,
      linked?.body,
      linked?.text,
      linked?.content,
      scene.text,
    ]
      .find(hasModernText)
      ?.trim() || "";
  return { title, body };
}
export function acceptModernGate(
  doc: ModernDocument,
  state: ModernFlowState,
  value: string,
): ModernFlowState {
  const scene = activeModernScene(doc, state);
  if (!scene || state.finished || state.gate_accepted.includes(scene.id))
    return state;
  if (scene.type === "send_photo" && value !== modernScenePhoto(scene))
    return state;
  if (
    scene.type === "note_unlock" &&
    String(value).trim().toLowerCase() !==
      String(scene.passcode || scene.unlock_code || scene.target || "")
        .trim()
        .toLowerCase()
  )
    return state;
  if (["write_note", "post_on_x", "mail"].includes(scene.type) && !value.trim())
    return state;
  let history = state.history;
  if (scene.type === "note_unlock") {
    const unlocked = resolveUnlockedNoteContent(doc, scene);
    const entryId = scene.id + ":note_unlock";
    if (unlocked.body && !history.some((item) => item.id === entryId)) {
      history = [
        ...history,
        {
          id: entryId,
          scene_id: scene.id,
          sender: scene.contact || "them",
          contact: scene.contact,
          kind: "note_unlock",
          title: unlocked.title,
          text: unlocked.body,
        },
      ];
    }
  }
  return {
    ...state,
    history,
    gate_accepted: [...state.gate_accepted, scene.id],
  };
}
