import test from "node:test";
import assert from "node:assert/strict";
import { translateServerMessage } from "./i18n/index.ts";
import {
  cleanPublicHandle,
  normalizeAuthorTier,
  normalizeBadgeCategory,
  normalizeBadgeTier,
  resolveBadgeIconKind,
} from "./badge-tier-visuals.ts";

test("translateServerMessage translates all seeded badges, tournament badges, missions, and actor notifications", () => {
  assert.equal(translateServerMessage("Pembaca Pertama", "en"), "First Read");
  assert.equal(
    translateServerMessage("Menyelesaikan episode pertamanya.", "en"),
    "Finished reading your first episode."
  );
  assert.equal(
    translateServerMessage("Juara 1 Turnamen Musim Global", "en"),
    "#1 Champion of the Global Season Tournament"
  );
  assert.equal(
    translateServerMessage("Kreator AU Terbaik #1 Musim Ini", "en"),
    "#1 Top AU Creator of the Season"
  );
  assert.equal(
    translateServerMessage("Badge baru: Pembaca Pertama", "en"),
    "New badge: First Read"
  );
  assert.equal(
    translateServerMessage("Budi mulai mengikuti kamu!", "en"),
    "Budi started following you!"
  );
  assert.equal(
    translateServerMessage("Season 1: Era Baru", "en"),
    "Season 1: New Era"
  );
  assert.equal(
    translateServerMessage("Season 2: New Era", "id"),
    "Season 2: Era Baru"
  );
  assert.equal(
    translateServerMessage("Season Champion", "id"),
    "Juara Musim"
  );
  assert.equal(
    translateServerMessage("Unlock episode", "id"),
    "Buka episode"
  );
});

test("badge-tier-visuals sanitizes handles and resolves badge tiers/categories", () => {
  assert.equal(cleanPublicHandle("Air Druid"), null);
  assert.equal(cleanPublicHandle("reader"), null);
  assert.equal(cleanPublicHandle("creator"), null);
  assert.equal(cleanPublicHandle("@kim_au"), "kim_au");
  assert.equal(normalizeBadgeTier("legendary"), "legendary");
  assert.equal(normalizeBadgeTier("unknown"), "bronze");
  assert.equal(normalizeBadgeCategory(undefined, "followers_count"), "author");
  assert.equal(normalizeBadgeCategory(undefined, "coins_spent"), "supporter");
  assert.equal(normalizeAuthorTier("popular"), "popular");
  assert.equal(resolveBadgeIconKind("season-champion"), "crown");
  assert.equal(resolveBadgeIconKind("emperor-supporter"), "gem");
});
