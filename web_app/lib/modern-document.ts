import {
  normalizePhoneDoc,
  normalizeScriptDoc,
  validatePhoneDoc,
  validateScriptDoc,
} from "./au-schema.ts";

export type ModernRecord = Record<string, any>;
export interface ModernDocument extends ModernRecord {
  format_version: 2;
  phone: ModernRecord;
  script: ModernRecord;
}
export const modernClone = <T>(value: T): T =>
  JSON.parse(JSON.stringify(value));
export function modernTranscript(value: unknown): string {
  if (typeof value === "string") return value;
  return Array.isArray(value) ? value.map(line => typeof line === "string" ? line : record(line).text || "").filter(Boolean).join("\n") : "";
}
export function modernMediaIssue(raw: unknown): string | null {
  if (typeof raw !== "string" || !raw.trim()) return null;
  const value = raw.trim();
  if (/^http:/i.test(value)) return "Gunakan tautan HTTPS agar media cerita dapat dibuka dengan aman.";
  if (!/^https:/i.test(value)) return null;
  try {
    const url = new URL(value);
    const host = url.hostname.toLowerCase().replace(/\.$/, "").replace(/^\[|\]$/g, "");
    if (url.username || url.password) return "Tautan media tidak valid.";
    if (host === "localhost" || host.endsWith(".localhost") || host.endsWith(".local") || /^(?:127\.|10\.|0\.|192\.168\.|169\.254\.|172\.(?:1[6-9]|2\d|3[01])\.)/.test(host) || host === "::1" || host === "::" || /^(?:fc|fd|fe[89ab])/i.test(host) && host.includes(":")) return "Gunakan tautan media publik, bukan alamat jaringan internal.";
    if (["altverse.web.id", "admin.altverse.web.id", "api.altverse.web.id"].includes(host) && !(host === "api.altverse.web.id" && url.pathname.startsWith("/api/v1/images/"))) return "Tautan halaman Altverse bukan media cerita. Unggah media atau gunakan URL media langsung.";
  } catch { return "Tautan media tidak valid."; }
  return null;
}
export const modernId = (prefix = "scene") =>
  prefix +
  "_" +
  (globalThis.crypto?.randomUUID?.() ||
    Date.now().toString(36) + Math.random().toString(36).slice(2));
export function record(raw: any): ModernRecord {
  if (typeof raw === "string") {
    try {
      return record(JSON.parse(raw));
    } catch {
      return {};
    }
  }
  return raw && typeof raw === "object" && !Array.isArray(raw) ? raw : {};
}
export function characterList(phone: ModernRecord): ModernRecord[] {
  const c = phone.characters;
  if (Array.isArray(c)) return c;
  return [c?.owner, c?.companion, ...(c?.people || [])]
    .filter(Boolean)
    .filter((x, i, all) => all.findIndex((y) => y.id === x.id) === i);
}
export function replaceCharacters(
  phone: ModernRecord,
  people: ModernRecord[],
): ModernRecord {
  const owner = people.find((p) => p.role === "owner");
  const companion = people.find((p) => p.role === "companion");
  return {
    ...phone,
    characters: {
      ...record(phone.characters),
      owner,
      companion,
      people: people.filter((p) => p !== owner && p !== companion),
      display: Object.fromEntries(people.map((p) => [p.id, p.name])),
    },
    device: { ...phone.device, owner: owner?.name ?? phone.device?.owner },
  };
}
export function normalizeModernDocument(
  raw: any,
  legacyScript?: any,
): ModernDocument {
  const input = record(raw);
  const oldPhone = record(
    input.phone ??
      input.phone_config ??
      (legacyScript !== undefined ? input : {}),
  );
  const oldScript = record(input.script ?? input.au_script ?? legacyScript);
  const phone = { ...oldPhone, ...normalizePhoneDoc(oldPhone) } as ModernRecord;
  phone.device = {
    frame: "iphone",
    appearance: "dark",
    start_minute: 1395,
    ...record(phone.device),
  };
  phone.device.home_screen = {
    apps: [
      "chat",
      "instagram",
      "social",
      "notes",
      "photos",
      "mail",
      "weather",
      "calendar",
    ],
    dock: ["phone", "browser", "camera", "music"],
    hidden: [],
    widgets: ["weather", "calendar"],
    ...record(phone.device.home_screen),
  };
  phone.apps = { ...record(phone.apps) };
  const migrated = normalizeScriptDoc(oldScript) as unknown as ModernRecord;
  const script = { ...oldScript, ...migrated };
  let scenes =
    Array.isArray(script.flow?.scenes) && script.flow.scenes.length
      ? script.flow.scenes
      : (script.checkpoints || []).flatMap((c: ModernRecord) => c.scenes || []);
  if (!scenes.length && Array.isArray(oldScript.blocks))
    scenes = oldScript.blocks;
  scenes = scenes.map((s: ModernRecord, i: number) => ({
    ...s,
    ...(Array.isArray(s.transcript) ? { transcript: modernTranscript(s.transcript) } : {}),
    id: String(s.id || "scene_" + (i + 1)),
    type:
      (
        {
          linear: "chat",
          tweet: "post_on_x",
          x: "post_on_x",
          note: "write_note",
          instagram: "open_instagram",
        } as Record<string, string>
      )[s.type || s.scene_type] ||
      s.type ||
      s.scene_type ||
      "chat",
  }));
  const hadFlow = Boolean(oldScript.flow?.scenes?.length);
  scenes = scenes.map((s: ModernRecord, i: number) => ({
    ...s,
    ...(!hadFlow && !s.next && scenes[i + 1] ? { next: scenes[i + 1].id } : {}),
    ...(Array.isArray(s.options) && !s.choices
      ? {
          choices: s.options.map((text: string) => ({
            text,
            to: s.next || scenes[i + 1]?.id || s.id,
          })),
        }
      : {}),
  }));
  script.flow = {
    ...record(script.flow),
    start: script.flow?.start || scenes[0]?.id || "",
    scenes,
    endings: { ...record(script.flow?.endings ?? script.endings) },
    playback: script.flow?.playback || "guided",
  };
  script.flow.scenes = scenes.map((scene: ModernRecord) => {
    const terminal = script.flow.endings[scene.id];
    if (!terminal || !["ending", "blackout"].includes(scene.type)) return scene;
    delete script.flow.endings[scene.id];
    return { ...terminal, ...scene, title: terminal.title || scene.title, text: scene.text || terminal.summary };
  });
  // Legacy episode app payloads belong to the canonical phone. Preserve existing app content.
  if (!phone.apps.notes && Array.isArray(script.notes))
    phone.apps.notes = modernClone(script.notes);
  if (!phone.apps.social && Array.isArray(script.x_posts))
    phone.apps.social = { posts: modernClone(script.x_posts) };
  if (!phone.apps.instagram && Array.isArray(script.instagram_posts))
    phone.apps.instagram = { posts: modernClone(script.instagram_posts) };
  if (!phone.apps.photos && Array.isArray(script.photos))
    phone.apps.photos = {
      sections: [
        { id: "legacy", title: "Foto", photos: modernClone(script.photos) },
      ],
    };
  return {
    ...input,
    format_version: 2,
    phone: { ...phone, format_version: 2 },
    script: { ...script, format_version: 2 },
  };
}
export function updateScene(
  doc: ModernDocument,
  id: string,
  patch: ModernRecord,
): ModernDocument {
  // Terminal scene metadata belongs on the scene itself. Older Web editors
  // accidentally created a second ending with the same id on every keystroke.
  const scene = doc.script.flow.scenes.find((s: ModernRecord) => s.id === id);
  const endings = { ...doc.script.flow.endings };
  if (["ending", "blackout"].includes(scene?.type) && endings[id]) delete endings[id];
  return {
    ...doc,
    script: {
      ...doc.script,
      flow: {
        ...doc.script.flow,
        endings,
        scenes: doc.script.flow.scenes.map((s: ModernRecord) =>
          s.id === id ? { ...s, ...patch } : s,
        ),
      },
    },
  };
}
export function addScene(doc: ModernDocument, type = "chat"): ModernDocument {
  const list = [...doc.script.flow.scenes];
  const id = modernId();
  const previous = list.at(-1);
  if (
    previous &&
    !previous.next &&
    !["ending", "blackout"].includes(previous.type) &&
    !previous.choices?.length
  )
    list[list.length - 1] = { ...previous, next: id };
  list.push({
    id,
    type,
    title: "",
    contact: characterList(doc.phone).find((c) => c.role !== "owner")?.id || "",
    ...(type === "chat" ? { messages: [] } : {}),
  });
  return {
    ...doc,
    script: {
      ...doc.script,
      flow: {
        ...doc.script.flow,
        start: doc.script.flow.start || id,
        scenes: list,
      },
    },
  };
}
export function removeScene(doc: ModernDocument, id: string): ModernDocument {
  const next = modernClone(doc);
  const removed = next.script.flow.scenes.find(
    (s: ModernRecord) => s.id === id,
  );
  const fallback = removed?.next === id ? "" : removed?.next || "";
  next.script.flow.scenes = next.script.flow.scenes
    .filter((s: ModernRecord) => s.id !== id)
    .map((s: ModernRecord) => ({
      ...s,
      ...(s.next === id ? { next: fallback } : {}),
      ...(s.choices
        ? {
            choices: s.choices.map((c: ModernRecord) =>
              c.to === id ? { ...c, to: fallback } : c,
            ),
          }
        : {}),
    }));
  if (next.script.flow.start === id)
    next.script.flow.start = fallback || next.script.flow.scenes[0]?.id || "";
  return next;
}
export function validateModernDocument(
  doc: ModernDocument,
  forPublish = false,
): string[] {
  const errors = [
    ...validatePhoneDoc(doc.phone as any),
    ...validateScriptDoc(doc.script as any),
  ];
  const scenes: ModernRecord[] = doc.script.flow?.scenes || [];
  if (forPublish && !scenes.length)
    errors.push("Tambahkan minimal satu adegan sebelum menerbitkan.");
  for (const s of scenes) {
    if (forPublish && s.type === "chat" && !s.messages?.length && !s.text)
      errors.push("Adegan chat " + (s.title || s.id) + " masih kosong.");
    if (["choice", "reply_choices"].includes(s.type) && !s.choices?.length)
      errors.push(
        "Tambahkan pilihan dan adegan tujuan untuk " + (s.title || s.id) + ".",
      );
    if (
      forPublish &&
      ["send_photo", "photo", "image"].includes(s.type) &&
      !(s.photo || s.image_url)
    )
      errors.push("Pilih foto untuk " + (s.title || s.id) + ".");
  }
  return [...new Set(errors)];
}
export function localModernKey(userId: string | number, episodeId: number) {
  return "altverse_modern_draft_" + userId + "_" + episodeId + "_v2";
}
export function readModernRecovery(
  raw: string | null,
): { document: ModernDocument; revision: number; updatedAt: string } | null {
  try {
    const d = JSON.parse(raw || "null");
    return d?.document?.phone && d?.document?.script ? d : null;
  } catch {
    return null;
  }
}
export function modernSnapshot(document: ModernDocument) {
  return JSON.stringify(document);
}
