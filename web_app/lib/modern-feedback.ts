import { modernMediaIssue, type ModernDocument, type ModernRecord } from "./modern-document.ts";
import { formatApiErrorMessage } from "./error-helper.ts";
import { hasModernText } from "./modern-flow.ts";

export interface ModernIssue {
  path: string;
  step: number;
  message: string;
  action: string;
  sceneId?: string;
  label?: string;
}

export function isAuthorProRestrictionMessage(message: string): boolean {
  return /^(?:Akun gratis dibatasi\b|Akun Free Author hanya\b|Audio panggilan telepon kustom memerlukan akun Author Pro\b|Aplikasi chat kedua memerlukan akun Author Pro\b|Penjadwalan rilis episode otomatis khusus\b|Rentang analitik 30 dan 90 hari khusus\b|Ekspor laporan CSV analitik khusus\b|Free accounts are limited to\b|Free Author accounts\b|Custom phone call audio requires\b|A second chat app requires\b|Automatic episode release scheduling is exclusive to Author Pro\b|30-day and 90-day analytics ranges are exclusive to Author Pro\b|Analytics CSV report export is exclusive to Author Pro\b)/i.test(message.trim());
}

export function modernIssues(doc: ModernDocument, forPublish = false): ModernIssue[] {
  const out: ModernIssue[] = [];
  const add = (path: string, step: number, message: string, action: string, sceneId?: string, label?: string) =>
    out.push({ path, step, message, action, sceneId, label });
  const device = doc.phone?.device || {};
  const mediaKeys = new Set(["url", "image", "image_url", "photo", "avatar", "avatar_url", "audio_url", "video_url", "playlist_url", "wallpaper_url", "media_url"]);
  const scanMedia = (value: unknown, path: string, sceneId?: string) => {
    if (Array.isArray(value)) { value.forEach((entry, i) => scanMedia(entry, `${path}.${i}`, sceneId)); return; }
    if (!value || typeof value !== "object") return;
    const row = value as ModernRecord;
    for (const [key, entry] of Object.entries(row)) {
      const issue = mediaKeys.has(key) ? modernMediaIssue(entry) : null;
      if (issue) add(`${path}.${key}`, path.startsWith("phone.device") ? 0 : 2, issue, "Perbaiki tautan media", sceneId || row.id);
      scanMedia(entry, `${path}.${key}`, sceneId || row.id);
    }
  };
  scanMedia(doc.phone, "phone");
  scanMedia(doc.script, "script");
  const pin = device.passcode;
  if (pin != null && (typeof pin !== "string" || !(forPublish ? /^(?:\d{4,8})?$/ : /^\d{0,8}$/).test(pin))) {
    add("phone.device.passcode", 0, "PIN cerita harus berisi 4 sampai 8 angka.", "Perbaiki PIN", undefined, "PIN cerita (4-8 angka, opsional)");
  }
  if (!forPublish) return out;

  if (device.start_minute !== undefined && (!Number.isInteger(device.start_minute) || device.start_minute < 0 || device.start_minute > 1439)) {
    add("phone.device.start_minute", 0, "Jam cerita belum benar. Pilih waktu antara 00:00 dan 23:59.", "Atur jam", undefined, "Jam cerita");
  }
  for (const [zone, max] of [["apps", 12], ["dock", 4]] as const) {
    if ((device.home_screen?.[zone] || []).length > max) {
      add("phone.device.home_screen." + zone, 0, zone === "apps" ? "Layar utama terlalu penuh. Sisakan maksimal 12 ikon." : "Dock bawah maksimal 4 ikon. Hapus atau pindahkan salah satunya.", "Atur ikon");
    }
  }

  const flow = doc.script?.flow;
  const scenes: ModernRecord[] = flow?.scenes || [];
  const ids = new Set(scenes.map((s) => s.id).filter(hasModernText));
  const endings = Object.keys(flow?.endings || doc.script?.endings || {});
  const targets = new Set([...ids, ...endings]);
  if (!scenes.length) {
    add("script.flow.scenes", 2, "Ceritamu belum memiliki adegan. Tambahkan percakapan atau pembuka terlebih dahulu.", "Tulis adegan");
  }
  if (scenes.length && flow.start && !ids.has(flow.start)) {
    add("script.flow.start", 2, "Adegan pembuka sudah dihapus. Pilih adegan pembuka yang masih ada.", "Pilih pembuka");
  }

  const seen = new Set(endings);
  for (const [index, scene] of scenes.entries()) {
    const name = hasModernText(scene.title) ? scene.title.trim() : "Adegan " + (index + 1);
    const push = (field: string, message: string, action = "Perbaiki adegan", label?: string) =>
      add("script.flow.scenes." + scene.id + "." + field, 2, message, action, scene.id, label);
    const type = scene.type || scene.scene_type || "chat";
    const messages = Array.isArray(scene.messages) ? scene.messages : [];
    const hasMessage = messages.some((line) => [line?.text, line?.media_url].some(hasModernText));
    const hasSceneText = [scene.text, scene.dialogue, scene.content].some(hasModernText);

    if (!hasModernText(scene.id) || seen.has(scene.id)) {
      push("id", name + " tidak dapat dibedakan dari adegan atau akhir cerita lain. Buat ulang adegan ini.");
    }
    seen.add(scene.id);
    if (["chat", "linear"].includes(type) && !hasMessage && !hasSceneText) {
      push("messages", name + " masih kosong. Tambahkan minimal satu pesan.", "Tulis pesan", "Tulis pesan");
    }
    if (scene.next && !targets.has(scene.next)) {
      push("next", name + " belum tersambung ke adegan yang tersedia. Pilih tujuan berikutnya.", "Pilih tujuan", "Adegan berikutnya");
    }
    const choices = Array.isArray(scene.choices) ? scene.choices : [];
    if (["choice", "reply_choices"].includes(type) && !choices.length) {
      push("choices", name + " belum memiliki pilihan balasan. Tambahkan pilihan dan tujuannya.", "Tambah pilihan");
    }
    for (const [i, choice] of choices.entries()) {
      const path = "choices." + i;
      const description = "Pilihan " + (i + 1) + " di " + name;
      if (!hasModernText(choice?.text)) push(path + ".text", description + " belum memiliki teks. Tulis balasan yang akan dilihat pembaca.", "Tulis pilihan", "Teks pilihan");
      if (!targets.has(choice?.to)) push(path + ".to", description + " belum memiliki tujuan. Pilih adegan atau akhir cerita.", "Pilih tujuan", "Tujuan pilihan");
    }
    if (["send_photo", "photo", "image"].includes(type) && ![scene.photo, scene.image_url].some(hasModernText)) {
      push("photo", name + " membutuhkan foto. Unggah atau pilih gambar sebelum diterbitkan.", "Pilih foto", type === "send_photo" ? "Foto yang harus dikirim" : "Foto adegan");
    }
    if (["call", "incoming_call", "facetime"].includes(type) && !hasMessage && !hasSceneText && ![scene.transcript, scene.audio_url, scene.video_url].some(hasModernText)) {
      push("transcript", name + " belum berisi dialog atau media panggilan. Isi transkrip atau tambahkan audio atau video.", "Isi transkrip", "Transkrip / balasan bila panggilan ditolak");
    }
  }

  // Detect scenes orphaned after a terminal scene (blackout or ending) so authors
  // never accidentally publish an ending that readers can never reach.
  if (scenes.length > 1) {
    const byId = new Map<string, { scene: ModernRecord; index: number }>();
    scenes.forEach((sc, idx) => {
      if (hasModernText(sc.id)) byId.set(sc.id, { scene: sc, index: idx });
    });
    const startId = hasModernText(flow?.start) && byId.has(flow.start) ? flow.start : scenes[0]?.id;
    const reachable = new Set<string>();
    const queue: string[] = startId && byId.has(startId) ? [startId] : [];
    const terminalBlockers: Array<{ id: string; index: number; name: string }> = [];
    while (queue.length > 0) {
      const id = queue.shift()!;
      if (reachable.has(id)) continue;
      const entry = byId.get(id);
      if (!entry) continue;
      reachable.add(id);
      const sc = entry.scene;
      const type = sc.type || sc.scene_type || "chat";
      if (["ending", "blackout"].includes(type)) {
        const blockerName = hasModernText(sc.title) ? sc.title.trim() : "Adegan " + (entry.index + 1);
        terminalBlockers.push({ id, index: entry.index, name: blockerName });
        continue;
      }
      const choices = Array.isArray(sc.choices) ? sc.choices : [];
      if (["choice", "reply_choices"].includes(type) || choices.length > 0) {
        for (const ch of choices) {
          if (hasModernText(ch?.to) && byId.has(ch.to) && !reachable.has(ch.to)) {
            queue.push(ch.to);
          }
        }
      } else if (hasModernText(sc.next)) {
        if (byId.has(sc.next) && !reachable.has(sc.next)) queue.push(sc.next);
      } else {
        const nextSequential = scenes[entry.index + 1];
        if (nextSequential && hasModernText(nextSequential.id) && !reachable.has(nextSequential.id)) {
          queue.push(nextSequential.id);
        }
      }
    }
    if (terminalBlockers.length > 0) {
      for (const [index, scene] of scenes.entries()) {
        if (!hasModernText(scene.id) || reachable.has(scene.id)) continue;
        const precedingBlocker = [...terminalBlockers]
          .reverse()
          .find((b) => b.index < index);
        if (!precedingBlocker) continue;
        const name = hasModernText(scene.title) ? scene.title.trim() : "Adegan " + (index + 1);
        add(
          "script.flow.scenes." + scene.id + ".unreachable",
          2,
          name + " tidak akan pernah tampil karena berada sesudah adegan penutup (" + precedingBlocker.name + "). Pindahkan sebelum " + precedingBlocker.name + " atau sambungkan dari pilihan lain.",
          "Atur urutan adegan",
          scene.id,
          "Urutan adegan",
        );
      }
    }
  }
  return out;
}

export function friendlyModernError(
  error: unknown,
  fallback = "Perubahan belum tersimpan. Drafmu tetap aman di perangkat. Coba simpan lagi.",
): string {
  const e = error as { statusCode?: number; status?: number; message?: string };
  const status = Number(e?.statusCode || e?.status || 0);
  if (status === 401) return "Sesimu berakhir. Draf di perangkat tetap aman. Masuk lagi untuk melanjutkan penyimpanan.";
  if (status === 409) return "Versi cerita di akun berubah dari perangkat lain. Pilih versi yang ingin dilanjutkan; perubahan di sini tetap aman.";
  if (status === 413) return "Isi atau berkas terlalu besar. Kecilkan media atau bagi cerita menjadi beberapa episode, lalu simpan lagi.";
  if (status === 429) return "Kamu menyimpan terlalu cepat. Tunggu sebentar, lalu coba lagi. Draf di perangkat tetap aman.";
  if (status >= 500) return "Layanan sedang kesulitan menyimpan. Draf di perangkat tetap aman. Coba lagi beberapa saat lagi.";
  if (status >= 400 && status < 500) {
    const message = formatApiErrorMessage(error);
    if (status === 403 && (isAuthorProRestrictionMessage(message) || /^(?:Akun (?:Free|gratis) hanya |[^.]+ (?:memerlukan|khusus untuk) akun Author Pro\b|Free (?:Author )?accounts\b|[^.]+ (?:requires|is exclusive to|are exclusive to) (?:an )?Author Pro\b)/i.test(message)) && !looksTechnical(message)) {
      return message;
    }
    if (status === 403) return "Akun ini belum dapat menyimpan perubahan tersebut. Periksa akses atau batas paket, lalu coba lagi.";
    if (status === 422) {
      if (!looksTechnical(message) && /^(?:Alur cerita|Pengaturan ponsel|Draf|Dokumen|Kode buka|Adegan|Pilihan|Isi minimal|Tautan|Gunakan tautan|Jumlah|Data cerita|Masih ada|Ada isian|Story|Phone|Passcode|Draft|Document|Scene|Option|Choice|Every|Opening|Invalid|Maximum|Minimum|Panel|Template|Character|Slide|Series|App|Weather|Home|Dock|Music|External|Duplicate|Select|Choose|Paste|AI|Some fields|This )\b/i.test(message)) return message;
      return "Ada isian yang perlu diperiksa. Lihat penanda pada langkah penulisan, perbaiki, lalu simpan lagi.";
    }
  }
  return fallback;
}

function looksTechnical(message: string) {
  return /\bsql\b|stack|panic|traceback|format_version|expected_revision|flow\.|choices\[|scenes\[|phone\.|doc_json|scene_id/i.test(message);
}
