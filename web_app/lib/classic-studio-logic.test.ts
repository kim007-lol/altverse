import { describe, test } from "node:test";
import assert from "node:assert/strict";

import {
  STATUS_BAR_PRESETS,
  computeGroupedBubbleShapes,
  createClassicUndoHistory,
  duplicateClassicPanel,
  findDirtyPanels,
  parseOutlineDialogueLines,
  resolvePanelParticipant,
  splitMessagesToNewSlide,
  type ClassicCastMember,
  type ClassicPanelRecord,
} from "./classic-studio-logic.ts";

const SAMPLE_CAST: ClassicCastMember[] = [
  {
    char_key: "c_haechan",
    display_name: "Haechan",
    handle: "fullsun",
    avatar_url: "avatars/hc.png",
    avatar_color: "#F59E0B",
    verified_tier: "blue",
  },
  {
    char_key: "c_mark",
    display_name: "Mark",
    handle: "onyourm__ark",
    avatar_color: "#10B981",
    verified_tier: "none",
  },
];

describe("Fase 1: Chat Studio logic & iFake-grade composer rules", () => {
  test("resolvePanelParticipant applies Live Cast + per-panel nickname override & sanitizes avatar", () => {
    const resolved = resolvePanelParticipant(SAMPLE_CAST, "c_haechan", {
      c_haechan: "Ayang (Perpus)",
    });
    assert.equal(resolved.display_name, "Ayang (Perpus)");
    assert.equal(resolved.handle, "fullsun");
    assert.equal(resolved.avatar_url, "/api/images/avatars/hc.png");

    const xssCast: ClassicCastMember[] = [
      {
        char_key: "c_bad",
        display_name: "Evil",
        avatar_url: "data:image/svg+xml,<svg onload=alert(1)>",
      },
    ];
    assert.equal(resolvePanelParticipant(xssCast, "c_bad").avatar_url, "");
  });

  test("computeGroupedBubbleShapes puts curved tail ONLY on last bubble of consecutive burst", () => {
    const shapes = computeGroupedBubbleShapes([
      { id: "1", senderId: "c_haechan", text: "Halo", isMe: false, time: "21:00" },
      { id: "2", senderId: "c_haechan", text: "Sudah makan?", isMe: false, time: "21:00" },
      { id: "3", senderId: "me", text: "Belum nih", isMe: true, time: "21:01" },
    ]);

    assert.equal(shapes[0].isFirstInBurst, true);
    assert.equal(shapes[0].isLastInBurst, false);
    assert.equal(shapes[0].showTail, false);

    assert.equal(shapes[1].isFirstInBurst, false);
    assert.equal(shapes[1].isLastInBurst, true);
    assert.equal(shapes[1].showTail, true);

    assert.equal(shapes[2].isFirstInBurst, true);
    assert.equal(shapes[2].isLastInBurst, true);
    assert.equal(shapes[2].showTail, true);
  });

  test("splitMessagesToNewSlide carries skin, theme, aspectRatio, statusBar, overrides, and optional context", () => {
    const panel: ClassicPanelRecord = {
      id: 11,
      client_uid: "uid_1",
      sort_order: 1,
      mode: "chat",
      skin: "whatsapp",
      theme: "dark",
      aspect_ratio: "4:5",
      doc_json: {
        contactId: "c_haechan",
        isGroup: false,
        statusBar: STATUS_BAR_PRESETS.malam_2115,
        participantNameOverrides: { c_haechan: "Haikal" },
        messages: [
          { id: "m1", senderId: "c_haechan", text: "Line 1", isMe: false, time: "21:10" },
          { id: "m2", senderId: "me", text: "Line 2", isMe: true, time: "21:11" },
          { id: "m3", senderId: "c_haechan", text: "Line 3", isMe: false, time: "21:12" },
          { id: "m4", senderId: "me", text: "Line 4", isMe: true, time: "21:13" },
        ],
      },
    };

    const { currentUpdated, nextSlide } = splitMessagesToNewSlide(panel, 2, {
      carryLastContext: true,
    });

    assert.equal(currentUpdated.doc_json.messages?.length, 2);
    assert.equal(nextSlide.skin, "whatsapp");
    assert.equal(nextSlide.theme, "dark");
    assert.equal(nextSlide.aspect_ratio, "4:5");
    assert.equal(nextSlide.doc_json.contactId, "c_haechan");
    assert.equal(nextSlide.doc_json.participantNameOverrides?.c_haechan, "Haikal");
    // 2 remaining messages + 1 carried context message from split point
    assert.equal(nextSlide.doc_json.messages?.length, 3);
    assert.equal(nextSlide.doc_json.messages?.[0].text, "Line 2");
    assert.equal(nextSlide.doc_json.messages?.[1].text, "Line 3");
    assert.notEqual(nextSlide.client_uid, panel.client_uid);
  });

  test("parseOutlineDialogueLines converts raw outline into multi-slide chat bursts mapped to Cast", () => {
    const script = [
      "Haechan: Kamu di mana?",
      "Kamu: Lagi di minimarket depan.",
      "Mark: Titip kopi dingin dong.",
      "Haechan: Sekalian roti ya.",
      "Kamu: Siap, otw balik.",
    ].join("\n");

    const slides = parseOutlineDialogueLines(script, SAMPLE_CAST, {
      messagesPerSlide: 3,
      defaultSkin: "imessage_glass",
      aspectRatio: "4:5",
    });

    assert.equal(slides.length, 2);
    assert.equal(slides[0].doc_json.messages?.length, 3);
    assert.equal(slides[1].doc_json.messages?.length, 2);
    assert.equal(slides[0].doc_json.messages?.[0].senderId, "c_haechan");
    assert.equal(slides[0].doc_json.messages?.[1].isMe, true);
    assert.equal(slides[0].doc_json.messages?.[2].senderId, "c_mark");
    assert.equal(slides[0].doc_json.isGroup, true);
  });

  test("25+ step undo/redo stack preserves immutability & dirty panel filter skips up-to-date renders", () => {
    let history = createClassicUndoHistory<ClassicPanelRecord[]>([], 25);
    for (let i = 1; i <= 30; i++) {
      history = history.push([
        {
          id: i,
          client_uid: `u_${i}`,
          sort_order: 1,
          mode: "chat",
          skin: "imessage_glass",
          theme: "light",
          aspect_ratio: "4:5",
          doc_json: { messages: [] },
        },
      ]);
    }
    assert.ok(history.past.length <= 25);
    assert.equal(history.present[0].id, 30);

    history = history.undo();
    assert.equal(history.present[0].id, 29);
    history = history.redo();
    assert.equal(history.present[0].id, 30);

    const panels: ClassicPanelRecord[] = [
      {
        id: 1,
        client_uid: "a",
        sort_order: 1,
        mode: "chat",
        skin: "whatsapp",
        theme: "light",
        aspect_ratio: "4:5",
        doc_hash: "same",
        rendered_hash: "same",
        needs_rerender: false,
        rendered_image_url: "classic/a.webp",
        doc_json: { messages: [] },
      },
      {
        id: 2,
        client_uid: "b",
        sort_order: 2,
        mode: "chat",
        skin: "whatsapp",
        theme: "light",
        aspect_ratio: "4:5",
        doc_hash: "new_hash",
        rendered_hash: "old_hash",
        needs_rerender: true,
        doc_json: { messages: [] },
      },
    ];
    const dirty = findDirtyPanels(panels);
    assert.equal(dirty.length, 1);
    assert.equal(dirty[0].client_uid, "b");

    const dup = duplicateClassicPanel(panels[0]);
    assert.notEqual(dup.client_uid, panels[0].client_uid);
    assert.equal(dup.needs_rerender, true);
    assert.equal(dup.rendered_image_url, undefined);
  });
});

