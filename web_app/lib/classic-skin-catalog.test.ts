import { describe, test } from "node:test";
import assert from "node:assert/strict";

import {
  CLASSIC_SKIN_CATEGORIES,
  classicSkinFallback,
  filterClassicSkinCatalog,
  groupClassicSkinsByApp,
} from "./classic-skin-catalog.ts";

describe("classic-skin-catalog app grouping & bilingual search", () => {
  test("every skin in classicSkinFallback appears in at least one app group", () => {
    const groups = groupClassicSkinsByApp();
    assert.ok(groups.length >= 6);

    const groupedKeys = new Set<string>();
    for (const group of groups) {
      for (const item of group.items) {
        groupedKeys.add(`${item.mode}:${item.id}`);
      }
    }

    for (const opt of classicSkinFallback) {
      assert.ok(
        groupedKeys.has(`${opt.mode}:${opt.id}`),
        `Expected skin ${opt.mode}:${opt.id} to appear in an app group`,
      );
    }
  });

  test("Quick Start group includes multi-image upload card and core slide shortcuts", () => {
    const groups = groupClassicSkinsByApp();
    const quick = groups.find((g) => g.id === "quick");
    assert.ok(quick, "Expected quick start group");
    assert.ok(quick.items.length >= 10);
    assert.ok(quick.items.some((i) => i.supportsMultiImage && i.id === "upload_image"));
    assert.ok(quick.items.some((i) => i.id === "whatsapp"));
    assert.ok(quick.items.some((i) => i.id === "paper"));
  });

  test("bilingual Indonesian and English search finds relevant skins accurately", () => {
    const cases: Array<{ query: string; locale: "id" | "en"; expectId: string }> = [
      { query: "telepon", locale: "id", expectId: "ios_audio" },
      { query: "call", locale: "en", expectId: "ios_audio" },
      { query: "whatsapp", locale: "id", expectId: "whatsapp" },
      { query: "narasi", locale: "id", expectId: "paper" },
      { query: "notes", locale: "en", expectId: "light" },
      { query: "email", locale: "id", expectId: "gmail_thread" },
      { query: "discord", locale: "en", expectId: "discord" },
      { query: "story", locale: "en", expectId: "ig_story" },
      { query: "status", locale: "id", expectId: "wa_status" },
      { query: "bumble", locale: "en", expectId: "bumble_swipe" },
      { query: "match", locale: "id", expectId: "bumble_match" },
      { query: "beranda", locale: "id", expectId: "x_home" },
      { query: "google", locale: "en", expectId: "google_search" },
      { query: "lockscreen", locale: "id", expectId: "ios_lockscreen" },
      { query: "kerja", locale: "id", expectId: "teams_work_chat" },
    ];

    for (const c of cases) {
      const results = filterClassicSkinCatalog(c.query, c.locale);
      assert.ok(
        results.some((r) => r.id === c.expectId),
        `Expected query "${c.query}" (${c.locale}) to match "${c.expectId}"`,
      );
    }

    // Non-matching query returns empty array cleanly
    assert.equal(filterClassicSkinCatalog("zzzz_nonexistent_skin_999", "id").length, 0);
  });

  test("category filtering isolates skins and covers all Fase 2 skins including Bumble and Google Search", () => {
    const callWork = filterClassicSkinCatalog("", "id", "call_work");
    assert.ok(callWork.length >= 5);
    assert.ok(callWork.every((item) => item.category === "call_work"));

    const groups = groupClassicSkinsByApp();
    const waGroup = groups.find((g) => g.id === "whatsapp");
    const bumbleGroup = groups.find((g) => g.id === "bumble");
    const xGroup = groups.find((g) => g.id === "x");
    const narOther = groups.find((g) => g.id === "narration_other");

    assert.ok(waGroup?.items.some((i) => i.id === "wa_status"));
    assert.ok(bumbleGroup?.items.some((i) => i.id === "bumble_swipe"));
    assert.ok(bumbleGroup?.items.some((i) => i.id === "bumble_match"));
    assert.ok(bumbleGroup?.items.some((i) => i.id === "bumble_chat"));
    assert.ok(xGroup?.items.some((i) => i.id === "x_dm"));
    assert.ok(xGroup?.items.some((i) => i.id === "x_dm_inbox"));
    assert.ok(xGroup?.items.some((i) => i.id === "x_home"));
    assert.ok(narOther?.items.some((i) => i.id === "google_search"));

    // Categories include all 8 expected tabs (including Bumble)
    assert.equal(CLASSIC_SKIN_CATEGORIES.length, 8);
  });
});
