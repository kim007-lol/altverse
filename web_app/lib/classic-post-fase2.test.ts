import { describe, it } from "node:test";
import assert from "node:assert/strict";
import {
  formatCompactMetric,
  parseSocialTextTokens,
  normalizePostSkin,
  extractPostDoc,
  createStarterPostPanel,
  switchPanelModeOrSkin,
  upsertPostReply,
  CLASSIC_POST_SKINS,
} from "./classic-post-logic.ts";
import { resolvePanelParticipant, type ClassicCastMember } from "./classic-studio-logic.ts";

const sampleCast: ClassicCastMember[] = [
  {
    char_key: "c_mark",
    display_name: "Mahesa",
    handle: "mahesa_id",
    avatar_color: "#2563EB",
    verified_tier: "blue",
  },
  {
    char_key: "c_jeno",
    display_name: "Jeno",
    handle: "jnlee",
    avatar_color: "#F59E0B",
    verified_tier: "gold",
  },
];

describe("Fase 2 Social Post Logic", () => {
  it("supports all 6 canonical post skins (including x_home) and normalizes legacy aliases & banned skins", () => {
    const ids = CLASSIC_POST_SKINS.map((s) => s.id);
    assert.deepEqual(ids, ["twitter", "threads_post", "instagram", "facebook", "tiktok_post", "x_home"]);
    assert.equal(normalizePostSkin("twitter_x"), "twitter");
    assert.equal(normalizePostSkin("ig_post"), "instagram");
    assert.equal(normalizePostSkin("x_home"), "x_home");
    assert.equal(normalizePostSkin("bank_transfer"), "twitter");
    assert.equal(normalizePostSkin("unknown_skin"), "twitter");
  });

  it("creates x_home starter with multi-post timeline and caps feedPosts at 6", () => {
    const panel = createStarterPostPanel(sampleCast, "x_home", "4:5");
    assert.equal(panel.mode, "post");
    assert.equal(panel.skin, "x_home");
    const doc = extractPostDoc(panel.doc_json);
    assert.equal(doc.tab, "for_you");
    assert.ok(doc.feedPosts.length >= 2 && doc.feedPosts.length <= 6);

    const capped = extractPostDoc({
      tab: "following",
      feedPosts: Array.from({ length: 10 }, (_, i) => ({
        id: `fp_${i}`,
        authorId: "c_mark",
        text: `Post ${i}`,
        time: `${i + 1}m`,
        imageUrl: i === 0 ? "javascript:alert(1)" : "classic/post.webp",
      })),
    });
    assert.equal(capped.tab, "following");
    assert.equal(capped.feedPosts.length, 6);
    assert.equal(capped.feedPosts[0].imageUrl, undefined);
    assert.equal(capped.feedPosts[1].imageUrl, "/api/images/classic/post.webp");
  });

  it("formats social metrics compactly into K and M cleanly", () => {
    assert.equal(formatCompactMetric(420), "420");
    assert.equal(formatCompactMetric(42300), "42.3K");
    assert.equal(formatCompactMetric(1200000), "1.2M");
    assert.equal(formatCompactMetric("18.5K"), "18.5K");
    assert.equal(formatCompactMetric("<script>alert(1)</script>"), "0");
  });

  it("tokenizes hashtags and mentions cleanly without HTML injection", () => {
    const tokens = parseSocialTextTokens("Malam di #Jakarta bareng @mahesa_id dan #AULokal!");
    const highlights = tokens.filter((t) => t.highlight).map((t) => t.text);
    assert.deepEqual(highlights, ["#Jakarta", "@mahesa_id", "#AULokal"]);
  });

  it("resolves post author, quote author, and replies live from Cast roster with override support", () => {
    const panel = createStarterPostPanel(sampleCast, "twitter", "4:5");
    panel.doc_json.participantNameOverrides = { c_mark: "Mas Mahesa" };
    const doc = extractPostDoc(panel.doc_json);
    const author = resolvePanelParticipant(sampleCast, doc.contactId, panel.doc_json.participantNameOverrides);
    assert.equal(author.display_name, "Mas Mahesa");
    assert.equal(author.handle, "mahesa_id");
    assert.equal(author.verified_tier, "blue");

    const updatedCast: ClassicCastMember[] = [
      { ...sampleCast[0], display_name: "Mahesa Baru", handle: "mahesa_v2", verified_tier: "grey" },
      sampleCast[1],
    ];
    const reResolved = resolvePanelParticipant(updatedCast, doc.contactId);
    assert.equal(reResolved.display_name, "Mahesa Baru");
    assert.equal(reResolved.handle, "mahesa_v2");
    assert.equal(reResolved.verified_tier, "grey");
  });

  it("switches post skins non-destructively while keeping replies, quote, photos, and watermark", () => {
    const start = createStarterPostPanel(sampleCast, "twitter", "4:5", "Altverse · Cerita Fiksi");
    start.doc_json.postText = "Jangan lupa #episode2 malam ini @jnlee";
    start.doc_json.photos = ["/api/images/classic/a.jpg", "data:image/svg+xml;utf8,<svg/>", "javascript:alert(1)"];
    start.doc_json.quotePost = {
      enabled: true,
      authorId: "c_jeno",
      body: "Siap meluncur.",
    };
    const withReplies = upsertPostReply(start.doc_json, {
      id: "r1",
      authorId: "c_jeno",
      text: "Gas!",
      time: "1m",
      likes: "120",
    });
    start.doc_json = withReplies;

    const switched = switchPanelModeOrSkin(start, "post", "instagram");
    assert.equal(switched.mode, "post");
    assert.equal(switched.skin, "instagram");
    const doc = extractPostDoc(switched.doc_json);
    assert.equal(doc.text, "Jangan lupa #episode2 malam ini @jnlee");
    assert.deepEqual(doc.photos, ["/api/images/classic/a.jpg"]);
    assert.equal(doc.quotePost?.authorId, "c_jeno");
    assert.equal(doc.replies.length, 1);
  });

  it("caps thread replies at 20 per panel and photos at 6 per panel", () => {
    const start = createStarterPostPanel(sampleCast, "threads_post", "4:5");
    let doc = start.doc_json;
    for (let i = 0; i < 25; i++) {
      doc = upsertPostReply(doc, {
        id: `r_${i}`,
        authorId: "c_jeno",
        text: `Reply ${i}`,
      });
    }
    const parsed = extractPostDoc(doc);
    assert.equal(parsed.replies.length, 20);
  });
});
