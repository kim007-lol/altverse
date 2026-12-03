import { test, describe } from "node:test";
import assert from "node:assert/strict";

import {
  CLASSIC_PANEL_CATEGORIES,
  CLASSIC_SKINS,
  duplicateClassicBlock,
  resolveClassicCharacter,
  switchClassicPanelSkin,
} from "./au-classic-schema.ts";

describe("au-classic-schema", () => {
  test("provides all 13 panel categories and 54+ skins", () => {
    assert.equal(CLASSIC_PANEL_CATEGORIES.length, 13);
    assert.ok(CLASSIC_SKINS.length >= 54);
    assert.ok(CLASSIC_SKINS.some((s) => s.id === "imessage_glass"));
    assert.ok(CLASSIC_SKINS.some((s) => s.id === "creative_collage"));
    assert.ok(CLASSIC_SKINS.some((s) => s.id === "ios_lockscreen"));
    assert.ok(CLASSIC_SKINS.some((s) => s.id === "wa_status"));
    assert.ok(CLASSIC_SKINS.some((s) => s.id === "bumble_swipe"));
    assert.ok(CLASSIC_SKINS.some((s) => s.id === "google_search"));
  });

  test("resolves character live from cast and applies per-panel nickname override", () => {
    const cast = [
      {
        id: "c_jeno",
        name: "Jeno",
        handle: "leejeno",
        avatarColor: "#6366F1",
        verifiedTier: "blue" as const,
        roleColor: "#22C55E",
        roleTag: "ADMIN",
      },
    ];

    const normal = resolveClassicCharacter(cast, "c_jeno");
    assert.equal(normal.name, "Jeno");
    assert.equal(normal.handle, "leejeno");
    assert.equal(normal.verifiedTier, "blue");

    const overridden = resolveClassicCharacter(cast, "c_jeno", {
      c_jeno: "my hubby",
    });
    assert.equal(overridden.name, "my hubby");
    assert.equal(overridden.handle, "leejeno");
  });

  test("switches skin non-destructively while keeping messages and replies", () => {
    const initial = {
      id: "b1",
      type: "chat",
      appStyle: "whatsapp",
      contactName: "Minji",
      messages: [
        { sender: "Minji", text: "Jangan lupa makan ya", time: "20:00", isMe: false },
      ],
    };

    const switched = switchClassicPanelSkin(initial, "imessage_glass");
    assert.equal(switched.skin, "imessage_glass");
    assert.equal(switched.appStyle, "imessage_glass");
    assert.equal(switched.messages.length, 1);
    assert.equal(switched.messages[0].text, "Jangan lupa makan ya");
  });

  test("duplicates a block with a fresh unique ID and deep-cloned messages", () => {
    const original = {
      id: "blk_1",
      type: "chat",
      messages: [{ sender: "Ares", text: "Tunggu aku", time: "21:00", isMe: true }],
    };

    const copy = duplicateClassicBlock(original);
    assert.notEqual(copy.id, original.id);
    assert.equal(copy.messages.length, 1);
    copy.messages.push({ sender: "Laras", text: "Oke", time: "21:01", isMe: false });
    assert.equal(original.messages.length, 1);
  });
});

