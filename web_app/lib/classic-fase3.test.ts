import { describe, it } from "node:test";
import assert from "node:assert/strict";
import {
  CLASSIC_NARRATION_SKINS,
  CLASSIC_CALL_SKINS,
  normalizeNarrationSkin,
  normalizeCallSkin,
  extractNarrationDoc,
  extractLockscreenDoc,
  extractCallDoc,
  createStarterNarrationPanel,
  createStarterLockscreenPanel,
  createStarterCallPanel,
  upsertLockscreenNotification,
  reorderLockscreenNotification,
} from "./classic-fase3-logic.ts";
import { type ClassicCastMember } from "./classic-studio-logic.ts";

const cast: ClassicCastMember[] = [
  { char_key: "c1", display_name: "Jeno", handle: "jnlee", role_tag: "MOD", role_color: "#38BDF8" },
  { char_key: "c2", display_name: "Jaemin", handle: "na_jaem", role_tag: "VIP", role_color: "#F472B6" },
];

describe("Fase 3 Narration, Lockscreen & Call Logic", () => {
  it("normalizes all 8 narration paper skins and resolves aliases/banned skins", () => {
    assert.equal(CLASSIC_NARRATION_SKINS.length, 8);
    assert.equal(normalizeNarrationSkin("notes_light"), "light");
    assert.equal(normalizeNarrationSkin("notes_dark"), "dark");
    assert.equal(normalizeNarrationSkin("novel_paper"), "paper");
    assert.equal(normalizeNarrationSkin("photo_canvas"), "creative_bg");
    assert.equal(normalizeNarrationSkin("ktp"), "paper");
  });

  it("caps lockscreen notifications at 8 and supports drag/move reordering", () => {
    const starter = createStarterLockscreenPanel(cast, "4:5");
    assert.equal(extractLockscreenDoc(starter.doc_json).notifications.length, 1);
    let doc = { ...starter.doc_json, notifications: [] };
    for (let i = 0; i < 12; i++) {
      doc = upsertLockscreenNotification(doc, {
        id: `n_${i}`,
        app: "imessage",
        senderId: i % 2 === 0 ? "c1" : "c2",
        text: `Notif ${i}`,
        time: `${i}m`,
      });
    }
    const parsed = extractLockscreenDoc(doc);
    assert.equal(parsed.notifications.length, 8);
    assert.equal(parsed.notifications[0].id, "n_0");

    const reordered = reorderLockscreenNotification(doc, 0, 2);
    const parsedReordered = extractLockscreenDoc(reordered);
    assert.equal(parsedReordered.notifications[2].id, "n_0");
  });

  it("normalizes call skins and caps group call cast participants at 6", () => {
    assert.equal(CLASSIC_CALL_SKINS.length, 4);
    assert.equal(normalizeCallSkin("group_call"), "group_facetime");
    assert.equal(normalizeCallSkin("bank_transfer"), "ios_audio");

    const callPanel = createStarterCallPanel(cast, "group_facetime", "4:5");
    callPanel.doc_json.participantKeys = ["a", "b", "c", "d", "e", "f", "g", "h"];
    const extracted = extractCallDoc(callPanel.doc_json);
    assert.equal(extracted.participantKeys.length, 6);
  });

  it("extracts narration typography controls and strips unsafe photo URLs", () => {
    const nar = createStarterNarrationPanel("ruled_paper", "4:5");
    nar.doc_json.fontStyle = "serif";
    nar.doc_json.fontSize = "lg";
    nar.doc_json.textAlign = "left";
    nar.doc_json.highlightColor = "yellow";
    nar.doc_json.photos = ["/api/images/classic/ok.jpg", "javascript:alert(1)"];
    const parsed = extractNarrationDoc(nar.doc_json);
    assert.equal(parsed.fontStyle, "serif");
    assert.equal(parsed.fontSizePx, 20);
    assert.equal(parsed.textAlign, "left");
    assert.deepEqual(parsed.photos, ["/api/images/classic/ok.jpg"]);
  });
});
