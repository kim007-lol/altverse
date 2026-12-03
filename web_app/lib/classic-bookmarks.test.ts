import { test } from "node:test";
import assert from "node:assert/strict";
import { panelBookmarkMap } from "./classic-bookmarks.ts";

test("initial panel bookmarks hydrate the backend bookmarks envelope", () => {
  assert.deepEqual(
    panelBookmarkMap({ bookmarks: [{ panel_uid: "p-1" }, { panel_uid: "p-2" }] }),
    { "p-1": true, "p-2": true },
  );
});

test("initial panel bookmarks remain compatible with direct arrays and ignore malformed rows", () => {
  assert.deepEqual(panelBookmarkMap([{ panel_uid: "p-1" }, {}, null]), { "p-1": true });
  assert.deepEqual(panelBookmarkMap({ bookmarks: "invalid" }), {});
});
