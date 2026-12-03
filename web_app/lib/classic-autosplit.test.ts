import test from "node:test";
import assert from "node:assert/strict";
import {
  autoSplitChatMessages,
  autoSplitNarrationText,
  buildPdfBytesFromJpegs,
  CHAT_BUBBLE_COLOR_PRESETS,
  chunkSlidesForX,
  CLASSIC_QUICK_SLIDE_CARDS,
  getReadableTextOnHex,
  parseQuickScriptToPanels,
  sanitizeHexColor,
} from "./classic-autosplit.ts";
import {
  resolveContactAliasesForViewer,
  type ClassicCastMember,
  type ClassicChatMessage,
} from "./classic-studio-logic.ts";

const SAMPLE_CAST: ClassicCastMember[] = [
  {
    char_key: "c_kalu",
    display_name: "Kalu",
    full_name: "Kaluna Anwesha",
    handle: "kanwesha",
    gender: "female",
    default_theme: "light",
    is_protagonist: true,
    contact_aliases: { c_aru: "Bu Kaluna A." },
  },
  {
    char_key: "c_aru",
    display_name: "Aru",
    full_name: "Arunika Pratama",
    handle: "arunika",
    gender: "male",
    default_theme: "dark",
    is_protagonist: false,
    contact_aliases: { c_kalu: "Aru Kampus" },
  },
];

test("resolveContactAliasesForViewer builds participantNameOverrides for active POV", () => {
  const overrides = resolveContactAliasesForViewer(SAMPLE_CAST, "c_kalu");
  assert.deepEqual(overrides, { c_aru: "Aru Kampus" });
  const aruOverrides = resolveContactAliasesForViewer(SAMPLE_CAST, "c_aru");
  assert.deepEqual(aruOverrides, { c_kalu: "Bu Kaluna A." });
});

test("autoSplitChatMessages supports repeat_last, divider, and none carry-over modes", () => {
  const msgs: ClassicChatMessage[] = Array.from({ length: 14 }, (_, idx) => ({
    id: `m_${idx + 1}`,
    kind: "text",
    senderId: idx % 2 === 0 ? "c_aru" : "c_kalu",
    sender: idx % 2 === 0 ? "Aru" : "Kalu",
    text: `Pesan ke-${idx + 1} yang cukup panjang supaya otomatis terpecah jadi beberapa slide rapi.`,
    time: "21:15",
    isMe: idx % 2 === 1,
  }));

  const repeatChunks = autoSplitChatMessages(msgs, {
    aspectRatio: "4:5",
    carryOverMode: "repeat_last",
  });
  assert.ok(repeatChunks.length >= 2, "expected multiple slides");
  const lastOfFirst = repeatChunks[0][repeatChunks[0].length - 1];
  assert.ok(
    repeatChunks[1].some((m) => m.text === lastOfFirst.text),
    "repeat_last should carry previous bubble into continuation slide",
  );

  const dividerChunks = autoSplitChatMessages(msgs, {
    aspectRatio: "4:5",
    carryOverMode: "divider",
  });
  assert.ok(dividerChunks.length >= 2);
  assert.equal(dividerChunks[1][0].kind, "separator");
  assert.equal(dividerChunks[1][0].text, "Lanjutan percakapan");

  const noneChunks = autoSplitChatMessages(msgs, {
    aspectRatio: "4:5",
    carryOverMode: "none",
  });
  assert.ok(noneChunks.length >= 2);
  const totalNone = noneChunks.reduce((sum, c) => sum + c.length, 0);
  assert.equal(totalNone, msgs.length);
});

test("autoSplitNarrationText splits long prose cleanly and preserves cursor position", () => {
  const para1 = "Malam itu hujan turun sejak sore dan kampus terasa sepi. ".repeat(7);
  const para2 = "Di layar laptop, jam menunjukkan pukul 22.41 ketika ponselnya bergetar. ".repeat(7);
  const full = `${para1.trim()}\n\n${para2.trim()}`;
  const cursorOffset = full.indexOf("22.41") + 3;

  const result = autoSplitNarrationText(full, {
    aspectRatio: "4:5",
    maxCharsPerSlide: 320,
    cursorOffset,
  });
  assert.ok(result.pages.length >= 2);
  assert.ok(result.cursorPageIndex >= 1);
  assert.ok(
    result.cursorOffsetInPage >= 0 &&
      result.cursorOffsetInPage <= result.pages[result.cursorPageIndex].length,
  );
});

test("parseQuickScriptToPanels turns mixed narration + dialogue into slides with POV & aliases", () => {
  const script = [
    "[narasi]",
    "Malam itu lampu lorong fakultas sudah dimatikan setengah.",
    "",
    "[chat]",
    "Aru: kamu masih di kampus?",
    "Kalu: masih, lagi ngoreksi UTS",
    "Aru: ya ampun kal, udah malem banget",
  ].join("\n");

  const panels = parseQuickScriptToPanels(script, {
    cast: SAMPLE_CAST,
    aspectRatio: "4:5",
    chatSkin: "whatsapp",
    carryOverMode: "repeat_last",
  });
  assert.equal(panels.length, 2);
  assert.equal(panels[0].mode, "narration");
  assert.equal(panels[1].mode, "chat");
  assert.equal(panels[1].skin, "whatsapp");
  assert.equal(panels[1].doc_json.participantNameOverrides?.c_aru, "Aru Kampus");
  const msgs = panels[1].doc_json.messages ?? [];
  assert.equal(msgs.length, 3);
  assert.equal(msgs[0].isMe, false);
  assert.equal(msgs[1].isMe, true);
});

test("chunkSlidesForX groups into posts of 4 and PDF builder emits valid header & EOF", () => {
  const groups = chunkSlidesForX([1, 2, 3, 4, 5, 6, 7, 8, 9], 4);
  assert.deepEqual(groups, [[1, 2, 3, 4], [5, 6, 7, 8], [9]]);

  const pdf = buildPdfBytesFromJpegs([
    { bytes: new Uint8Array([0xff, 0xd8, 0xff, 0xd9]), width: 1080, height: 1350 },
  ]);
  const text = new TextDecoder().decode(pdf);
  assert.ok(text.startsWith("%PDF-1.4"));
  assert.ok(text.includes("/Subtype /Image"));
  assert.ok(text.trimEnd().endsWith("%%EOF"));
});

test("presets and contrast helpers cover all 18 swatches and 12 quick slide cards", () => {
  assert.equal(CHAT_BUBBLE_COLOR_PRESETS.length, 18);
  assert.equal(CLASSIC_QUICK_SLIDE_CARDS.length, 12);
  assert.equal(sanitizeHexColor("hijau"), "#D9FDD3");
  assert.equal(sanitizeHexColor("#abc"), "#AABBCC");
  assert.equal(sanitizeHexColor("invalid"), null);
  assert.equal(getReadableTextOnHex("#D9FDD3"), "#111827");
  assert.equal(getReadableTextOnHex("#18181B"), "#FFFFFF");
});
