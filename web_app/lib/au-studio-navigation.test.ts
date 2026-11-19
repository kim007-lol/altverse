import { test } from "node:test";
import assert from "node:assert/strict";
import { auSeriesFormat, authorStudioPath, supportsQuickPageEditor } from "./au-studio-navigation.ts";

test("series format selects one matching author studio and never guesses while missing", () => {
  assert.equal(auSeriesFormat("MODERN"), "modern");
  assert.equal(authorStudioPath("modern", 17, 4), "/author/episodes/17/modern-studio?seriesId=4");
  assert.equal(authorStudioPath("classic", 17, 4), "/author/episodes/17/classic-studio?seriesId=4");
  assert.equal(authorStudioPath(undefined, 17, 4), null);
  assert.equal(authorStudioPath("other", 17, 4), null);
});

test("quick visual page editor is only offered for Classic series", () => {
  assert.equal(supportsQuickPageEditor("classic"), true);
  assert.equal(supportsQuickPageEditor("modern"), false);
  assert.equal(supportsQuickPageEditor(undefined), false);
});
