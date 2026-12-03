import { describe, it } from "node:test";
import assert from "node:assert/strict";
import {
  CLASSIC_EMOJI_COUNT,
  CLASSIC_EMOJI_MAP,
  lookupLocalEmojiSrc,
  normalizeClassicEmojiStyle,
  tokenizeEmojiSegments,
} from "./classic-emoji.ts";

describe("classic-emoji local iOS-style tokenizer (Task 2.6)", () => {
  it("bundles all 277 local emoji assets with zero external URLs", () => {
    assert.equal(CLASSIC_EMOJI_COUNT, 277);
    assert.ok(Object.keys(CLASSIC_EMOJI_MAP).length >= 277);
    for (const filename of Object.values(CLASSIC_EMOJI_MAP)) {
      assert.ok(filename.endsWith(".png"));
      assert.ok(!filename.includes("http"));
      assert.ok(!filename.includes(".."));
    }
  });

  it("normalizes emojiStyle safely to native or ios", () => {
    assert.equal(normalizeClassicEmojiStyle("ios"), "ios");
    assert.equal(normalizeClassicEmojiStyle("IOS"), "ios");
    assert.equal(normalizeClassicEmojiStyle("native"), "native");
    assert.equal(normalizeClassicEmojiStyle(""), "native");
    assert.equal(normalizeClassicEmojiStyle(undefined), "native");
    assert.equal(normalizeClassicEmojiStyle("twemoji"), "native");
  });

  it("returns plain single text segment when emojiStyle is native", () => {
    const segs = tokenizeEmojiSegments("Halo 😂 ketemu yuk 😍", "native");
    assert.deepEqual(segs, [{ type: "text", value: "Halo 😂 ketemu yuk 😍" }]);
  });

  it("tokenizes supported emoji into /emoji/*.png when emojiStyle is ios", () => {
    const segs = tokenizeEmojiSegments("Ngakak banget 😂🔥", "ios");
    assert.equal(segs[0].type, "text");
    assert.equal(segs[0].value, "Ngakak banget ");
    assert.equal(segs[1].type, "emoji");
    if (segs[1].type === "emoji") {
      assert.equal(segs[1].value, "😂");
      assert.equal(segs[1].src, "/emoji/1f602.png");
    }
    // Check variation selector emoji like ☺️ (263a-fe0f) and plain ☺ (263a)
    assert.equal(lookupLocalEmojiSrc("☺️"), "/emoji/263a-fe0f.png");
    assert.equal(lookupLocalEmojiSrc("☺"), "/emoji/263a-fe0f.png");
    // Check ZWJ emoji in manifest: black cat 🐈‍⬛ (1f408-200d-2b1b)
    assert.equal(lookupLocalEmojiSrc("🐈‍⬛"), "/emoji/1f408-200d-2b1b.png");
  });

  it("falls back gracefully to native text for emojis outside the 277 manifest", () => {
    // 🦣 (mammoth 1f9a3) is not in the curated 277 manifest
    const segs = tokenizeEmojiSegments("Ada 🦣 dan 😂", "ios");
    assert.deepEqual(segs, [
      { type: "text", value: "Ada 🦣 dan " },
      { type: "emoji", value: "😂", src: "/emoji/1f602.png" },
    ]);
  });

  it("handles empty string cleanly", () => {
    assert.deepEqual(tokenizeEmojiSegments("", "ios"), []);
    assert.deepEqual(tokenizeEmojiSegments("", "native"), []);
  });
});
