/**
 * Cermin skema AU Modern untuk sisi web.
 *
 * Sumber kebenaran tetap `backend_golang/pkg/modernau`. Modul ini hanya
 * memberi umpan balik cepat kepada penulis di browser supaya mereka tidak
 * menunggu perjalanan ke server untuk tahu sebuah dokumen salah. Server TETAP
 * memvalidasi saat menyimpan; jangan pernah memindahkan keputusan otorisasi
 * atau kuota ke sini.
 *
 * Pesan error di sini sengaja identik kata per kata dengan pesan di Go, supaya
 * penulis melihat kalimat yang sama di aplikasi dan di web.
 */

export const AU_FORMAT_VERSION = 2;

// Urutan mengikuti backend_golang/pkg/modernau/schema.go SceneTypes. Backend
// memakai urutan ini untuk menyusun pilihan di UI, jadi jangan diacak tanpa
// mengubah Go juga. Diuji oleh contracts/au-modern-contract.json.
export const AU_SCENE_TYPES = [
  "chat",
  "call",
  "ending",
  "tweet",
  "narasi",
  "photo",
  "image",
  "choice",
  "reply_choices",
  "incoming_call",
  "send_photo",
  "post_on_x",
  "write_note",
  "open_instagram",
  "facetime",
  "bank",
  "youtube",
  "shopee",
  "note_unlock",
  "blackout",
  "mail",
] as const;

export type AuSceneType = (typeof AU_SCENE_TYPES)[number];

/** Nama tampil aplikasi. Kuncinya sama dengan `KnownApps` di Go. */
export const AU_APPS: Record<string, string> = {
  chat: "WhatsApp",
  whatsapp: "WhatsApp",
  line: "LINE",
  kakao: "KakaoTalk",
  imessage: "Messages",
  mail: "Mail",
  voice: "Voice Memo",
  journal: "Journal",
  maps: "Maps",
  clock: "Clock",
  music: "Music",
  notes: "Notes",
  phone: "Phone",
  camera: "Camera",
  photos: "Photos",
  social: "X",
  browser: "Safari",
  weather: "Weather",
  calendar: "Calendar",
  instagram: "Instagram",
  facetime: "FaceTime",
  bank: "Bank",
  wallet: "Dompet",
  youtube: "YouTube",
  tiktok: "TikTok",
  shopee: "Shopee",
  settings: "Settings",
};

export const AU_CHAT_APPS = ["whatsapp", "line", "kakao", "imessage"] as const;

export const AU_LIMITS = {
  freeMaxCheckpoints: 3,
  freeMaxScenes: 15,
  homescreenMax: 12,
  dockMax: 4,
  passcodeMin: 4,
  passcodeMax: 8,
  maxTitle: 120,
  maxCity: 2000,
  maxDescription: 10000,
  maxSlug: 63,
  maxDeviceName: 100,
  maxPageTitle: 200,
} as const;

export interface AuAtmosphere {
  transition_text?: string;
  sound_effect?: string;
}

export interface AuLine {
  [key: string]: unknown;
  text: string;
  sender: "me" | "them" | string;
  drafts?: string[];
}

export interface AuChoice {
  [key: string]: unknown;
  text: string;
  to: string;
  point?: number;
  responses?: AuLine[];
}

export interface AuScene {
  [key: string]: unknown;
  id: string;
  type: string;
  title?: string;
  contact?: string;
  next?: string;
  photo?: string;
  text?: string;
  app?: string;
  note_text?: string;
  post_text?: string;
  atmosphere?: AuAtmosphere;
  drafts?: string[];
  messages?: AuLine[];
  choices?: AuChoice[];
}

export interface AuEnding {
  title?: string;
  summary?: string;
  lines?: string[][];
}

export interface AuFlow {
  start?: string;
  scenes?: AuScene[];
  endings?: Record<string, AuEnding>;
  playback?: string;
  single_ending?: boolean;
  ending_threshold?: number;
  ending_presentation?: string;
}

export interface AuHomeScreen {
  apps?: string[];
  dock?: string[];
  widgets?: string[];
  hidden?: string[];
}

export interface AuDevice {
  name?: string;
  owner?: string;
  city?: string;
  page_title?: string;
  frame?: string;
  appearance?: string;
  font_family?: string;
  chat_app?: string;
  secondary_chat_app?: string;
  allow_reader_name?: boolean;
  start_date?: string;
  start_minute?: number;
  passcode?: string;
  passcode_clue?: string;
  weather_temp?: string;
  weather_cond?: string;
  wallpapers?: string[];
  unread?: Record<string, number>;
  home_screen?: AuHomeScreen;
}

export interface AuMeta {
  id?: string;
  title?: string;
  city?: string;
  district?: string;
  description?: string;
}

export interface AuCharacter {
  id: string;
  name: string;
  avatar?: string;
  bio?: string;
  role?: string;
}

export interface AuCharacters {
  owner?: AuCharacter;
  companion?: AuCharacter;
  people?: AuCharacter[];
  display?: Record<string, string>;
  groups?: Record<string, number>;
}

export interface AuChatApp {
  app?: string;
  today?: AuLine[];
  history?: AuLine[];
  media_labels?: Record<string, string>;
  conversations?: Record<string, AuLine[]>;
}

/** Payload aplikasi. Field-nya bebas karena tiap app punya bentuk sendiri. */
export interface AuApps {
  chat?: AuChatApp;
  notes?: unknown[];
  photos?: { sections?: unknown[]; saved_story?: unknown };
  instagram?: Record<string, unknown>;
  social?: Record<string, unknown>;
  [key: string]: unknown;
}

export interface AuCheckpoint {
  id: number;
  title?: string;
  scenes?: AuScene[];
}

export interface PhoneDoc {
  format_version: number;
  revision?: number;
  meta?: AuMeta;
  device?: AuDevice;
  characters?: AuCharacters;
  apps?: AuApps;
}

export interface ScriptDoc {
  format_version: number;
  revision?: number;
  flow?: AuFlow;
  checkpoints?: AuCheckpoint[];
  instagram_posts?: unknown[];
  x_posts?: unknown[];
  notes?: unknown[];
  photos?: unknown[];
}

/* ------------------------------------------------------------------ */
/* Konstruktor kosong                                                   */
/* ------------------------------------------------------------------ */

export function emptyDevice(): AuDevice {
  return {
    frame: "iphone",
    appearance: "light",
    font_family: "default",
    chat_app: "whatsapp",
    start_minute: 1395,
    wallpapers: [],
    home_screen: { apps: [], dock: [], widgets: [], hidden: [] },
  };
}

export function emptyPhoneDoc(): PhoneDoc {
  return {
    format_version: AU_FORMAT_VERSION,
    revision: 0,
    meta: {},
    device: emptyDevice(),
    characters: { people: [], display: {}, groups: {} },
    apps: {},
  };
}

export function emptyScriptDoc(): ScriptDoc {
  return {
    format_version: AU_FORMAT_VERSION,
    revision: 0,
    flow: { start: "", scenes: [], endings: {}, playback: "guided" },
    checkpoints: [],
  };
}

/* ------------------------------------------------------------------ */
/* Normalizer v1 -> v2                                                 */
/* ------------------------------------------------------------------ */

const asRecord = (v: unknown): Record<string, unknown> =>
  v && typeof v === "object" && !Array.isArray(v) ? (v as Record<string, unknown>) : {};

const asString = (v: unknown): string => (typeof v === "string" ? v : "");

const asInt = (v: unknown): number => {
  if (typeof v === "number" && Number.isFinite(v)) return Math.trunc(v);
  if (typeof v === "string") {
    const n = parseInt(v, 10);
    return Number.isFinite(n) ? n : 0;
  }
  return 0;
};

const asBool = (v: unknown): boolean => v === true || v === "true" || v === 1;

const asStringArray = (v: unknown): string[] =>
  Array.isArray(v) ? v.filter((x): x is string => typeof x === "string") : [];

const asArray = (v: unknown): unknown[] => (Array.isArray(v) ? v : []);

/** "HH:MM" menjadi menit sejak tengah malam. 0 bila tidak dikenali. */
export function clockToMinute(clock: string): number {
  const m = /^\s*(\d{1,2}):(\d{2})\s*$/.exec(clock || "");
  if (!m) return 0;
  const h = parseInt(m[1], 10);
  const min = parseInt(m[2], 10);
  if (h < 0 || h > 23 || min < 0 || min > 59) return 0;
  return h * 60 + min;
}

/** Menit sejak tengah malam menjadi "HH:MM". */
export function minuteToClock(minute: number): string {
  const safe = minute < 0 || minute > 1439 ? 0 : Math.trunc(minute);
  const h = Math.floor(safe / 60);
  const m = safe % 60;
  return `${String(h).padStart(2, "0")}:${String(m).padStart(2, "0")}`;
}

function normalizeLines(v: unknown): AuLine[] {
  return asArray(v).map((raw) => {
    const m = asRecord(raw);
    const line: AuLine = { ...m, text: asString(m.text), sender: asString(m.sender) };
    const rawDrafts = asStringArray(m.drafts);
    if (rawDrafts.length) line.drafts = rawDrafts;
    return line;
  });
}

function normalizeScene(v: unknown): AuScene {
  const m = asRecord(v);
  const type = asString(m.type) || asString(m.scene_type) || "chat";
  const scene: AuScene = { ...m, id: asString(m.id), type };
  const title = asString(m.title);
  const contact = asString(m.contact);
  const next = asString(m.next);
  const photo = asString(m.photo);
  const text = asString(m.text);
  const app = asString(m.app);
  const noteText = asString(m.note_text || m.noteText);
  const postText = asString(m.post_text || m.postText);
  if (title) scene.title = title;
  if (contact) scene.contact = contact;
  if (next) scene.next = next;
  if (photo) scene.photo = photo;
  if (text) scene.text = text;
  if (app) scene.app = app;
  if (noteText) scene.note_text = noteText;
  if (postText) scene.post_text = postText;

  if (m.atmosphere) {
    const atm = asRecord(m.atmosphere);
    scene.atmosphere = {
      transition_text: asString(atm.transition_text || atm.transitionText || atm.text),
      sound_effect: asString(atm.sound_effect || atm.soundEffect || atm.sfx),
    };
  }
  const rawDrafts = asStringArray(m.drafts);
  if (rawDrafts.length) scene.drafts = rawDrafts;

  const messages = normalizeLines(m.messages);
  if (messages.length) scene.messages = messages;
  const rawChoices = asArray(m.choices);
  if (rawChoices.length) {
    scene.choices = rawChoices.map((c) => {
      const cm = asRecord(c);
      const choice: AuChoice = { ...cm, text: asString(cm.text), to: asString(cm.to) };
      const point = asInt(cm.point);
      if (point) choice.point = point;
      const responses = normalizeLines(cm.responses);
      if (responses.length) choice.responses = responses;
      return choice;
    });
  }
  return scene;
}

/**
 * Mengubah karakter v1 (array dari Studio) menjadi bentuk v2 (objek).
 *
 * Studio mengirim array `[{id,name,role}]`. Skema v2 memakai objek dengan
 * owner, companion, dan people. Bila input sudah berupa objek v2, dipakai
 * apa adanya.
 */
export function normalizeCharacters(v: unknown): AuCharacters | undefined {
  if (!v || typeof v !== "object") return undefined;

  if (Array.isArray(v)) {
    const out: AuCharacters = { people: [], display: {}, groups: {} };
    for (const raw of v) {
      const m = asRecord(raw);
      const c: AuCharacter = {
        id: asString(m.id) || asString(m.name),
        name: asString(m.name) || asString(m.id),
      };
      const avatar = asString(m.avatar) || asString(m.avatar_url);
      if (avatar) c.avatar = avatar;
      const bio = asString(m.bio);
      if (bio) c.bio = bio;
      const role = asString(m.role);
      if (role) c.role = role;

      if (role === "owner" && !out.owner) out.owner = c;
      else if (role === "companion" && !out.companion) out.companion = c;
      else out.people!.push(c);

      if (c.id) out.display![c.id] = c.name;
    }
    return out;
  }

  const m = asRecord(v);
  const out: AuCharacters = {};
  if (m.owner) out.owner = normalizeCharacter(m.owner);
  if (m.companion) out.companion = normalizeCharacter(m.companion);
  const people = asArray(m.people).map(normalizeCharacter).filter(Boolean) as AuCharacter[];
  if (people.length) out.people = people;
  const display = asRecord(m.display);
  if (Object.keys(display).length) {
    out.display = Object.fromEntries(Object.entries(display).map(([k, val]) => [k, asString(val)]));
  }
  const groups = asRecord(m.groups);
  if (Object.keys(groups).length) {
    out.groups = Object.fromEntries(Object.entries(groups).map(([k, val]) => [k, asInt(val)]));
  }
  return out;
}

function normalizeCharacter(v: unknown): AuCharacter | undefined {
  if (!v || typeof v !== "object") return undefined;
  const m = asRecord(v);
  const c: AuCharacter = {
    id: asString(m.id) || asString(m.name),
    name: asString(m.name) || asString(m.id),
  };
  if (!c.id && !c.name) return undefined;
  const avatar = asString(m.avatar);
  if (avatar) c.avatar = avatar;
  const bio = asString(m.bio);
  if (bio) c.bio = bio;
  const role = asString(m.role);
  if (role) c.role = role;
  return c;
}

/**
 * Menaikkan dokumen phone v1 datar (yang ditulis Studio) ke formatVersion 2.
 * Bila sudah v2, dikembalikan apa adanya.
 */
export function normalizePhoneDoc(raw: unknown): PhoneDoc {
  const m = asRecord(raw);
  if (asInt(m.format_version) === AU_FORMAT_VERSION) {
    return m as unknown as PhoneDoc;
  }

  const device: AuDevice = {};
  const put = <K extends keyof AuDevice>(key: K, value: AuDevice[K]) => {
    if (value !== undefined && value !== ("" as unknown) && value !== 0) device[key] = value;
  };

  put("name", asString(m.device_name) || undefined);
  put("owner", asString(m.phone_owner) || undefined);
  put("city", asString(m.city) || undefined);
  put("page_title", asString(m.page_title) || undefined);
  put("frame", asString(m.frame) || undefined);
  put("appearance", asString(m.appearance) || undefined);
  put("font_family", asString(m.font_family) || undefined);
  put("chat_app", asString(m.chat_app) || undefined);
  put("start_date", asString(m.story_date) || undefined);
  put("weather_temp", asString(m.weather_temp) || undefined);
  put("weather_cond", asString(m.weather_cond) || undefined);

  const clock = asString(m.story_clock);
  if (clock) {
    const minute = clockToMinute(clock);
    if (minute) device.start_minute = minute;
  }
  const wallpaper = asString(m.wallpaper_url);
  if (wallpaper) device.wallpapers = [wallpaper];
  const passcode = asString(m.passcode);
  if (passcode) device.passcode = passcode;
  const clue = asString(m.passcode_clue);
  if (clue) device.passcode_clue = clue;

  const hs = asRecord(m.home_screen);
  if (Object.keys(hs).length) {
    device.home_screen = {
      apps: asStringArray(hs.apps),
      dock: asStringArray(hs.dock),
      widgets: asStringArray(hs.widgets),
      hidden: asStringArray(hs.hidden),
    };
  }
  const unread = asRecord(m.unread);
  if (Object.keys(unread).length) {
    device.unread = Object.fromEntries(Object.entries(unread).map(([k, v]) => [k, asInt(v)]));
  }

  const apps: AuApps = {};
  const appStatus = asRecord(m.app_status);
  if (Object.keys(appStatus).length) {
    apps.chat = { app: asString(device.chat_app) || "whatsapp" };
  }
  const notes = asArray(m.notes);
  if (notes.length) apps.notes = notes;
  const photos = asArray(m.photos);
  if (photos.length) apps.photos = { sections: photos };
  const insta = asArray(m.instagram_posts);
  if (insta.length) apps.instagram = { posts: insta };
  const xPosts = asArray(m.x_posts);
  if (xPosts.length) apps.social = { posts: xPosts };

  const metaRaw = asRecord(m.meta);
  const meta: AuMeta = {};
  for (const key of ["id", "title", "city", "district", "description"] as const) {
    const val = asString(metaRaw[key]);
    if (val) meta[key] = val;
  }

  const doc: PhoneDoc = {
    format_version: AU_FORMAT_VERSION,
    revision: asInt(m.revision),
    device,
    apps,
  };
  if (Object.keys(meta).length) doc.meta = meta;
  const chars = normalizeCharacters(m.characters);
  if (chars) doc.characters = chars;
  return doc;
}

/** Menaikkan dokumen script ke formatVersion 2. */
export function normalizeScriptDoc(raw: unknown): ScriptDoc {
  const m = asRecord(raw);
  if (asInt(m.format_version) === AU_FORMAT_VERSION) {
    return m as unknown as ScriptDoc;
  }

  const doc: ScriptDoc = {
    format_version: AU_FORMAT_VERSION,
    revision: asInt(m.revision),
  };

  const cps = asArray(m.checkpoints);
  if (cps.length) {
    doc.checkpoints = cps.map((raw) => {
      const cm = asRecord(raw);
      const cp: AuCheckpoint = { id: asInt(cm.id) };
      const title = asString(cm.title);
      if (title) cp.title = title;
      const scenes = asArray(cm.scenes).map(normalizeScene);
      if (scenes.length) cp.scenes = scenes;
      return cp;
    });
  }

  const flowRaw = asRecord(m.flow);
  if (Object.keys(flowRaw).length) {
    const flow: AuFlow = {
      start: asString(flowRaw.start),
      scenes: asArray(flowRaw.scenes).map(normalizeScene),
      playback: asString(flowRaw.playback) || "guided",
      single_ending: asBool(flowRaw.single_ending),
      ending_threshold: asInt(flowRaw.ending_threshold),
      ending_presentation: asString(flowRaw.ending_presentation),
    };
    const endings = asRecord(flowRaw.endings);
    if (Object.keys(endings).length) {
      flow.endings = Object.fromEntries(
        Object.entries(endings).map(([id, value]) => {
          const em = asRecord(value);
          const ending: AuEnding = {};
          const title = asString(em.title);
          if (title) ending.title = title;
          const summary = asString(em.summary);
          if (summary) ending.summary = summary;
          const lines = asArray(em.lines)
            .map((pair) => asArray(pair).map(asString))
            .filter((pair) => pair.length === 2);
          if (lines.length) ending.lines = lines;
          return [id, ending];
        }),
      );
    }
    doc.flow = flow;
  }

  const insta = asArray(m.instagram_posts);
  if (insta.length) doc.instagram_posts = insta;
  const xPosts = asArray(m.x_posts);
  if (xPosts.length) doc.x_posts = xPosts;
  const notes = asArray(m.notes);
  if (notes.length) doc.notes = notes;
  const photos = asArray(m.photos);
  if (photos.length) doc.photos = photos;

  return doc;
}

/* ------------------------------------------------------------------ */
/* Validator                                                           */
/* ------------------------------------------------------------------ */

/**
 * Memeriksa dokumen phone dan mengembalikan daftar pesan ramah pengguna.
 * Daftar kosong berarti dokumen sah.
 *
 * Cerminan dari `validatePhone` di Go. Pesan identik kata per kata.
 */
export function validatePasscode(passcode: string): string | null {
  const pin = (passcode ?? "").trim();
  if (!pin) return null;
  if (pin.length < AU_LIMITS.passcodeMin || pin.length > AU_LIMITS.passcodeMax) {
    return `Kode buka harus ${AU_LIMITS.passcodeMin} sampai ${AU_LIMITS.passcodeMax} digit.`;
  }
  if (!/^[0-9]+$/.test(pin)) {
    return "Kode buka hanya boleh berisi angka.";
  }
  return null;
}

export function validatePhoneDoc(doc: PhoneDoc): string[] {
  const errors: string[] = [];
  const d = doc.device;
  if (!d) return errors;

  const pinErr = validatePasscode(d.passcode ?? "");
  if (pinErr) {
    errors.push(pinErr);
  }

  const minute = d.start_minute ?? 0;
  if (minute < 0 || minute > 1439) {
    errors.push("Jam mulai cerita harus antara 00:00 dan 23:59.");
  }

  if (d.frame && d.frame !== "iphone" && d.frame !== "android") {
    errors.push("Jenis bingkai ponsel tidak dikenal.");
  }
  if (d.appearance && d.appearance !== "light" && d.appearance !== "dark") {
    errors.push("Tema ponsel tidak dikenal.");
  }
  if (
    d.chat_app &&
    !(AU_CHAT_APPS as readonly string[]).includes(d.chat_app)
  ) {
    errors.push("Aplikasi chat belum didukung.");
  }
  if (
    d.secondary_chat_app &&
    !(AU_CHAT_APPS as readonly string[]).includes(d.secondary_chat_app)
  ) {
    errors.push("Aplikasi chat kedua belum didukung.");
  }

  const hs = d.home_screen;
  if (hs) {
    const all = [
      ...(hs.apps ?? []),
      ...(hs.dock ?? []),
      ...(hs.widgets ?? []),
      ...(hs.hidden ?? []),
    ];
    for (const id of all) {
      if (!(id in AU_APPS)) {
        errors.push(`Aplikasi "${id}" belum didukung di layar utama.`);
        break;
      }
    }
    if ((hs.apps ?? []).length > AU_LIMITS.homescreenMax) {
      errors.push(`Layar utama maksimal ${AU_LIMITS.homescreenMax} aplikasi.`);
    }
    if ((hs.dock ?? []).length > AU_LIMITS.dockMax) {
      errors.push(`Bottom bar maksimal ${AU_LIMITS.dockMax} aplikasi.`);
    }
  }

  return errors;
}

/**
 * Memeriksa dokumen script dan mengembalikan daftar pesan ramah pengguna.
 *
 * Cerminan dari `validateScript` di Go. Urutan pemeriksaan sengaja sama supaya
 * pesan pertama yang muncul di web dan di app juga sama.
 */
export function validateScriptDoc(doc: ScriptDoc): string[] {
  const errors: string[] = [];

  const seenCp = new Set<number>();
  for (const cp of doc.checkpoints ?? []) {
    if (!cp.id || cp.id <= 0) {
      errors.push("Setiap checkpoint harus punya nomor.");
      return errors;
    }
    if (seenCp.has(cp.id)) {
      errors.push(`Nomor checkpoint ${cp.id} dipakai dua kali.`);
      return errors;
    }
    seenCp.add(cp.id);
    for (const sc of cp.scenes ?? []) {
      if (sc.type && !(AU_SCENE_TYPES as readonly string[]).includes(sc.type)) {
        errors.push(`Jenis adegan "${sc.type}" belum didukung.`);
        return errors;
      }
    }
  }

  const flow = doc.flow;
  if (!flow || !flow.scenes || flow.scenes.length === 0) return errors;

  const ids = new Set<string>();
  for (const sc of flow.scenes) {
    if (!sc.id || !sc.id.trim()) {
      errors.push("Setiap adegan harus punya id.");
      return errors;
    }
    if (ids.has(sc.id)) {
      errors.push(`Id adegan "${sc.id}" dipakai dua kali.`);
      return errors;
    }
    ids.add(sc.id);
    if (sc.type && !(AU_SCENE_TYPES as readonly string[]).includes(sc.type)) {
      errors.push(`Jenis adegan "${sc.type}" belum didukung.`);
      return errors;
    }
  }

  const start = flow.start || flow.scenes[0].id;
  if (!ids.has(start)) {
    errors.push(`Adegan pembuka "${start}" tidak ditemukan.`);
    return errors;
  }

  const targets = new Set([...ids, ...Object.keys(flow.endings || {})]);
  for (const sc of flow.scenes) {
    if (sc.next && !targets.has(sc.next)) {
      errors.push(`Adegan "${sc.id}" mengarah ke "${sc.next}" yang tidak ada.`);
      return errors;
    }
    if (sc.type === "choice" && (!sc.choices || sc.choices.length === 0)) {
      errors.push(`Adegan pilihan "${sc.id}" harus punya minimal satu pilihan.`);
      return errors;
    }
    for (const ch of sc.choices ?? []) {
      if (!ch.text || !ch.text.trim()) {
        errors.push(`Pilihan di adegan "${sc.id}" tidak boleh kosong.`);
        return errors;
      }
      if (!targets.has(ch.to)) {
        errors.push(`Pilihan "${ch.text}" di adegan "${sc.id}" mengarah ke adegan yang tidak ada.`);
        return errors;
      }
    }
  }

  return errors;
}

/* ------------------------------------------------------------------ */
/* Slug publik                                                         */
/* ------------------------------------------------------------------ */

const SLUG_PATTERN = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;

/** Memeriksa slug publik. Mengembalikan pesan, atau null bila sah. */
export function validateSlug(slug: string): string | null {
  if (!slug) return "Nama tautan publik tidak boleh kosong.";
  if (slug.length > AU_LIMITS.maxSlug) {
    return `Nama tautan publik maksimal ${AU_LIMITS.maxSlug} karakter.`;
  }
  if (!SLUG_PATTERN.test(slug)) {
    return "Nama tautan publik hanya boleh berisi huruf kecil, angka, dan tanda hubung tunggal.";
  }
  return null;
}

/* ------------------------------------------------------------------ */
/* Flow runtime untuk player                                           */
/* ------------------------------------------------------------------ */

export interface FlowRuntime {
  current: AuScene;
  points: number;
  resolvedEnding: AuEnding | null;
  usesLegacyCheckpoints: boolean;
  checkpoints: AuCheckpoint[];
  choose(index: number): void;
  advance(): void;
  isFinished: boolean;
}

/**
 * Membuat runtime alur dari dokumen script.
 *
 * Perilakunya harus IDENTIK dengan `FlowRuntime` di Dart
 * (`frontend/lib/features/reader/widgets/modern_player_flow.dart`). Kalau
 * berbeda, pembaca web dan app akan melihat cerita berbeda, dan itu bug yang
 * sangat sulit dilacak.
 *
 * Bila dokumen tidak punya flow, runtime jatuh ke mode checkpoint lama.
 */
export function createFlowRuntime(raw: unknown): FlowRuntime {
  const doc = normalizeScriptDoc(raw);
  const checkpoints = doc.checkpoints ?? [];
  const flow = doc.flow;
  const scenes = flow?.scenes ?? [];
  const useLegacy = scenes.length === 0;

  const byId = new Map<string, AuScene>();
  for (const sc of scenes) byId.set(sc.id, sc);

  const startId = flow?.start || scenes[0]?.id || "";
  let current: AuScene = useLegacy
    ? ({
        id: checkpoints[0] ? `cp-${checkpoints[0].id}` : "",
        type: "chat",
        scenes: undefined,
      } as unknown as AuScene)
    : byId.get(startId) ?? scenes[0];
  let points = 0;
  let resolvedEnding: AuEnding | null = null;
  let finished = false;

  const threshold = flow?.ending_threshold ?? 0;
  const endings = flow?.endings ?? {};

  const resolveEnding = () => {
    if (resolvedEnding) return;
    if (threshold > 0 && points >= threshold) {
      // Ending pertama yang terdaftar dipilih secara deterministik supaya web
      // dan app tidak pernah memilih berbeda.
      const firstId = Object.keys(endings).sort()[0];
      if (firstId) resolvedEnding = endings[firstId];
    }
  };

  const moveTo = (id: string | undefined) => {
    if (!id) {
      finished = true;
      return;
    }
    const next = byId.get(id);
    if (!next) {
      finished = true;
      return;
    }
    current = next;
    if (next.type === "ending") {
      finished = true;
    }
  };

  return {
    get current() {
      return current;
    },
    get points() {
      return points;
    },
    get resolvedEnding() {
      return resolvedEnding;
    },
    get usesLegacyCheckpoints() {
      return useLegacy;
    },
    get checkpoints() {
      return checkpoints;
    },
    get isFinished() {
      return finished;
    },
    choose(index: number) {
      if (useLegacy) return;
      const choices = current.choices ?? [];
      const picked = choices[index];
      if (!picked) return;
      points += picked.point ?? 0;
      resolveEnding();
      moveTo(picked.to);
    },
    advance() {
      if (useLegacy) return;
      if (current.type === "ending") {
        finished = true;
        return;
      }
      moveTo(current.next);
    },
  };
}
