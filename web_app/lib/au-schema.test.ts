/**
 * Test untuk cermin skema web.
 *
 * Dijalankan dengan test runner bawaan Node, tanpa dependency tambahan:
 *   node --test lib/au-schema.test.ts
 *
 * Yang paling penting di sini: perilaku runtime alur web harus sama dengan
 * versi Dart, dan pesan error harus sama dengan versi Go.
 */
import { test, describe } from "node:test";
import assert from "node:assert/strict";

import {
  AU_APPS,
  AU_FORMAT_VERSION,
  AU_SCENE_TYPES,
  clockToMinute,
  createFlowRuntime,
  emptyPhoneDoc,
  emptyScriptDoc,
  minuteToClock,
  normalizeCharacters,
  normalizePhoneDoc,
  normalizeScriptDoc,
  validatePhoneDoc,
  validateScriptDoc,
  validateSlug,
} from "./au-schema.ts";

describe("konstanta", () => {
  test("format version adalah 2", () => {
    assert.equal(AU_FORMAT_VERSION, 2);
  });

  test("katalog aplikasi berisi 27 aplikasi yang didukung", () => {
    const supportedApps = [
      "chat", "whatsapp", "line", "kakao", "imessage", "mail", "maps",
      "clock", "music", "notes", "phone", "camera", "photos", "social",
      "browser", "weather", "calendar", "instagram", "facetime", "bank",
      "wallet", "youtube", "tiktok", "shopee", "settings", "voice", "journal",
    ];
    assert.equal(Object.keys(AU_APPS).length, 27);
    assert.deepEqual(Object.keys(AU_APPS).sort(), supportedApps.sort());
  });

  test("tipe adegan mencakup tipe lama dan baru", () => {
    for (const t of ["chat", "tweet", "narasi", "image", "call", "ending", "choice", "photo"]) {
      assert.ok((AU_SCENE_TYPES as readonly string[]).includes(t), `missing ${t}`);
    }
  });
});

describe("konversi jam", () => {
  test("round trip", () => {
    for (const clock of ["00:00", "09:41", "16:47", "23:15", "23:59"]) {
      assert.equal(minuteToClock(clockToMinute(clock)), clock);
    }
  });

  test("menolak format aneh", () => {
    for (const bad of ["", "abc", "25:00", "12:99", "12"]) {
      assert.equal(clockToMinute(bad), 0, `${bad} should be 0`);
    }
  });
});

describe("normalizePhoneDoc", () => {
  test("menaikkan dokumen v1 datar", () => {
    const doc = normalizePhoneDoc({
      passcode: "1212",
      story_clock: "23:15",
      wallpaper_url: "assets/w.svg",
      phone_owner: "Laras",
      city: "Jakarta",
      weather_temp: "24",
      appearance: "dark",
      chat_app: "whatsapp",
      story_date: "2026-10-22",
    });
    assert.equal(doc.format_version, 2);
    assert.equal(doc.device?.passcode, "1212");
    assert.equal(doc.device?.start_minute, 1395);
    assert.deepEqual(doc.device?.wallpapers, ["assets/w.svg"]);
    assert.equal(doc.device?.owner, "Laras");
    assert.equal(doc.device?.city, "Jakarta");
    assert.equal(doc.device?.weather_temp, "24");
    assert.equal(doc.device?.appearance, "dark");
    assert.equal(doc.device?.chat_app, "whatsapp");
    assert.equal(doc.device?.start_date, "2026-10-22");
  });

  test("dokumen v2 dikembalikan apa adanya", () => {
    const v2 = { format_version: 2, device: { name: "HP Minji" } };
    const out = normalizePhoneDoc(v2);
    assert.equal(out.device?.name, "HP Minji");
  });

  test("memindahkan konten app ke apps", () => {
    const doc = normalizePhoneDoc({
      notes: [{ title: "Foto pertama" }],
      photos: [{ album: "Purnama" }],
      instagram_posts: [{ caption: "hai" }],
      x_posts: [{ text: "halo" }],
    });
    assert.ok(Array.isArray(doc.apps?.notes));
    assert.ok(Array.isArray((doc.apps?.photos as { sections?: unknown[] })?.sections));
    assert.ok(Array.isArray((doc.apps?.instagram as { posts?: unknown[] })?.posts));
    assert.ok(Array.isArray((doc.apps?.social as { posts?: unknown[] })?.posts));
  });

  test("home screen dipetakan utuh", () => {
    const doc = normalizePhoneDoc({
      home_screen: { apps: ["notes"], dock: ["phone"], widgets: ["calendar"], hidden: ["music"] },
    });
    assert.deepEqual(doc.device?.home_screen?.apps, ["notes"]);
    assert.deepEqual(doc.device?.home_screen?.dock, ["phone"]);
    assert.deepEqual(doc.device?.home_screen?.widgets, ["calendar"]);
    assert.deepEqual(doc.device?.home_screen?.hidden, ["music"]);
  });
});

describe("normalizeCharacters", () => {
  test("array dari Studio dipisah ke owner, companion, people", () => {
    const chars = normalizeCharacters([
      { id: "Laras", name: "Laras", role: "owner" },
      { id: "Ares", name: "Ares", role: "companion" },
      { id: "Dinda", name: "Dinda", role: "person" },
    ]);
    assert.equal(chars?.owner?.name, "Laras");
    assert.equal(chars?.companion?.name, "Ares");
    assert.equal(chars?.people?.length, 1);
    assert.equal(chars?.people?.[0].name, "Dinda");
    assert.equal(chars?.display?.Laras, "Laras");
  });

  test("objek v2 dipakai apa adanya", () => {
    const chars = normalizeCharacters({
      owner: { id: "Laras", name: "Laras" },
      people: [{ id: "Dinda", name: "Dinda" }],
    });
    assert.equal(chars?.owner?.id, "Laras");
    assert.equal(chars?.people?.length, 1);
  });

  test("input tidak masuk akal tidak meledak", () => {
    assert.equal(normalizeCharacters(null), undefined);
    assert.equal(normalizeCharacters("x"), undefined);
    assert.equal(normalizeCharacters(42), undefined);
  });
});

describe("normalizeScriptDoc", () => {
  test("checkpoint lama dipertahankan", () => {
    const doc = normalizeScriptDoc({
      checkpoints: [
        { id: 1, title: "CP1", scenes: [{ id: "s1", type: "chat" }] },
        { id: 2, title: "CP2", scenes: [{ id: "s2", type: "call" }] },
      ],
    });
    assert.equal(doc.format_version, 2);
    assert.equal(doc.checkpoints?.length, 2);
    assert.equal(doc.checkpoints?.[0].title, "CP1");
    assert.equal(doc.checkpoints?.[0].scenes?.[0].type, "chat");
  });

  test("flow dengan ending dan pilihan dipetakan", () => {
    const doc = normalizeScriptDoc({
      flow: {
        start: "home",
        scenes: [
          {
            id: "home",
            type: "choice",
            choices: [{ text: "jemput", to: "remember", point: 2 }],
          },
          { id: "remember", type: "call" },
        ],
        endings: { good: { title: "Bagus", lines: [["Minji", "iya"]] } },
        ending_threshold: 2,
      },
    });
    assert.equal(doc.flow?.start, "home");
    assert.equal(doc.flow?.scenes?.length, 2);
    assert.equal(doc.flow?.scenes?.[0].choices?.[0].to, "remember");
    assert.equal(doc.flow?.scenes?.[0].choices?.[0].point, 2);
    assert.equal(doc.flow?.endings?.good.title, "Bagus");
    assert.deepEqual(doc.flow?.endings?.good.lines, [["Minji", "iya"]]);
    assert.equal(doc.flow?.ending_threshold, 2);
  });
});

describe("validatePhoneDoc", () => {
  test("dokumen kosong sah", () => {
    assert.deepEqual(validatePhoneDoc(emptyPhoneDoc()), []);
  });

  test("kode buka bukan angka", () => {
    const doc = emptyPhoneDoc();
    doc.device!.passcode = "abcd";
    assert.ok(validatePhoneDoc(doc).includes("Kode buka hanya boleh berisi angka."));
  });

  test("kode buka terlalu pendek", () => {
    const doc = emptyPhoneDoc();
    doc.device!.passcode = "12";
    assert.ok(validatePhoneDoc(doc).includes("Kode buka harus 4 sampai 8 digit."));
  });

  test("jam di luar rentang", () => {
    const doc = emptyPhoneDoc();
    doc.device!.start_minute = 1500;
    assert.ok(validatePhoneDoc(doc).includes("Jam mulai cerita harus antara 00:00 dan 23:59."));
  });

  test("aplikasi tidak dikenal di layar utama", () => {
    const doc = emptyPhoneDoc();
    doc.device!.home_screen = { apps: ["teleport"] };
    assert.ok(
      validatePhoneDoc(doc).some((e) => e.includes("belum didukung di layar utama")),
    );
  });

  test("bingkai tidak dikenal", () => {
    const doc = emptyPhoneDoc();
    doc.device!.frame = "nokia";
    assert.ok(validatePhoneDoc(doc).includes("Jenis bingkai ponsel tidak dikenal."));
  });
});

describe("validateScriptDoc", () => {
  test("dokumen kosong sah", () => {
    assert.deepEqual(validateScriptDoc(emptyScriptDoc()), []);
  });

  test("alur lengkap sah", () => {
    const doc = normalizeScriptDoc({
      flow: {
        start: "a",
        scenes: [
          { id: "a", type: "choice", choices: [{ text: "x", to: "b" }] },
          { id: "b", type: "call", next: "c" },
          { id: "c", type: "ending" },
        ],
      },
    });
    assert.deepEqual(validateScriptDoc(doc), []);
  });

  test("target next menggantung", () => {
    const doc = normalizeScriptDoc({
      flow: {
        start: "a",
        scenes: [
          { id: "a", type: "call", next: "ghost" },
        ],
      },
    });
    assert.ok(
      validateScriptDoc(doc).some((e) => e.includes("yang tidak ada")),
    );
  });

  test("target pilihan menggantung", () => {
    const doc = normalizeScriptDoc({
      flow: {
        start: "a",
        scenes: [
          { id: "a", type: "choice", choices: [{ text: "x", to: "ghost" }] },
        ],
      },
    });
    assert.ok(
      validateScriptDoc(doc).some((e) => e.includes("mengarah ke adegan yang tidak ada")),
    );
  });

  test("id adegan duplikat", () => {
    const doc = normalizeScriptDoc({
      flow: {
        start: "a",
        scenes: [
          { id: "a", type: "chat" },
          { id: "a", type: "chat" },
        ],
      },
    });
    assert.ok(validateScriptDoc(doc).some((e) => e.includes("dipakai dua kali")));
  });

  test("adegan pembuka tidak ditemukan", () => {
    const doc = normalizeScriptDoc({
      flow: { start: "nope", scenes: [{ id: "a", type: "chat" }] },
    });
    assert.ok(
      validateScriptDoc(doc).some((e) => e.includes("tidak ditemukan")),
    );
  });

  test("adegan pilihan tanpa pilihan", () => {
    const doc = normalizeScriptDoc({
      flow: { start: "a", scenes: [{ id: "a", type: "choice" }] },
    });
    assert.ok(
      validateScriptDoc(doc).some((e) => e.includes("minimal satu pilihan")),
    );
  });

  test("adegan ending tidak butuh next maupun pilihan", () => {
    const doc = normalizeScriptDoc({
      flow: { start: "a", scenes: [{ id: "a", type: "ending" }] },
    });
    assert.deepEqual(validateScriptDoc(doc), []);
  });

  test("checkpoint lama tetap sah", () => {
    const doc = normalizeScriptDoc({
      checkpoints: [{ id: 1, title: "CP1", scenes: [{ id: "s1", type: "chat" }] }],
    });
    assert.deepEqual(validateScriptDoc(doc), []);
  });
});

describe("validateSlug", () => {
  test("slug sah", () => {
    for (const s of ["kota-lama", "au-2026", "a", "sebelum-kota-ini-lupa"]) {
      assert.equal(validateSlug(s), null, `${s} should be valid`);
    }
  });

  test("slug tidak sah", () => {
    for (const s of ["", "Kota-Lama", "kota lama", "kota_lama", "-kota", "kota-", "a--b"]) {
      assert.notEqual(validateSlug(s), null, `${s} should be invalid`);
    }
  });

  test("slug terlalu panjang", () => {
    assert.notEqual(validateSlug("a".repeat(64)), null);
  });
});

describe("createFlowRuntime", () => {
  test("mulai di adegan yang dideklarasikan", () => {
    const rt = createFlowRuntime({
      format_version: 2,
      flow: {
        start: "a",
        scenes: [
          { id: "a", type: "chat" },
          { id: "b", type: "photo" },
        ],
      },
    });
    assert.equal(rt.current.id, "a");
    assert.equal(rt.usesLegacyCheckpoints, false);
  });

  test("mengikuti pilihan ke target", () => {
    const rt = createFlowRuntime({
      format_version: 2,
      flow: {
        start: "a",
        scenes: [
          { id: "a", type: "choice", choices: [{ text: "x", to: "b" }] },
          { id: "b", type: "photo" },
        ],
      },
    });
    rt.choose(0);
    assert.equal(rt.current.id, "b");
  });

  test("mengakumulasi poin", () => {
    const rt = createFlowRuntime({
      format_version: 2,
      flow: {
        start: "a",
        scenes: [
          { id: "a", type: "choice", choices: [{ text: "x", to: "b", point: 3 }] },
          { id: "b", type: "photo" },
        ],
      },
    });
    rt.choose(0);
    assert.equal(rt.points, 3);
  });

  test("advance mengikuti next", () => {
    const rt = createFlowRuntime({
      format_version: 2,
      flow: {
        start: "a",
        scenes: [
          { id: "a", type: "chat", next: "b" },
          { id: "b", type: "photo" },
        ],
      },
    });
    rt.advance();
    assert.equal(rt.current.id, "b");
  });

  test("menyelesaikan ending saat ambang tercapai", () => {
    const rt = createFlowRuntime({
      format_version: 2,
      flow: {
        start: "a",
        scenes: [
          { id: "a", type: "choice", choices: [{ text: "x", to: "a", point: 10 }] },
        ],
        endings: { good: { title: "Bagus" } },
        ending_threshold: 10,
      },
    });
    rt.choose(0);
    assert.equal(rt.resolvedEnding?.title, "Bagus");
  });

  test("adegan ending menandai selesai", () => {
    const rt = createFlowRuntime({
      format_version: 2,
      flow: {
        start: "a",
        scenes: [{ id: "a", type: "chat", next: "end" }, { id: "end", type: "ending", text: "Tamat" }],
      },
    });
    rt.advance();
    assert.equal(rt.isFinished, true);
  });

  test("jatuh ke checkpoint lama bila tidak ada flow", () => {
    const rt = createFlowRuntime({
      checkpoints: [{ id: 1, scenes: [{ id: "s1", type: "chat" }] }],
    });
    assert.equal(rt.usesLegacyCheckpoints, true);
    assert.equal(rt.checkpoints.length, 1);
  });

  test("pilihan indeks salah diabaikan", () => {
    const rt = createFlowRuntime({
      format_version: 2,
      flow: {
        start: "a",
        scenes: [{ id: "a", type: "choice", choices: [{ text: "x", to: "a" }] }],
      },
    });
    rt.choose(99);
    assert.equal(rt.points, 0);
    assert.equal(rt.current.id, "a");
  });
});
