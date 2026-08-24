import { describe, test } from "node:test";
import assert from "node:assert/strict";
import {
  CLASSIC_DATING_SKINS,
  createStarterDatingPanel,
  extractBumbleMatchDoc,
  extractBumbleSwipeDoc,
  normalizeDatingSkin,
  normalizeSwipeState,
} from "./classic-dating-logic.ts";
import type { ClassicCastMember } from "./classic-studio-logic.ts";

const sampleCast: ClassicCastMember[] = [
  {
    char_key: "c_sena",
    display_name: "Sena Kirana",
    handle: "senakirana",
    avatar_url: "classic/sena.webp",
    avatar_color: "#D97706",
  },
  {
    char_key: "c_kai",
    display_name: "Kai Pratama",
    handle: "kaipratama",
    avatar_url: "classic/kai.webp",
    avatar_color: "#0284C7",
  },
];

describe("classic-dating-logic (Bumble suite)", () => {
  test("exposes bumble_swipe and bumble_match and rejects banned/unknown skins", () => {
    assert.deepEqual(
      CLASSIC_DATING_SKINS.map((s) => s.id),
      ["bumble_swipe", "bumble_match"],
    );
    assert.equal(normalizeDatingSkin("bumble_swipe"), "bumble_swipe");
    assert.equal(normalizeDatingSkin("bumble_match"), "bumble_match");
    assert.equal(normalizeDatingSkin("bank_transfer"), "bumble_swipe");
    assert.equal(normalizeDatingSkin("unknown"), "bumble_swipe");
  });

  test("extractBumbleSwipeDoc clamps photoCount (1..6), activePhotoIndex, swipeState, and sanitizes URLs", () => {
    const doc = extractBumbleSwipeDoc({
      name: "Kai <script>alert(1)</script>",
      age: "25",
      verified: true,
      cardPhotoUrl: "javascript:alert(1)",
      photoCount: 12,
      activePhotoIndex: 99,
      swipeState: "right",
      job: "Desainer",
      bio: "Halo semua",
    });
    assert.ok(!doc.name.includes("<script>"));
    assert.equal(doc.cardPhotoUrl, "");
    assert.equal(doc.photoCount, 6);
    assert.equal(doc.activePhotoIndex, 6);
    assert.equal(doc.swipeState, "right");

    const clampedLow = extractBumbleSwipeDoc({
      cardPhotoUrl: "classic/photo1.webp",
      photoCount: 0,
      activePhotoIndex: -3,
      swipeState: "left",
    });
    assert.equal(clampedLow.cardPhotoUrl, "/api/images/classic/photo1.webp");
    assert.equal(clampedLow.photoCount, 1);
    assert.equal(clampedLow.activePhotoIndex, 1);
    assert.equal(clampedLow.swipeState, "left");
    assert.equal(normalizeSwipeState("invalid"), "none");
  });

  test("extractBumbleMatchDoc rewrites both avatars for same-origin capture and sanitizes XSS", () => {
    const doc = extractBumbleMatchDoc({
      matchName: "Sena",
      secondName: "Kai",
      matchAvatarUrl: "avatars/sena.png",
      secondAvatarUrl: "data:image/svg+xml;base64,PHN2Zz4=",
      headline: "It's a Match!",
    });
    assert.equal(doc.matchAvatarUrl, "/api/images/avatars/sena.png");
    assert.equal(doc.secondAvatarUrl, "");
    assert.equal(doc.headline, "It's a Match!");
  });

  test("createStarterDatingPanel seeds valid defaults from cast for swipe and match", () => {
    const swipe = createStarterDatingPanel("bumble_swipe", sampleCast, "4:5");
    assert.equal(swipe.mode, "dating");
    assert.equal(swipe.skin, "bumble_swipe");
    const swipeDoc = extractBumbleSwipeDoc(swipe.doc_json);
    assert.equal(swipeDoc.name, "Sena Kirana");
    assert.equal(swipeDoc.cardPhotoUrl, "/api/images/classic/sena.webp");

    const match = createStarterDatingPanel("bumble_match", sampleCast, "4:5");
    assert.equal(match.mode, "dating");
    assert.equal(match.skin, "bumble_match");
    const matchDoc = extractBumbleMatchDoc(match.doc_json);
    assert.equal(matchDoc.matchName, "Sena Kirana");
    assert.equal(matchDoc.secondName, "Kai Pratama");
    assert.equal(matchDoc.matchAvatarUrl, "/api/images/classic/sena.webp");
    assert.equal(matchDoc.secondAvatarUrl, "/api/images/classic/kai.webp");
  });
});
