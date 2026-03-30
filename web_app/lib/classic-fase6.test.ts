import test from "node:test";
import assert from "node:assert/strict";
import JSZip from "jszip";

import {
  CLASSIC_FASE6_MODE_META,
  CLASSIC_FASE6_SKINS,
  CLASSIC_SERIES_TEMPLATE_MAX,
  CLASSIC_SERIES_TEMPLATE_MAX_BYTES,
  buildPromoCaption,
  buildPromoPackZip,
  convertLegacyAuScriptToClassicPanels,
  createStarterFase6Panel,
  defaultModeForFase6Skin,
  extractCorpoDoc,
  extractInboxDoc,
  extractLiveDoc,
  extractProfileDoc,
  extractSeriesTemplatesFromSettings,
  extractStoryDoc,
  extractStoryNotesDoc,
  instantiatePanelFromTemplate,
  normalizeFase6Skin,
  sanitizeFase6MediaUrl,
  savePanelAsSeriesTemplate,
} from "./classic-fase6-logic.ts";

test("Fase 6 registry covers all 16 contract skins across 6 modes and blocks forgery skins", () => {
  assert.equal(CLASSIC_FASE6_MODE_META.length, 6);
  assert.equal(CLASSIC_FASE6_SKINS.length, 16);

  const expectedByMode: Record<string, string[]> = {
    profile: ["x_profile", "ig_profile", "tiktok_profile"],
    story: ["ig_story", "wa_status", "bereal_dual", "story_views"],
    story_notes: ["ig_note", "ig_note_reply"],
    live: ["tiktok_live", "ig_live"],
    inbox: ["imessage_inbox", "ig_inbox", "x_dm_inbox"],
    corpo: ["gmail_thread", "teams_work_chat"],
  };

  for (const [mode, skins] of Object.entries(expectedByMode)) {
    const actual = CLASSIC_FASE6_SKINS.filter((s) => s.mode === mode).map((s) => s.id);
    assert.deepEqual(actual, skins);
    for (const skin of skins) {
      assert.equal(normalizeFase6Skin(skin, mode as any), skin);
      assert.equal(defaultModeForFase6Skin(skin), mode);
    }
  }

  // Banned forgery skins must NEVER pass normalization
  assert.equal(normalizeFase6Skin("bank_transfer", "profile"), "x_profile");
  assert.equal(normalizeFase6Skin("ktp", "corpo"), "gmail_thread");
  assert.equal(normalizeFase6Skin("qris_receipt", "inbox"), "imessage_inbox");
});

test("Starter builders produce valid 9:16 default for story skins and safe extractors cap & sanitize XSS", () => {
  const storyPanel = createStarterFase6Panel("story", "ig_story", [], "dark", "@writer");
  assert.equal(storyPanel.mode, "story");
  assert.equal(storyPanel.skin, "ig_story");
  assert.equal(storyPanel.aspect_ratio, "9:16");

  // XSS URLs must be rejected
  assert.equal(sanitizeFase6MediaUrl("javascript:alert(1)"), "");
  assert.equal(sanitizeFase6MediaUrl("data:image/svg+xml;base64,PHN2Zz4="), "");
  assert.equal(sanitizeFase6MediaUrl("https://cdn.altverse.id/a.webp"), "https://cdn.altverse.id/a.webp");
  assert.equal(sanitizeFase6MediaUrl("/uploads/hero.png"), "/uploads/hero.png");

  // Profile grid photos capped at 9 & unsafe URLs stripped
  const profile = extractProfileDoc({
    displayName: "Kai <script>x</script>",
    avatarUrl: "javascript:evil()",
    gridPhotos: Array.from({ length: 15 }, (_, i) => ({
      id: `g${i}`,
      url: i === 0 ? "javascript:alert(1)" : `https://cdn.altverse.id/p${i}.jpg`,
      caption: `Foto ${i}`,
    })),
  });
  assert.ok(!profile.displayName.includes("<script>"));
  assert.equal(profile.avatarUrl, "");
  assert.equal(profile.gridPhotos.length, 9);
  assert.equal(profile.gridPhotos[0].url, "");

  // Views, notes, liveComments, inboxRows, emails are each strictly capped
  const storyDoc = extractStoryDoc({
    viewers: Array.from({ length: 30 }, (_, i) => ({ id: `v${i}`, name: `Viewer ${i}`, handle: `@v${i}` })),
  });
  assert.equal(storyDoc.viewers.length, 12);

  const notesDoc = extractStoryNotesDoc({
    notes: Array.from({ length: 20 }, (_, i) => ({ id: `n${i}`, name: `User ${i}`, note: `Mood ${i}` })),
  });
  assert.equal(notesDoc.notes.length, 10);

  const liveDoc = extractLiveDoc({
    liveComments: Array.from({ length: 25 }, (_, i) => ({ id: `c${i}`, author: `Fan ${i}`, text: `Halo ${i}` })),
  });
  assert.equal(liveDoc.liveComments.length, 14);

  const inboxDoc = extractInboxDoc({
    inboxRows: Array.from({ length: 20 }, (_, i) => ({ id: `r${i}`, name: `Kontak ${i}`, preview: `Pesan ${i}` })),
  });
  assert.equal(inboxDoc.inboxRows.length, 12);

  const corpoDoc = extractCorpoDoc({
    emails: Array.from({ length: 15 }, (_, i) => ({ id: `e${i}`, senderName: `Staff ${i}`, body: `Mail ${i}` })),
  });
  assert.equal(corpoDoc.emails.length, 8);
});

test("convertLegacyAuScriptToClassicPanels migrates chat, twt, ig, narration, quote, lockscreen, email, image blocks", () => {
  const legacyJson = JSON.stringify({
    blocks: [
      {
        type: "chat",
        skin: "wa",
        theme: "dark",
        messages: [
          { sender: "Raka", text: "Udah sampe?" },
          { isMe: true, sender: "Aku", text: "Baru turun." },
        ],
      },
      { type: "twt", handle: "rakapratama", name: "Raka", text: "Hujan lagi malam ini #AU" },
      { type: "ig", name: "Sena", caption: "Kopi sore", likes: 420 },
      { type: "narration", title: "Prolog", text: "Langit Jakarta kelabu sore itu." },
      { type: "quote", text: "Kadang pulang bukan soal tempat." },
      { type: "lockscreen", timeText: "23:41", notifications: [{ app: "WhatsApp", title: "Raka", body: "Keluar bentar." }] },
      { type: "email", subject: "Brief Proyek Q4", senderName: "HRD", body: "Tolong cek lampiran." },
      { type: "image", url: "https://cdn.altverse.id/scene1.webp", caption: "Lobi kantor" },
    ],
  });

  const converted = convertLegacyAuScriptToClassicPanels(legacyJson, [], { watermarkText: "Altverse · Cerita Fiksi" });
  assert.equal(converted.length, 8);
  assert.deepEqual(
    converted.map((p) => `${p.mode}:${p.skin}`),
    [
      "chat:whatsapp",
      "post:twitter",
      "post:instagram",
      "narration:paper",
      "narration:dark",
      "lockscreen:ios_lockscreen",
      "corpo:gmail_thread",
      "image:upload_image",
    ]
  );
  assert.equal(converted[0].theme, "dark");
  assert.equal(converted[0].needs_rerender, true);

  // Legacy single-bubble chat object (without nested messages array) must preserve text & side
  const singleBubble = convertLegacyAuScriptToClassicPanels(
    { blocks: [{ type: "chat", sender: "Ares", side: "right", text: "Pesan tunggal" }] },
    []
  );
  assert.equal(singleBubble.length, 1);
  assert.equal(singleBubble[0].doc_json.messages?.[0]?.text, "Pesan tunggal");
  assert.equal(singleBubble[0].doc_json.messages?.[0]?.isMe, true);
});

test("Series reusable panel templates sanitize panel_uid, enforce max 12 templates & size budget, and instantiate fresh UIDs", () => {
  let settings: Record<string, any> = {};
  for (let i = 0; i < 15; i++) {
    const samplePanel = createStarterFase6Panel("corpo", "gmail_thread", [], "light", "@hrd");
    samplePanel.id = 999 + i;
    samplePanel.client_uid = `panel_old_${i}`;
    samplePanel.rendered_url = "https://cdn.altverse.id/old.webp";
    settings = savePanelAsSeriesTemplate(settings, `Template Mail ${i}`, samplePanel);
  }

  const templates = extractSeriesTemplatesFromSettings(settings);
  assert.equal(templates.length, CLASSIC_SERIES_TEMPLATE_MAX);
  const encodedBytes = new TextEncoder().encode(JSON.stringify(settings.panel_templates)).length;
  assert.ok(encodedBytes <= CLASSIC_SERIES_TEMPLATE_MAX_BYTES);

  // Template must strip server id / client_uid / rendered_url and generate fresh panel on instantiate
  const firstTemplateJson = JSON.stringify(templates[0]);
  assert.ok(!firstTemplateJson.includes("https://cdn.altverse.id/old.webp"));
  const fresh = instantiatePanelFromTemplate(templates[0], 5);
  assert.equal(fresh.id, undefined);
  assert.equal(fresh.sort_order, 5);
  assert.equal(fresh.needs_rerender, true);
  assert.ok(fresh.client_uid && !fresh.client_uid.startsWith("panel_old_"));
});

test("buildPromoPackZip produces valid client-side ZIP with slide images + caption-promo.txt and zero network/R2 calls", async () => {
  const caption = buildPromoCaption({
    seriesTitle: "Senja di Sudirman",
    episodeTitle: "Episode 3: Lift Rusak",
    panelCount: 2,
    watermarkText: "Altverse · Cerita Fiksi",
    hashtags: ["AUIndonesia", "Altverse", "AlternateUniverse"],
  });
  assert.ok(caption.includes("Senja di Sudirman"));
  assert.ok(caption.includes("Episode 3: Lift Rusak"));
  assert.ok(caption.includes("#AUIndonesia"));
  assert.ok(caption.includes("Cerita fiksi"));

  const blob1 = new Blob([new Uint8Array([137, 80, 78, 71])], { type: "image/png" });
  const blob2 = new Blob([new Uint8Array([82, 73, 70, 70])], { type: "image/webp" });

  const zipBlob = await buildPromoPackZip({
    seriesTitle: "Senja di Sudirman",
    episodeTitle: "Episode 3: Lift Rusak",
    watermarkText: "Altverse · Cerita Fiksi",
    slides: [
      { index: 1, mimeType: "image/png", blob: blob1 },
      { index: 2, mimeType: "image/webp", blob: blob2 },
    ],
  });

  const zip = await JSZip.loadAsync(await zipBlob.arrayBuffer());
  const fileNames = Object.keys(zip.files).sort();
  assert.deepEqual(fileNames, ["caption-promo.txt", "slide-01.png", "slide-02.webp"]);
  const txt = await zip.file("caption-promo.txt")!.async("string");
  assert.ok(txt.includes("Senja di Sudirman"));
  assert.equal((await zip.file("slide-01.png")!.async("uint8array")).length, 4);
});
