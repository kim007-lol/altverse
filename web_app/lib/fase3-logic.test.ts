import test from "node:test";
import assert from "node:assert/strict";
import {
  CLASSIC_BACKUP_MAX_BYTES,
  CLASSIC_OUTLINE_MAX_ITEMS,
  buildScriptSkeletonFromOutline,
  computeOutlineProgress,
  filterSeriesByUniverseAndStatus,
  mergeModernCharactersFromImport,
  normalizeOutlineItems,
  validateAndParseClassicBackupJson,
  validatePenName,
} from "./fase3-logic.ts";

test("normalizeOutlineItems caps at 30 items and sanitizes fields", () => {
  const raw = Array.from({ length: 35 }, (_, i) => ({
    id: i === 0 ? "dup" : i === 1 ? "dup" : `scene_${i}`,
    title: `Scene ${i + 1}`,
    summary: `Summary ${i + 1}`,
    target_skin: i % 2 === 0 ? "whatsapp" : "paper",
    done: i < 5,
  }));

  const normalized = normalizeOutlineItems(raw);
  assert.equal(normalized.length, CLASSIC_OUTLINE_MAX_ITEMS);
  assert.notEqual(normalized[0].id, normalized[1].id);
  assert.equal(normalized[0].done, true);
  assert.equal(normalized[5].done, false);
  assert.deepEqual(normalizeOutlineItems("invalid"), []);
});

test("computeOutlineProgress calculates done, total, and percentage", () => {
  assert.deepEqual(computeOutlineProgress([]), { done: 0, total: 0, percent: 0 });
  const res = computeOutlineProgress([
    { id: "1", title: "A", summary: "", target_skin: "whatsapp", done: true },
    { id: "2", title: "B", summary: "", target_skin: "paper", done: false },
    { id: "3", title: "C", summary: "", target_skin: "ig_dm", done: true },
  ]);
  assert.deepEqual(res, { done: 2, total: 3, percent: 67 });
});

test("buildScriptSkeletonFromOutline generates structured blocks using cast names", () => {
  const cast = [
    { char_key: "c1", display_name: "Kalu", is_protagonist: true },
    { char_key: "c2", display_name: "Aru", is_protagonist: false },
  ];
  const items = [
    {
      id: "o1",
      title: "Hujan di Lobi",
      summary: "Kalu menunggu hujan reda.",
      target_skin: "paper",
      done: false,
    },
    {
      id: "o2",
      title: "Chat Mendadak",
      summary: "Aru menawarkan payung.",
      target_skin: "whatsapp",
      done: true,
    },
  ];
  const script = buildScriptSkeletonFromOutline(items, cast, "id");
  assert.ok(script.includes("[narasi]"));
  assert.ok(script.includes("Hujan di Lobi: Kalu menunggu hujan reda."));
  assert.ok(script.includes("---"));
  assert.ok(script.includes("[chat:whatsapp]"));
  assert.ok(script.includes("Aru:"));
  assert.ok(script.includes("Kalu:"));
});

test("validatePenName enforces 120 character limit", () => {
  assert.equal(validatePenName("  Raka Senja  ").valid, true);
  assert.equal(validatePenName("  Raka Senja  ").value, "Raka Senja");
  assert.equal(validatePenName("a".repeat(120)).valid, true);
  assert.equal(validatePenName("a".repeat(121)).valid, false);
});

test("filterSeriesByUniverseAndStatus filters accurately", () => {
  const series = [
    { id: 1, universe_id: 10, status: "published" },
    { id: 2, universe_id: 10, status: "draft" },
    { id: 3, universe_id: null, status: "published" },
    { id: 4, universe_id: 20, status: "draft" },
  ];
  assert.equal(filterSeriesByUniverseAndStatus(series, 10, "all").length, 2);
  assert.equal(filterSeriesByUniverseAndStatus(series, 10, "published").length, 1);
  assert.equal(filterSeriesByUniverseAndStatus(series, "none", "all").length, 1);
  assert.equal(filterSeriesByUniverseAndStatus(series, "all", "draft").length, 2);
});

test("mergeModernCharactersFromImport preserves existing IDs and maps imported fields", () => {
  const existing = [
    { id: "c_kalu", name: "Kalu", role: "owner", avatar: "old.png" },
  ];
  const incoming = [
    { id: "c_kalu", name: "Kalu Overwrite Attempt", is_owner: true, avatar_url: "new.png" },
    { id: "c_aru", name: "Aru", handle: "@aru_p", avatar_url: "aru.png", is_owner: true },
  ];
  const merged = mergeModernCharactersFromImport(existing, incoming);
  assert.equal(merged.length, 2);
  assert.equal(merged[0].name, "Kalu");
  assert.equal(merged[0].avatar, "old.png");
  assert.equal(merged[1].id, "c_aru");
  assert.equal(merged[1].role, "person");
  assert.equal(merged[1].avatar, "aru.png");
  assert.equal(merged[1].handle, "aru_p");
});

test("validateAndParseClassicBackupJson validates size, JSON, version, and envelope", () => {
  const tooBig = validateAndParseClassicBackupJson("{}", CLASSIC_BACKUP_MAX_BYTES + 1);
  assert.equal(tooBig.ok, false);
  if (!tooBig.ok) assert.equal(tooBig.errorCode, "too_large");

  const badJson = validateAndParseClassicBackupJson("{broken");
  assert.equal(badJson.ok, false);
  if (!badJson.ok) assert.equal(badJson.errorCode, "invalid_json");

  const badVer = validateAndParseClassicBackupJson(JSON.stringify({ backup_version: 2, panels: [] }));
  assert.equal(badVer.ok, false);
  if (!badVer.ok) assert.equal(badVer.errorCode, "unsupported_version");

  const validEnvelope = validateAndParseClassicBackupJson(
    JSON.stringify({
      filename: "test.altverse.json",
      backup: {
        backup_version: 1,
        exported_at: "2026-12-03T00:00:00Z",
        series_title: "Senja Kampus",
        episode_title: "Episode 1",
        episode_number: 1,
        classic_aspect_ratio: "4:5",
        characters: [{ char_key: "c1", display_name: "Kalu" }],
        panels: [{ mode: "chat", skin: "whatsapp", doc_json: {} }],
      },
    }),
  );
  assert.equal(validEnvelope.ok, true);
  if (validEnvelope.ok) {
    assert.equal(validEnvelope.summary.panelCount, 1);
    assert.equal(validEnvelope.summary.characterCount, 1);
    assert.equal(validEnvelope.summary.seriesTitle, "Senja Kampus");
  }
});
